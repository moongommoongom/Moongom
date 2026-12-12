// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`default_nettype none

// APF loader (clk_74a): BIOS, then the CD table of contents, then CD blocks
// on demand. Everything goes through APF "data slot read" target commands
// into pocket_hps_shim, which turns the bridge writes into the MiSTer-style
// ioctl / sd_buff traffic the core already understands.
//
//   slot 0  BIOS, 1 MB          -> ioctl index 0   (bios_loader)
//   slot 2  .cue, parsed here into the 1 KB TOC record -> ioctl index 250
//           (pcfx_cd_host TOC); the lead-out comes from the .bin size in
//           APF's data slot table
//   slot 1  .bin, raw 2352-byte sectors of the whole disc
//
// A CD request (sd_rd[0], sd_lba[0] = first block, sd_blk_cnt = blocks - 1)
// is answered with 2448-byte blocks: the 2352 sector bytes from the .bin and
// 96 zero subcode bytes. Block n is the sector at absolute frame n, so
// n = 150 (00:02:00) is the first byte of the .bin; blocks before that are
// zeros.
//
// PREGAP: a "PREGAP mm:ss:ff" line in the cue is a gap that is NOT in the
// .bin (Der Langrisser FX, Zeroigar: 3 s before the data track, 2 s before
// the first audio track). Every position from that track on moves later by
// the gap length, the gap itself reads as zeros, and the file offset of a
// frame is (n - 150 - all gaps that end at or before n) * 2352. Up to 8 gaps
// are kept (a PREGAP is normally only on the track where the mode changes).
//
// Requests and register writes are only issued when the shim FIFO has room,
// so the Pocket's transfer rate never matters. A missing .toc or .bin just
// leaves the drive without a disc.
module pocket_loader (
	input  wire        clk_74a,
	input  wire        reset,                  // power-on (PLL not locked)
	input  wire        reset_n,                // APF
	input  wire        dataslot_allcomplete,

	output reg         target_dataslot_read,
	output reg         target_dataslot_getfile,    // 0190: path of the .bin
	output reg         target_dataslot_openfile,   // 0192: open the .cue beside it
	input  wire  [6:0] pm_addr,                    // bridge reads of the path buffer
	output reg  [31:0] pm_q,
	output reg  [15:0] target_dataslot_id,
	output reg  [31:0] target_dataslot_slotoffset,
	output reg  [31:0] target_dataslot_bridgeaddr,
	output reg  [31:0] target_dataslot_length,
	input  wire        target_dataslot_done,
	input  wire  [2:0] target_dataslot_err,

	// APF bridge writes (cue sheet chunks land at 0x5000_0000)
	input  wire [31:0] bridge_addr,
	input  wire        bridge_wr,
	input  wire [31:0] bridge_wr_data,

	// APF data slot table: word 2n = slot id, 2n + 1 = file size
	output reg   [9:0] datatable_addr,
	input  wire [31:0] datatable_q,
	output reg         datatable_wren,     // the save's size, so APF writes the file
	output reg  [31:0] datatable_data,

	// shim FIFO fill, write side
	input  wire  [9:0] fifo_wrusedw,

	// CD request, from the shim's status synchronizers
	input  wire        cd_rd,
	input  wire [31:0] cd_lba,
	input  wire  [5:0] cd_cnt,

	// shim writes, merged in front of the shim FIFO
	output reg         ctl_wr,
	output reg  [31:0] ctl_addr,
	output reg  [31:0] ctl_data,

	output reg         busy,                   // BIOS still loading
	output reg         failed,                 // BIOS read failed
	output reg         toc_ok,
	output reg         cd_err                  // a .bin read failed
);

localparam [15:0] SLOT_BIOS = 16'd0, SLOT_DISC = 16'd1, SLOT_TOC = 16'd2;
localparam [31:0] BIOS_SIZE = 32'h0010_0000, CHUNK = 32'd1024;
localparam [31:0] REG_DL  = 32'h3000_0000, REG_ACK = 32'h3000_0004;
localparam [31:0] BUFF    = 32'h2000_0000;

