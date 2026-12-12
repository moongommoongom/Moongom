// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`default_nettype none

// One HuC6270 VRAM (64K x 16) in the Pocket's async SRAM (AS6C2016-55:
// 55 ns read and write cycle, 45 ns /WE pulse).
//
// The VDC moves MA / MWR / MD on its dot clock enable (ce_dck, normally every
// 6 or 8 clk_sys) and takes MD at the next one. Each dot makes one access;
// accesses run one after another and are never cut short, so a short dot at
// the end of a line (2 clk_sys) delays the next access (through a one-entry
// queue) instead of truncating a write.
//
// Access starting at edge s (pins are I/O registers, 8 mA drive):
//   read   s: address, /OE low      s+4: bus sampled into din (93 ns)
//   write  s: address, data          s+1.5 .. s+4.5: /WE low (69.8 ns)
//          next access from s+6 (1.5 clk_sys hold after /WE)
//   read: next access from s+4. A write still fits a 7.16 MHz dot exactly.
//
// On a normal dot (edge k, access from k+1) din is loaded at k+5 and held,
// so the VDC has it at k+6 (7.16 MHz dots) or k+8 (5.37 MHz).
//
// SRAM map: A16 = 0 (the other half is unused), A15:0 = VDC word address.
module pcfx_vram_sram (
	input  wire        clk_sys,
	input  wire        ce_dck,

	input  wire [15:0] v_a,
	input  wire        v_rd_n,
	input  wire        v_wr_n,
	input  wire [15:0] v_d,
	output wire [15:0] v_q,

	output reg  [16:0] sram_a,
	inout  wire [15:0] sram_dq,
	output reg         sram_oe_n = 1'b1,
	output reg         sram_we_n = 1'b1,
	output wire        sram_ub_n,
	output wire        sram_lb_n,

	output wire        ovf,          // sticky: the request FIFO overflowed
	output wire        late_rd,      // sticky: the VDC took MD before its read was done
	output reg         vfy_err = 1'b0, // v68 diag, sticky: a write read back different
	output reg         vfy_ran = 1'b0, // v68 diag, sticky: at least one write was checked

	// board reset: writes zeros to the whole VRAM, so a core reload does not
	// show the last game's picture before the BIOS clears it
	input  wire        clr
);

// Request FIFO (4 entries): a dot edge never loses a request, even when a
// change of dot clock makes a few dots short.
reg  [15:0] qa [0:3];
reg  [15:0] qd [0:3];
reg   [3:0] qw;
reg   [1:0] wp = 2'd0, rp = 2'd0;
reg   [2:0] cnt = 3'd0;
reg         ovf_r = 1'b0;
assign ovf = ovf_r;

// running access
reg  [2:0] ph   = 3'd7;       // clk_sys edges since the access started
reg        cwr  = 1'b0;       // it is a write
reg        dq_oe = 1'b0;
reg [15:0] dq_out;
reg [15:0] din;

assign sram_dq   = dq_oe ? dq_out : 16'hZZZZ;
assign sram_ub_n = 1'b0;
assign sram_lb_n = 1'b0;
assign v_q       = din;

// The VDC changes MA / MWR / MD on the dot edge, so the request is read one
// clk_sys later (ce_q). It goes straight to the pins when the SRAM is free
// and nothing is queued, else into the FIFO.
reg  ce_q = 1'b0;

// the running access is in its last clock (or none is running)
wire last     = cwr ? (ph >= 3'd5) : (ph >= 3'd3);
wire use_live = cnt == 3'd0;

// v68 diag: write verify. The last written word is read back in the idle
// half of a later 5.37 MHz dot (8 clk_sys): a dot whose own read ends at
// t = 4 leaves t = 4..7 free, exactly one 4-clock read, so the VDC's next
// access starts on time. Its data goes to vq, never to din. 7.16 MHz dots
// have no room and are not checked.
reg  [3:0] t = 4'd0, dlen = 4'd0;      // clk since the dot edge, last dot length
reg        vpend = 1'b0, cver = 1'b0, vchk = 1'b0;
reg [15:0] va, vd, vq, vexp;

// clear: one zero write after another while clr is high (VDC is in reset)
reg  [16:0] clr_a = 17'd0;             // bit 16: done
wire        clr_run = clr && !clr_a[16];

