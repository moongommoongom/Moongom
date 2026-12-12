// MODIFIED for the Analogue Pocket port (PCFX Pocket 0.8, 2026-12-13) from
// PC-FX_MiSTer by Kitrinx (Jamie Blanks), GPLv2. See CHANGES.md for what changed.

// One HuC6270 with its HSRM20116 VRAM, wired as on the board: 16-bit bus
// (8/16 pin low), chip A1 on CPU A2, syncs from the HuC6261.
module pcfx_vdc_slot #(
	parameter bit SAVESTATE = 1'b1,
	parameter bit DEBUG     = 1'b0,
	parameter bit SPR_ASYNC = 1'b0
)
(
	input  logic        clk,
	input  logic        reset,
	input  logic        ce_dck,
	input  logic        cs_n,
	input  logic        rd_n,
	input  logic        wr_n,
	input  logic        a1,
	input  logic [15:0] d_i,
	output logic [15:0] d_o,
	output logic        d_oe,
	output logic        busy_n,
	output logic        irq_n,
	input  logic        hsyn_n,
	input  logic        vsyn_n,
	output logic        spbg,
	output logic  [7:0] vd,
	input  logic        ss_shift,
	input  logic        ss_si,
	output logic        ss_so,
	output logic        ss_rcr_idle,
	input  logic        ss_mem_sel,
	input  logic [16:0] ss_mem_addr,
	input  logic        ss_mem_we,
	input  logic [15:0] ss_mem_wdata,
	output logic [15:0] ss_mem_rdata,
	output logic  [3:0] dbg_flags,       // Pocket diag (see huc6270)
	output logic [111:0] dbg_regs
`ifdef PCFX_EXT_VRAM
	,
	// Pocket: VRAM lives in the external SRAM (see pocket/pcfx_vram_sram.sv)
	output logic [15:0] vram_a,
	output logic        vram_rd_n,
	output logic        vram_wr_n,
	output logic [15:0] vram_d,
	input  logic [15:0] vram_q
`endif
);

logic [15:0] ma, md_i, md_o;
logic        mrd_n, mwr_n;

/* verilator lint_off UNUSEDSIGNAL */
logic        hsyn_n_o, hsyn_n_oe, vsyn_n_o, vsyn_n_oe, disp, md_oe, vram_d_oe;
logic  [3:0] dbg_slot;
logic  [9:0] dbg_line;
/* verilator lint_on UNUSEDSIGNAL */

huc6270 #(
	.SAVESTATE (SAVESTATE),
	.DEBUG     (DEBUG),
	.SPR_ASYNC (SPR_ASYNC)
) u_vdc (
	.clk          (clk),
	.reset        (reset),
	.ce_dck       (ce_dck),
	.cs_n         (cs_n),
	.rd_n         (rd_n),
	.wr_n         (wr_n),
	.a1           (a1),
	.a0           (1'b0),
	.mode8_16     (1'b0),
	.d_i          (d_i),
	.d_o          (d_o),
	.d_oe         (d_oe),
	.busy_n       (busy_n),
	.irq_n        (irq_n),
	.hsyn_n_i     (hsyn_n),
	.hsyn_n_o     (hsyn_n_o),
	.hsyn_n_oe    (hsyn_n_oe),
	.vsyn_n_i     (vsyn_n),
	.vsyn_n_o     (vsyn_n_o),
	.vsyn_n_oe    (vsyn_n_oe),
	.disp         (disp),
	.spbg         (spbg),
	.vd           (vd),
	.ma           (ma),
	.md_i         (md_i),
	.md_o         (md_o),
	.md_oe        (md_oe),
	.mrd_n        (mrd_n),
	.mwr_n        (mwr_n),
	.ss_shift     (ss_shift),
	.ss_si        (ss_si),
	.ss_so        (ss_so),
	.ss_rcr_idle  (ss_rcr_idle),
	.ss_mem_sel   (ss_mem_sel),
	.ss_mem_addr  (ss_mem_addr),
	.ss_mem_we    (ss_mem_we),
	.ss_mem_wdata (ss_mem_wdata),
	.ss_mem_rdata (ss_mem_rdata),
	.dbg_slot     (dbg_slot),
	.dbg_line     (dbg_line),
	.dbg_flags    (dbg_flags),
	.dbg_regs     (dbg_regs)
);

`ifdef PCFX_EXT_VRAM
assign vram_a    = ma;
assign vram_rd_n = mrd_n;
assign vram_wr_n = mwr_n;
assign vram_d    = md_o;
assign md_i      = vram_q;
assign vram_d_oe = !mrd_n && mwr_n;
`else
sram_srm20116 u_vram (
	.clk  (clk),
	.cs_n (1'b0),
	.oe_n (mrd_n),
	.we_n (mwr_n),
	.a    (ma),
	.d_i  (md_o),
	.d_o  (md_i),
	.d_oe (vram_d_oe)
);
`endif

endmodule