typedef enum logic [5:0] {
	L_WAIT,
	B_START, B_ROOM, B_CMD, B_END,
	T_START, T_ROOM, T_CMD, T_END,
	F_GET, F_RD, F_RDW, F_CHK, F_WR, F_OPEN,
	D_SCAN, D_WAIT, D_NEXT,
	Q_CLR, Q_CHUNK, Q_CMD, Q_PARSE, Q_COMMIT, Q_IDX1, Q_LEAD, Q_OUT,
	C_IDLE, C_SETTLE, C_ACK, C_BLK, C_MAP, C_PICK, C_ROOM, C_CMD, C_SUB, C_NEXT, C_UNACK, C_LOW,
	Z_FILL,
	X_REQ, X_CLR, X_DONE
} st_t;

st_t       st, ret, zret;
reg  [3:0] pulse;
reg  [1:0] xcmd;           // X_REQ: 0 read, 1 get filename, 2 open file
reg  [1:0] allc_s, rst_s;
reg  [2:0] err_q;

// CD request in progress
reg [19:0] blk;            // absolute frame of the current block
reg  [6:0] left;           // blocks still to send
reg [13:0] boff;           // byte offset of the current block in the transfer
reg  [3:0] settle;

// zero fill
reg [31:0] zaddr;
reg  [9:0] zwords;
reg        zgap;

// ---- cue sheet -> TOC record
reg [31:0] bin_size, cue_size, cue_off;
reg  [4:0] dt_n;
reg  [1:0] dt_wait;
reg        dt_hi;
reg [15:0] dt_id;