wire start    = clr_run ? last : (ce_q || !use_live) && last;
// v74: write verify (v68 diag) switched off
wire vstart   = 1'b0 && !clr_run && !start && vpend && use_live && last && !ce_q
             && t == 4'd4 && dlen >= 4'd8;

wire [15:0] s_a  = clr_run ? clr_a[15:0] : use_live ? v_a     : qa[rp];
wire [15:0] s_d  = clr_run ? 16'd0       : use_live ? v_d     : qd[rp];
wire        s_wr = clr_run ? 1'b1        : use_live ? !v_wr_n : qw[rp];

wire push = !clr_run && ce_q && !(start && use_live);
wire pop  = !clr_run && start && !use_live;

// reads requested but not yet in din: if the VDC takes MD (at ce_dck) while
// one is still open, it gets the previous value
reg  [2:0] rd_open = 3'd0;
reg        late_r  = 1'b0;
assign late_rd = late_r;
wire rd_req  = !clr_run && ce_q && v_wr_n;
wire rd_done = !cwr && !cver && ph == 3'd3;
always @(posedge clk_sys) begin
	if (clr) begin
		rd_open <= 3'd0;
		late_r  <= 1'b0;
	end else begin
		if (ce_dck && rd_open != 3'd0) late_r <= 1'b1;
		case ({rd_req, rd_done && rd_open != 3'd0})
		2'b10: rd_open <= rd_open + 3'd1;
		2'b01: rd_open <= rd_open - 3'd1;
		default: ;
		endcase
	end
	if (!clr)          clr_a <= 17'd0;
	else if (clr_run && start) clr_a <= clr_a + 17'd1;
end

always @(posedge clk_sys) begin
	ce_q <= ce_dck;

	// a read ends at s+4: the bus is sampled into din (the pin's input
	// register) and held there until the next read ends
	if (!cwr && !cver && ph == 3'd3) din <= sram_dq;
	if (cver && ph == 3'd3) vq <= sram_dq;
	vchk <= cver && ph == 3'd3;
	if (vchk) begin
		vfy_ran <= 1'b1;
		if (vq != vexp) vfy_err <= 1'b1;
	end
	if (clr) begin
		vfy_err <= 1'b0;
		vfy_ran <= 1'b0;
	end

	if (ce_dck) begin
		t    <= 4'd0;
		dlen <= t + 4'd1;
	end else if (t != 4'd15) begin
		t <= t + 4'd1;
	end

	if (start) begin
		sram_a    <= {1'b0, s_a};
		sram_oe_n <= s_wr;
		dq_oe     <= s_wr;
		dq_out    <= s_d;
		cwr       <= s_wr;
		cver      <= 1'b0;
		ph        <= 3'd0;
		if (s_wr && !clr_run) begin
			vpend <= 1'b1;
			va    <= s_a;
			vd    <= s_d;
		end
	end else if (vstart) begin
		sram_a    <= {1'b0, va};
		sram_oe_n <= 1'b0;
		dq_oe     <= 1'b0;
		cwr       <= 1'b0;
		cver      <= 1'b1;
		vpend     <= 1'b0;
		vexp      <= vd;
		ph        <= 3'd0;
	end else if (ph != 3'd7) begin
		ph <= ph + 3'd1;
	end

	if (push) begin
		if (cnt == 3'd4 && !pop) begin
			ovf_r <= 1'b1;                 // full: request lost
		end else begin
			qa[wp] <= v_a;
			qd[wp] <= v_d;
			qw[wp] <= !v_wr_n;
			wp     <= wp + 2'd1;
		end
	end
	if (pop) rp <= rp + 2'd1;

	case ({push && !(cnt == 3'd4 && !pop), pop})
	2'b10: cnt <= cnt + 3'd1;
	2'b01: cnt <= cnt - 3'd1;
	default: ;
	endcase
end

// /WE low on the falling edges after s+1, s+2, s+3 (ph 1..3): low from
// s+1.5 to s+4.5. The pins switch slowly (2 mA drive), so the address gets
// 1.5 clk_sys (35 ns) to settle before /WE falls and keeps 1.5 clk_sys after
// it rises.
always @(negedge clk_sys)
	sram_we_n <= !(cwr && ph >= 3'd1 && ph <= 3'd3);

// The port reads whenever it does not write, like the block RAM it replaces.
wire unused_rd = v_rd_n;

endmodule

`default_nettype wire
