// CPU bus control: cycle tracking, READY, SZRQ, byte lanes, and the HuC I/O
// bus with its one-deep write buffer.
//
// A cycle is taken at the CE edge that ends T1 and finishes at the CE edge
// after its last T-state. READY is a flop that is high for that whole last
// state, so it holds at the mid-state CLK fall (the data sheet's sample) and
// at the CE edge. Every kind but main RAM asks for 16-bit sizing.
//
// HuC I/O bus cycle, in CPU clocks from the end of T1:
//
//   step     1     2     3     4     5
//   CS, IOA  ======================== (IOD too on writes)
//   RD/WR          \_______________/
//                              ^ BUSY low holds step 4; read data latched
//
// The D40 I/O wait holds step 4 that many clocks more, overlapping BUSY.
//
// A write is buffered: the CPU sees READY in step 1 (2 clocks in all) while
// the bus finishes on its own. A write arriving while a cycle runs is held in
// the buffer (READY at once) and starts the clock after that cycle ends; a
// third write waits for the buffer. A read waits until both are done and sees
// READY in step 5 (6 clocks).
//
// While the refresh burst holds the bus (ref_hold) no I/O cycle starts and
// no write is buffered; I/O, glue and ROM cycles wait. The other
// local-bus cycles run on. A held ROM beat keeps its select and ends on its
// 4-clock step (8, 12, ... clocks), because the memory board starts ROM
// reads only on that step and the next beat's word must be in time.
//
// Nothing drives D15:0 on an unmapped read. The V810 leaves its last write
// data on the bus, so such a read sees that word until a read completes;
// after one it sees FFFF.

module ga_bus
	import upd65641_pkg::*;
#(
	parameter bit SAVESTATE = 1'b1
)
(
	input  logic        clk,
	input  logic        reset,
	input  logic        ce_sys,
	input  logic        ce_sck,

	input  logic [31:0] d_i,
	output logic [31:0] d_o,
	output logic        d_oe,
	input  logic        hi,
	input  logic        rw,
	input  logic        bcyst_n,
	output logic        ready_n,
	output logic        szrq_n,

	input  kind_t       dec_kind,
	input  logic  [2:0] dec_chip,
	input  logic  [5:1] dec_ioa,
	input  logic  [3:0] dec_wait,

	input  logic        ram_rdy,
	input  logic        ref_hold,
	output logic        bus_quiet,

	input  logic [15:0] ld_i,
	output logic [15:0] ld_o,
	output logic        ld_oe,
	output logic        la1,
	input  logic        xeb_n,

	output logic        cyc,
	output kind_t       kind,
	output logic        wlast,

	output logic  [5:1] ioa,
	input  logic [15:0] iod_i,
	output logic [15:0] iod_o,
	output logic        iod_oe,
	output logic        iord_n,
	output logic        iowr_n,
	output logic  [5:0] cs_n,
	input  logic  [5:0] busy_n,
	input  logic  [1:0] io_wait,
	output logic        io_wr_done,
	output logic  [2:0] io_chip,
	output logic        io_busy,      // an I/O cycle is still on the pins

	output logic        reg_we,
	output logic        reg_re,
	output logic        reg_hi,
	output logic [15:0] reg_wd,
	input  logic [15:0] reg_rd,

	input  logic        ss_shift,
	input  logic        ss_si,
	output logic        ss_so
);

iob_state_t st;

// The CPU cycle itself is not saved: the bus is idle at the capture point.
logic        cyc_q;
kind_t       kind_q;
logic  [3:0] wcnt_q;
logic        owner_q;
logic [15:0] rd_q;
// The held write: empty at a capture point, like the CPU cycle.
logic        wb_v, taken_q;
logic  [1:0] rom_ph;          // clocks since the cycle began, mod 4
logic  [2:0] wb_chip;
logic  [5:1] wb_ioa;
logic [15:0] wb_data;

wire [15:0] wd = d_i[15:0];
wire unused_d_hi = ^d_i[31:16];