reg [31:0] cbuf [16];                    // one 64-byte chunk of the .cue
always @(posedge clk_74a)
	if (bridge_wr && bridge_addr[31:24] == 8'h50) cbuf[bridge_addr[5:2]] <= bridge_wr_data;

// ---- file path buffer at 0x4100_0000 (get_dataslot_file_t / open_dataslot_file_t)
// APF writes the .bin's path here (0190); the loader turns ".bin" into ".cue",
// clears the flags and size words (0x100, 0x104) and APF reads it back (0192).
// Bytes in a word: byte 0 in bits 31:24, as for the cue sheet.
reg  [31:0] pmem [128];
reg         pm_own;                      // loader owns the port
reg   [6:0] pm_la;
reg         pm_we;
reg  [31:0] pm_wd;
always @(posedge clk_74a) begin
	if (pm_own ? pm_we : (bridge_wr && bridge_addr[31:24] == 8'h41))
		pmem[pm_own ? pm_la : bridge_addr[8:2]] <= pm_own ? pm_wd : bridge_wr_data;
	pm_q <= pmem[pm_own ? pm_la : pm_addr];
end
reg  [31:0] pw_prev, pw_cur;
reg   [1:0] pw_k;                        // first zero byte in pw_cur
reg   [2:0] pw_step;
wire [63:0] pwin = {pw_prev, pw_cur};
// byte j of the 8-byte window, j = 0..7
function automatic [7:0] wbyte(input [63:0] w, input [2:0] j);
	wbyte = w[63 - 8*j -: 8];
endfunction
wire  [2:0] e0 = 3'd4 + {1'b0, pw_k} - 3'd3;      // first letter of the extension
wire        up = wbyte(pwin, e0) >= 8'h41 && wbyte(pwin, e0) <= 8'h5A;
reg  [63:0] pnew;
always @(*) begin
	pnew = pwin;
	pnew[63 - 8*e0 -: 8]          = up ? 8'h43 : 8'h63;   // C c
	pnew[63 - 8*(e0 + 3'd1) -: 8] = up ? 8'h55 : 8'h75;   // U u
	pnew[63 - 8*(e0 + 3'd2) -: 8] = up ? 8'h45 : 8'h65;   // E e
end

reg  [6:0] cpos, clen;                   // byte in chunk, bytes in chunk
wire [31:0] cword = cbuf[cpos[5:2]];
wire  [7:0] ch    = cword[31 - 8*cpos[1:0] -: 8];
reg         force_eol, eof_done;        // a missing last newline
wire        is_digit = !force_eol && ch >= 8'h30 && ch <= 8'h39;
wire        is_eol   = force_eol || ch == 8'h0A || ch == 8'h0D;
wire        is_alpha = !force_eol && ((ch >= 8'h41 && ch <= 8'h5A) || (ch >= 8'h61 && ch <= 8'h7A));
wire  [7:0] uch      = (ch >= 8'h61 && ch <= 8'h7A) ? ch - 8'h20 : ch;

reg  [7:0] kw0, kw1;                     // first two letters of the line
reg  [1:0] kwn;
reg  [7:0] acc;
reg        in_num, mode_set, audio;
reg  [2:0] fc;
reg  [7:0] fld [4];

reg  [6:0] cur_t, first_t, last_t;
reg        cur_audio, has_pre;
reg  [7:0] pre_m, pre_s, pre_f;
reg  [7:0] cm, cs, cf;                   // commit MSF

// PREGAP: the gaps seen so far (MSF and frames), the one of this track, and
// the gap table the block reader uses
reg  [7:0] cum_m, cum_s, cum_f;
reg [19:0] cum_fr;
reg        has_pg;
reg  [7:0] pg_m, pg_s, pg_f;
reg [19:0] pg_fr;
reg [19:0] idx_raw;                      // INDEX 01 of the cue, in frames
reg [19:0] g_start [8];                  // absolute frames
reg [19:0] g_end   [8];
reg [19:0] g_len   [8];
reg  [3:0] ng;

// MSF + MSF
function automatic [23:0] msf_add(input [7:0] am, input [7:0] sa, input [7:0] af,
                                  input [7:0] bm, input [7:0] sb, input [7:0] bf);
	reg [8:0] f, s, m;
	reg       c1, c2;
	begin
		f  = {1'b0, af} + {1'b0, bf};
		c1 = f >= 9'd75;
		if (c1) f = f - 9'd75;
		s  = {1'b0, sa} + {1'b0, sb} + {8'd0, c1};
		c2 = s >= 9'd60;
		if (c2) s = s - 9'd60;
		m  = {1'b0, am} + {1'b0, bm} + {8'd0, c2};
		msf_add = {m[7:0], s[7:0], f[7:0]};
	end
endfunction

function automatic [19:0] msf_fr(input [7:0] m, input [7:0] s, input [7:0] f);
	msf_fr = {12'd0, m} * 20'd4500 + {12'd0, s} * 20'd75 + {12'd0, f};
endfunction

// TOC record, 256 words, byte 0 of a word in bits 31:24
reg  [31:0] toc_mem [256];
reg   [7:0] tw_addr;
reg  [31:0] tw_data;
reg         tw_we;
reg   [7:0] tr_addr;
reg  [31:0] tr_q;
reg  [31:0] toc_hdr;
always @(posedge clk_74a) begin
	if (tw_we) toc_mem[tw_addr] <= tw_data;
	tr_q <= toc_mem[tr_addr];
end

// absolute MSF = cue MSF + 00:02:00
wire [7:0] s2     = fld[2] + 8'd2;
wire       s_wrap = s2 >= 8'd60;
wire [7:0] abs_m  = fld[1] + {7'd0, s_wrap};
wire [7:0] abs_s  = s_wrap ? s2 - 8'd60 : s2;
wire [7:0] abs_f  = fld[3];
// ... plus the gaps of the tracks so far
wire [23:0] a1    = msf_add(abs_m, abs_s, abs_f, cum_m, cum_s, cum_f);
wire [23:0] cum_n = msf_add(cum_m, cum_s, cum_f, pg_m, pg_s, pg_f);
wire [23:0] lo0   = msf_add(8'd0, 8'd2, 8'd0, cum_m, cum_s, cum_f);

reg  [1:0] q_step;
reg  [8:0] q_i;
reg [31:0] lrem;
reg  [7:0] lm, ls, lf;

wire room_cmd  = fifo_wrusedw < 10'd400;   // a 2352-byte read is 588 words
wire room_word = fifo_wrusedw < 10'd1000;

// file offset of a frame: (n - 150 - gaps) * 2352 = x*2048 + x*256 + x*32 + x*16
reg  [19:0] sec;                         // set by C_MAP
reg   [3:0] gi;
reg  [19:0] shift_acc;
reg         gap_hit;
wire [31:0] foff = {sec, 11'd0} + {4'd0, sec, 8'd0} + {7'd0, sec, 5'd0} + {8'd0, sec, 4'd0};

always @(posedge clk_74a) begin
	allc_s <= {allc_s[0], dataslot_allcomplete};
	rst_s  <= {rst_s[0], reset_n};
	ctl_wr <= 1'b0;
	datatable_wren <= 1'b0;

	if (reset) begin
		st                   <= L_WAIT;
		target_dataslot_read <= 1'b0;
		target_dataslot_getfile  <= 1'b0;
		target_dataslot_openfile <= 1'b0;
		xcmd                 <= 2'd0;
		pm_own               <= 1'b0;
		pm_we                <= 1'b0;
		busy                 <= 1'b0;
		failed               <= 1'b0;
		toc_ok               <= 1'b0;
		cd_err               <= 1'b0;
	end else case (st)
	L_WAIT: if (allc_s[1] && rst_s[1]) begin
		busy <= 1'b1;
		target_dataslot_slotoffset <= 32'd0;
		st   <= B_START;
	end

	// ---------------------------------------------------------- BIOS
	B_START: begin
		ctl_wr   <= 1'b1;
		ctl_addr <= REG_DL;
		ctl_data <= 32'h0000_0001;                 // index 0, download on
		st       <= B_ROOM;
	end

	B_ROOM: if (fifo_wrusedw < 10'd512) begin
		target_dataslot_id         <= SLOT_BIOS;
		target_dataslot_bridgeaddr <= target_dataslot_slotoffset;
		target_dataslot_length     <= CHUNK;
		ret <= B_CMD;
		st  <= X_REQ;
	end

	B_CMD: begin                                   // a chunk finished
		if (err_q != 3'd0) begin
			failed <= 1'b1;
			busy   <= 1'b0;
			st     <= F_GET;                       // the board stays in reset
		end else if (target_dataslot_slotoffset + CHUNK >= BIOS_SIZE) begin
			st <= B_END;
		end else begin
			target_dataslot_slotoffset <= target_dataslot_slotoffset + CHUNK;
			st <= B_ROOM;
		end
	end

	B_END: begin
		ctl_wr   <= 1'b1;
		ctl_addr <= REG_DL;
		ctl_data <= 32'h0000_0000;                 // download off
		busy     <= 1'b0;
		st       <= F_GET;
	end

	// ---------------------------------------------------------- .cue
	// Only the .bin is picked; the .cue with the same name beside it is
	// opened into slot 2. Without one (or on old firmware) there is no disc.
	F_GET: begin
		target_dataslot_id <= SLOT_DISC;
		xcmd <= 2'd1;
		ret  <= F_RD;
		st   <= X_REQ;
	end

	// find the end of the path, a word at a time
	F_RD: begin
		xcmd <= 2'd0;
		if (err_q != 3'd0) begin
			st <= T_START;
		end else begin
			pm_own  <= 1'b1;
			pm_we   <= 1'b0;
			pm_la   <= 7'd0;
			pw_cur  <= 32'd0;
			pw_step <= 3'd0;
			st      <= F_RDW;
		end
	end

	F_RDW: begin                                   // address set, q in two clocks
		pw_step <= pw_step + 3'd1;
		if (pw_step == 3'd2) begin
			pw_prev <= pw_cur;
			pw_cur  <= pm_q;
			st      <= F_CHK;
		end
	end

	F_CHK: begin
		pw_step <= 3'd0;
		if (pw_cur[31:24] == 8'd0 || pw_cur[23:16] == 8'd0 ||
		    pw_cur[15:8] == 8'd0 || pw_cur[7:0] == 8'd0) begin
			pw_k <= pw_cur[31:24] == 8'd0 ? 2'd0 : pw_cur[23:16] == 8'd0 ? 2'd1 :
			        pw_cur[15:8] == 8'd0 ? 2'd2 : 2'd3;
			// too short for "x.bin": leave it, the open fails
			st   <= (pm_la == 7'd0) ? F_OPEN : F_WR;
		end else if (pm_la == 7'd63) begin
			st   <= F_OPEN;                        // no terminator
		end else begin
			pm_la <= pm_la + 7'd1;
			st    <= F_RDW;
		end
	end

	// write back the two words holding the extension, then clear flags / size
	F_WR: begin
		pw_step <= pw_step + 3'd1;
		pm_we   <= 1'b1;
		case (pw_step)
		3'd0: begin pm_wd <= pnew[31:0];  end                          // pm_la = this word
		3'd1: begin pm_la <= pm_la - 7'd1; pm_wd <= pnew[63:32]; end
		3'd2: begin pm_la <= 7'd64; pm_wd <= 32'd0; end
		3'd3: begin pm_la <= 7'd65; pm_wd <= 32'd0; end
		default: begin pm_we <= 1'b0; st <= F_OPEN; end
		endcase
	end

	F_OPEN: begin
		pm_we  <= 1'b0;
		pm_own <= 1'b0;
		target_dataslot_id <= SLOT_TOC;
		xcmd <= 2'd2;
		ret  <= T_START;
		st   <= X_REQ;
	end

	// ---------------------------------------------------------- TOC
	// slot sizes from APF's table
	T_START: begin
		xcmd     <= 2'd0;
		bin_size <= 32'd0;
		cue_size <= 32'd0;
		dt_n     <= 5'd0;
		dt_hi    <= 1'b0;
		tw_we    <= 1'b0;
		st       <= D_SCAN;
	end

	D_SCAN: begin
		datatable_addr <= {4'd0, dt_n, dt_hi};
		dt_wait        <= 2'd0;
		st             <= D_WAIT;
	end

	D_WAIT: begin
		dt_wait <= dt_wait + 2'd1;
		if (dt_wait == 2'd3) st <= D_NEXT;
	end

	D_NEXT: begin
		if (!dt_hi) begin
			dt_id <= datatable_q[15:0];
			dt_hi <= 1'b1;
			st    <= D_SCAN;
		end else begin
			if (dt_id == SLOT_DISC) bin_size <= datatable_q;
			if (dt_id == SLOT_TOC)  cue_size <= datatable_q;
			// no save file yet: give APF the backup RAM size, else it
			// writes nothing when the core is closed
			if (dt_id == 16'd3 && datatable_q == 32'd0) begin
				datatable_wren <= 1'b1;
				datatable_data <= 32'h0000_8000;
			end
			dt_hi <= 1'b0;
			dt_n  <= dt_n + 5'd1;
			st    <= (dt_n == 5'd15) ? Q_CLR : D_SCAN;
		end
	end

	// clear the record, then read the cue sheet 64 bytes at a time
	Q_CLR: begin
		tw_we   <= 1'b1;
		tw_addr <= tw_we ? tw_addr + 8'd1 : 8'd0;
		tw_data <= 32'd0;
		if (tw_we && tw_addr == 8'd254) begin
			cue_off  <= 32'd0;
			first_t  <= 7'd0;
			last_t   <= 7'd0;
			kwn      <= 2'd0;
			acc      <= 8'd0;
			in_num   <= 1'b0;
			fc       <= 3'd0;
			mode_set <= 1'b0;
			force_eol <= 1'b0;
			eof_done  <= 1'b0;
			cum_m    <= 8'd0;
			cum_s    <= 8'd0;
			cum_f    <= 8'd0;
			cum_fr   <= 20'd0;
			has_pg   <= 1'b0;
			ng       <= 4'd0;
			st       <= Q_CHUNK;
		end
		if (tw_we && tw_addr == 8'd255) tw_we <= 1'b0;
	end

	Q_CHUNK: begin
		tw_we <= 1'b0;
		if (cue_size == 32'd0 || bin_size == 32'd0) begin
			st <= T_END;                           // no disc
		end else if (cue_off >= cue_size || cue_off >= 32'd16384) begin
			if (!eof_done) begin
				// one newline after the last byte ends a last line
				eof_done  <= 1'b1;
				force_eol <= 1'b1;
				cpos      <= 7'd0;
				clen      <= 7'd1;
				st        <= Q_PARSE;
			end else begin
				q_step <= 2'd0;
				st     <= Q_LEAD;
			end
		end else begin
			target_dataslot_id         <= SLOT_TOC;
			target_dataslot_slotoffset <= cue_off;
			target_dataslot_bridgeaddr <= 32'h5000_0000;
			target_dataslot_length     <= (cue_size - cue_off < 32'd64) ? cue_size - cue_off : 32'd64;
			clen <= (cue_size - cue_off < 32'd64) ? cue_size[6:0] - cue_off[6:0] : 7'd64;
			ret  <= Q_CMD;
			st   <= X_REQ;
		end
	end

	Q_CMD: begin
		if (err_q != 3'd0) begin
			st <= T_END;
		end else begin
			cpos    <= 7'd0;
			cue_off <= cue_off + 32'd64;
			st      <= Q_PARSE;
		end
	end

	// one byte per clock
	Q_PARSE: begin
		tw_we <= 1'b0;
		if (cpos == clen) begin
			st <= Q_CHUNK;
		end else begin
			cpos <= cpos + 7'd1;
			if (is_eol) begin
				if (in_num && fc < 3'd4) fld[fc] <= acc;
				kwn    <= 2'd0;
				acc    <= 8'd0;
				in_num <= 1'b0;
				fc     <= 3'd0;
				if (kwn == 2'd2) st <= Q_COMMIT;
			end else begin
				if (kwn < 2'd2 && is_alpha && fc == 3'd0 && !in_num) begin
					if (kwn == 2'd0) kw0 <= uch; else kw1 <= uch;
					kwn <= kwn + 2'd1;
					if (kwn == 2'd0) begin
						fc       <= 3'd0;
						mode_set <= 1'b0;
						audio    <= 1'b0;
					end
				end
				if (is_digit) begin
					acc    <= acc * 8'd10 + (ch - 8'h30);
					in_num <= 1'b1;
				end else begin
					if (in_num) begin
						if (fc < 3'd4) fld[fc] <= acc;
						fc <= fc + 3'd1;
					end
					acc    <= 8'd0;
					in_num <= 1'b0;
					if (is_alpha && fc == 3'd1 && !in_num && !mode_set) begin
						mode_set <= 1'b1;
						audio    <= uch == 8'h41;      // AUDIO
					end
				end
			end
		end
	end

	// end of a TRACK, PREGAP or INDEX line
	Q_COMMIT: begin
		st     <= Q_PARSE;
		if (kw0 == 8'h54 && kw1 == 8'h52 && fld[0] >= 8'd1 && fld[0] <= 8'd99) begin   // TRACK
			cur_t     <= fld[0][6:0];
			cur_audio <= audio;
			has_pre   <= 1'b0;
			has_pg    <= 1'b0;
			if (first_t == 7'd0) first_t <= fld[0][6:0];
			last_t    <= fld[0][6:0];
		end else if (kw0 == 8'h50 && kw1 == 8'h52 && cur_t != 7'd0) begin               // PREGAP mm:ss:ff
			has_pg <= 1'b1;
			pg_m   <= fld[0];
			pg_s   <= fld[1];
			pg_f   <= fld[2];
			pg_fr  <= msf_fr(fld[0], fld[1], fld[2]);
		end else if (kw0 == 8'h49 && kw1 == 8'h4E && cur_t != 7'd0) begin               // INDEX
			if (fld[0] == 8'd0) begin
				has_pre <= 1'b1;
				pre_m   <= a1[23:16];
				pre_s   <= a1[15:8];
				pre_f   <= a1[7:0];
			end else if (fld[0] == 8'd1) begin
				idx_raw <= msf_fr(fld[1], fld[2], fld[3]);
				if (has_pg) begin
					// the gap starts where the track would be without it;
					// from here on everything is later by the gap
					has_pre <= 1'b1;
					pre_m   <= a1[23:16];
					pre_s   <= a1[15:8];
					pre_f   <= a1[7:0];
					cum_m   <= cum_n[23:16];
					cum_s   <= cum_n[15:8];
					cum_f   <= cum_n[7:0];
					cum_fr  <= cum_fr + pg_fr;
				end
				st <= Q_IDX1;
			end
		end
	end

	// INDEX 01 with the gaps added: track start, the gap table, then the
	// track's pregap entry (Q_LEAD step 3)
	Q_IDX1: begin
		tw_we   <= 1'b1;
		tw_addr <= 8'd1 + {1'b0, cur_t};
		tw_data <= {a1[7:0], a1[15:8], a1[23:16], cur_audio ? 8'd0 : 8'd4};
		cf <= a1[7:0]; cs <= a1[15:8]; cm <= a1[23:16];
		if (has_pg) begin
			has_pg <= 1'b0;
			if (pg_fr != 20'd0 && ng != 4'd8) begin
				g_end[ng[2:0]]   <= idx_raw + 20'd150 + cum_fr;
				g_start[ng[2:0]] <= idx_raw + 20'd150 + cum_fr - pg_fr;
				g_len[ng[2:0]]   <= pg_fr;
				ng <= ng + 4'd1;
			end
		end
		st     <= Q_LEAD;
		q_step <= 2'd3;
	end

	// q_step 3: write the pregap entry of the track just committed
	// q_step 0..2: lead-out from the .bin size, header, then send
	Q_LEAD: begin
		tw_we <= 1'b0;
		case (q_step)
		2'd3: begin
			tw_we   <= 1'b1;
			tw_addr <= 8'd128 + {1'b0, cur_t};
			tw_data <= has_pre ? {pre_f, pre_s, pre_m, 8'd0}
			         : (cur_t == first_t) ? 32'd0 : {cf, cs, cm, 8'd0};
			st      <= Q_PARSE;
		end
		2'd0: begin
			lrem   <= bin_size;
			lm     <= lo0[23:16];                  // 00:02:00 + all gaps
			ls     <= lo0[15:8];
			lf     <= lo0[7:0];
			q_step <= 2'd1;
		end
		2'd1: begin
			// lead-out frame = size / 2352 + 150, counted in MSF
			if (lrem >= 32'd2352) begin
				lrem <= lrem - 32'd2352;
				if (lf == 8'd74) begin
					lf <= 8'd0;
					if (ls == 8'd59) begin
						ls <= 8'd0;
						lm <= lm + 8'd1;
					end else begin
						ls <= ls + 8'd1;
					end
				end else begin
					lf <= lf + 8'd1;
				end
			end else begin
				tw_we   <= 1'b1;
				tw_addr <= 8'd101;
				tw_data <= {lf, ls, lm, 8'd0};
				q_step  <= 2'd2;
			end
		end
		2'd2: begin
			if (first_t == 7'd0) begin
				st <= T_END;                       // no tracks: no disc
			end else begin
				toc_hdr  <= {1'b0, first_t, 1'b0, last_t, 8'd1, 8'd0};
				ctl_wr   <= 1'b1;
				ctl_addr <= REG_DL;
				ctl_data <= {16'd250, 16'h0001};   // index 250, download on
				q_i      <= 9'd0;
				tr_addr  <= 8'd0;
				zgap     <= 1'b0;
				st       <= Q_OUT;
			end
		end
		endcase
	end

	// the 256 record words into the shim's ioctl region, one every other
	// clock (tr_q follows tr_addr one clock later)
	Q_OUT: begin
		tw_we <= 1'b0;
		zgap  <= !zgap;
		if (q_i == 9'd256) begin
			toc_ok <= 1'b1;
			st     <= T_END;
		end else if (zgap && room_word) begin
			ctl_wr   <= 1'b1;
			ctl_addr <= {22'd0, q_i[7:0], 2'd0};
			ctl_data <= (q_i == 9'd0) ? toc_hdr : tr_q;
			q_i      <= q_i + 9'd1;
			tr_addr  <= q_i[7:0] + 8'd1;
		end
	end

	T_END: begin
		if (toc_ok) begin
			ctl_wr   <= 1'b1;
			ctl_addr <= REG_DL;
			ctl_data <= {16'd250, 16'h0000};       // download off: the drive reads it
		end
		st <= C_LOW;
	end

	// ---------------------------------------------------------- CD blocks
	C_LOW: if (!cd_rd) st <= C_IDLE;

	C_IDLE: if (cd_rd) begin
		settle <= 4'd0;
		st     <= C_SETTLE;
	end

	// let the LBA and count pass their synchronizers too
	C_SETTLE: begin
		settle <= settle + 4'd1;
		if (settle == 4'd7) begin
			blk  <= cd_lba[19:0];
			left <= {1'b0, cd_cnt} + 7'd1;
			boff <= 14'd0;
			st   <= C_ACK;
		end
	end

	C_ACK: begin
		ctl_wr   <= 1'b1;
		ctl_addr <= REG_ACK;
		ctl_data <= 32'd1;                         // sd_ack[0]
		st       <= C_BLK;
	end

	// where the block is in the .bin: subtract the gaps before it, or a gap
	C_BLK: begin
		gi        <= 4'd0;
		shift_acc <= 20'd0;
		gap_hit   <= 1'b0;
		st        <= C_MAP;
	end

	C_MAP: begin
		if (gi == ng) begin
			sec <= blk - 20'd150 - shift_acc;
			st  <= C_PICK;
		end else begin
			if (blk >= g_end[gi[2:0]])        shift_acc <= shift_acc + g_len[gi[2:0]];
			else if (blk >= g_start[gi[2:0]]) gap_hit   <= 1'b1;
			gi <= gi + 4'd1;
		end
	end

	C_PICK: begin
		if (blk < 20'd150 || !toc_ok || gap_hit) begin
			zaddr  <= BUFF + {18'd0, boff};
			zwords <= 10'd612;                     // 2448 bytes
			zret   <= C_NEXT;
			st     <= Z_FILL;
		end else begin
			st <= C_ROOM;
		end
	end

	C_ROOM: if (room_cmd) begin
		target_dataslot_id         <= SLOT_DISC;
		target_dataslot_slotoffset <= foff;
		target_dataslot_bridgeaddr <= BUFF + {18'd0, boff};
		target_dataslot_length     <= 32'd2352;
		ret <= C_CMD;
		st  <= X_REQ;
	end

	C_CMD: begin
		if (err_q != 3'd0) cd_err <= 1'b1;
		zaddr  <= BUFF + {18'd0, boff} + 32'd2352;
		zwords <= 10'd24;                          // 96 subcode bytes
		zret   <= C_NEXT;
		st     <= Z_FILL;
	end

	C_NEXT: begin
		blk  <= blk + 20'd1;
		boff <= boff + 14'd2448;
		left <= left - 7'd1;
		st   <= (left == 7'd1) ? C_UNACK : C_BLK;
	end

	C_UNACK: begin
		ctl_wr   <= 1'b1;
		ctl_addr <= REG_ACK;
		ctl_data <= 32'd0;                         // transfer done
		st       <= C_LOW;
	end

	// ---------------------------------------------------------- zero words
	// one shim write every other clock (the shim takes one when the bridge
	// is quiet, which it is between commands)
	Z_FILL: begin
		zgap <= !zgap;
		if (zwords == 10'd0) begin
			st <= zret;
		end else if (!zgap && room_word) begin
			ctl_wr   <= 1'b1;
			ctl_addr <= zaddr;
			ctl_data <= 32'd0;
			zaddr    <= zaddr + 32'd4;
			zwords   <= zwords - 10'd1;
		end
	end

	// ---------------------------------------------------------- one command
	X_REQ: begin
		target_dataslot_read     <= xcmd == 2'd0;
		target_dataslot_getfile  <= xcmd == 2'd1;
		target_dataslot_openfile <= xcmd == 2'd2;
		pulse <= 4'd0;
		st    <= X_CLR;
	end

	X_CLR: begin
		pulse <= pulse + 4'd1;
		if (pulse == 4'd7) begin
			target_dataslot_read     <= 1'b0;
			target_dataslot_getfile  <= 1'b0;
			target_dataslot_openfile <= 1'b0;
		end
		if (pulse >= 4'd7 && !target_dataslot_done) st <= X_DONE;
	end

	X_DONE: if (target_dataslot_done) begin
		err_q <= target_dataslot_err;
		st    <= ret;
	end

	default: st <= L_WAIT;
	endcase
end

endmodule

`default_nettype wire