wire t1_end  = ce_sck && !bcyst_n;
wire io_kind = kind_q == K_IOR || kind_q == K_IOW;
wire local_k = kind_q == K_ROM || kind_q == K_BRAM || kind_q == K_BMP || kind_q == K_EXP;

wire [7:0] busy_v = {2'b11, busy_n};
wire step4_hold = !busy_v[st.chip] || st.xw != 2'd0;
wire io_last    = st.busy && st.step == 3'd5;
wire strobe_up  = ce_sck && st.busy && st.step == 3'd4 && !step4_hold;
wire io_free    = !st.busy && !ref_hold;
wire io_wait_q  = cyc_q && io_kind && !owner_q && !taken_q;
wire io_start   = ce_sck && io_free && !wb_v &&
	((t1_end && (dec_kind == K_IOR || dec_kind == K_IOW)) || io_wait_q);
wire wb_start   = ce_sck && io_free && wb_v;
wire wb_take    = ce_sck && !io_free && !ref_hold && !wb_v &&
	((t1_end && dec_kind == K_IOW) || (io_wait_q && kind_q == K_IOW));

always_comb begin
	case (kind_q)
		K_RAM:   wlast = ram_rdy;
		K_IOW:   wlast = owner_q && st.busy && st.step == 3'd1;
		K_IOR:   wlast = owner_q && io_last;
		default: wlast = wcnt_q == 4'd0;
	endcase
end

wire wait_ok = !(kind_q == K_EXP && !xeb_n);
wire rom_held = kind_q == K_ROM && ref_hold;
// A glue register access waits out buffered HuC writes, so reads see them
// (the 6270 AR hold registers) and writes stay in order behind them.
wire glue_rd_wait = st.busy || wb_v || ref_hold;

// At a CE edge: does the cycle enter its last T-state here?
logic ready_q, ready_next;
always_comb begin
	ready_next = 1'b0;
	if (t1_end) begin
		case (dec_kind)
			K_RAM:   ready_next = ram_rdy;
			K_IOW:   ready_next = !wb_v && !ref_hold;
			K_IOR:   ready_next = 1'b0;
			K_GLUE:  ready_next = dec_wait == 4'd0 && !glue_rd_wait;
			K_ROM:   ready_next = dec_wait == 4'd0 && !ref_hold;
			default: ready_next = dec_wait == 4'd0;
		endcase
	end else if (cyc_q && !ready_q) begin
		case (kind_q)
			K_RAM:   ready_next = ram_rdy;
			K_IOW:   ready_next = io_wait_q && !wb_v && !ref_hold;
			K_IOR:   ready_next = owner_q && st.step == 3'd4 && !step4_hold;
			K_GLUE:  ready_next = wcnt_q == 4'd0 ? !glue_rd_wait : wcnt_q == 4'd1;
			K_ROM:   ready_next = wcnt_q <= 4'd1 && !rom_held && rom_ph == 2'd2;
			default: ready_next = wcnt_q == 4'd1 && wait_ok;
		endcase
	end
end

wire accept = ce_sck && ready_q;

always_ff @(posedge clk) begin
	if (reset) begin
		st <= '0;
	end else if (SAVESTATE && ss_shift) begin
		st <= iob_state_t'({st[IOB_BITS-2:0], ss_si});
	end else if (ce_sys && ce_sck) begin
		if (io_start) begin
			st.busy  <= 1'b1;
			st.step  <= 3'd1;
			st.xw    <= io_wait;
			st.write <= !rw;
			st.chip  <= dec_chip;
			st.ioa   <= dec_ioa;
			st.data  <= wd;
		end else if (wb_start) begin
			st.busy  <= 1'b1;
			st.step  <= 3'd1;
			st.xw    <= io_wait;
			st.write <= 1'b1;
			st.chip  <= wb_chip;
			st.ioa   <= wb_ioa;
			st.data  <= wb_data;
		end else if (io_last) begin
			st.busy <= 1'b0;
			st.step <= 3'd0;
		end else if (st.busy && !(st.step == 3'd4 && step4_hold)) begin
			st.step <= st.step + 3'd1;
		end
		if (st.busy && st.step == 3'd4 && st.xw != 2'd0)
			st.xw <= st.xw - 2'd1;
		if (accept) begin
			st.ob_v <= !rw;
			if (!rw)
				st.ob_d <= wd;
		end
	end
end

assign ss_so = SAVESTATE ? st[IOB_BITS-1] : ss_si;

always_ff @(posedge clk) begin
	if (reset) begin
		cyc_q   <= 1'b0;
		kind_q  <= K_NONE;
		wcnt_q  <= 4'd0;
		owner_q <= 1'b0;
		taken_q <= 1'b0;
		ready_q <= 1'b0;
		rd_q    <= 16'd0;
		wb_v    <= 1'b0;
		rom_ph  <= 2'd0;
	end else if (ce_sys) begin
		if (ce_sck)
			ready_q <= ready_next;

		if (kind_q == K_GLUE)
			rd_q <= reg_rd;
		if (strobe_up && !st.write)
			rd_q <= iod_i;

		if (ce_sck) begin
			rom_ph <= t1_end ? 2'd1 : rom_ph + 2'd1;
			if (t1_end) begin
				cyc_q  <= 1'b1;
				kind_q <= dec_kind;
				wcnt_q <= dec_wait;
			end else if (accept) begin
				cyc_q <= 1'b0;
			end else if (wcnt_q != 4'd0 && (wcnt_q != 4'd1 || wait_ok)) begin
				wcnt_q <= wcnt_q - 4'd1;
			end

			if (io_start)
				owner_q <= 1'b1;
			else if (accept)
				owner_q <= 1'b0;
			if (wb_take)
				taken_q <= 1'b1;
			else if (accept)
				taken_q <= 1'b0;

			if (wb_take) begin
				wb_v    <= 1'b1;
				wb_chip <= dec_chip;
				wb_ioa  <= dec_ioa;
				wb_data <= wd;
			end else if (wb_start) begin
				wb_v <= 1'b0;
			end
		end
	end
end

assign cyc       = cyc_q;
assign bus_quiet = !cyc_q || ready_q;
assign kind = kind_q;

assign ready_n = !ready_q;
assign szrq_n  = !(cyc_q && kind_q != K_RAM);

// 16-bit devices use D15:0 for either half of a sized word.
wire [15:0] ob_val = st.ob_v ? st.ob_d : 16'hFFFF;
// The 8-bit chips (6230, 6271) leave D7:0 to the bus and D15:8 reads FF.
// The 6271's register 0 drives D7:1 high.
wire byte_chip = kind_q == K_IOR && (st.chip == 3'd0 || st.chip == 3'd1);
wire [7:0] byte_rd = st.chip == 3'd1 && st.ioa == 5'd0 ? {7'h7F, ob_val[0]} : ob_val[7:0];
wire [15:0] rd16 = local_k ? ld_i : kind_q == K_NONE ? ob_val : byte_chip ? {8'hFF, byte_rd} : rd_q;
assign d_o  = {16'hFFFF, rd16};
assign d_oe = cyc_q && rw && (local_k || kind_q == K_IOR || kind_q == K_GLUE || kind_q == K_NONE);

assign ld_o  = wd;
assign ld_oe = cyc_q && !rw && local_k;
assign la1   = hi;

assign ioa        = st.ioa;
assign iod_o      = st.data;
assign iod_oe     = st.busy && st.write;
assign iord_n     = !(st.busy && !st.write && st.step >= 3'd2 && st.step <= 3'd4);
assign iowr_n     = !(st.busy && st.write && st.step >= 3'd2 && st.step <= 3'd4);
assign io_wr_done = strobe_up && st.write;
assign io_chip    = st.chip;
assign io_busy    = st.busy || wb_v;

always_comb begin
	for (int i = 0; i < 6; i++)
		cs_n[i] = !(st.busy && st.chip == 3'(i));
end

assign reg_we = accept && kind_q == K_GLUE && !rw;
assign reg_re = accept && kind_q == K_GLUE && rw;
assign reg_hi = hi;
assign reg_wd = wd;

endmodule
