// MODIFIED for the Analogue Pocket port (PCFX Pocket 0.8, 2026-12-13) from
// PC-FX_MiSTer by Kitrinx (Jamie Blanks), GPLv2. See CHANGES.md for what changed.

// uPD43256 backup SRAM socket: 32K x 8 in block RAM, on LD7:0.
//
// The RAM samples A every clock, so read data is on D one clock after the
// address settles, well inside the glue's 4-clock cycle. A write happens on
// every clock /WE is low, so a strobe held for several clocks lands as one
// write. The RAM's second port is ss_mem_*: backup files read it while the
// game runs and savestates use it while frozen, in every build. A byte the
// CPU writes in the same clock that port reads it may read either way.

module sram_upd43256 #(
	/* verilator lint_off UNUSEDPARAM */
	parameter bit SAVESTATE = 1'b1
	/* verilator lint_on UNUSEDPARAM */
)
(
	input  logic        clk,

	input  logic        cs_n,
	input  logic        oe_n,
	input  logic        we_n,
	input  logic [14:0] a,
	input  logic  [7:0] d_i,
	output logic  [7:0] d_o,
	output logic        d_oe,

	input  logic        ss_mem_sel,
	input  logic [14:0] ss_mem_addr,
	input  logic        ss_mem_we,
	input  logic  [7:0] ss_mem_wdata,
	output logic  [7:0] ss_mem_rdata
`ifdef PCFX_EXT_VRAM
	,
	// Pocket: the backup file goes in and out over the APF bridge as
	// big-endian 32-bit words (byte 4w in bits 31:24), on clk_74a.
	input  logic        bk_clk,
	input  logic [12:0] bk_addr,
	input  logic        bk_we,
	input  logic [31:0] bk_d,
	output logic [31:0] bk_q
`endif
);

`ifdef PCFX_EXT_VRAM
// Four 8K x 8 lanes, lane n = bytes with A1:0 = n. The CPU uses one lane per
// access; the bridge reads or writes all four at once.
logic [7:0] lane_q [4];
genvar n;
generate for (n = 0; n < 4; n++) begin : g_lane
	altsyncram #(
		.operation_mode                ("BIDIR_DUAL_PORT"),
		.intended_device_family        ("Cyclone V"),
		.lpm_type                      ("altsyncram"),
		.ram_block_type                ("M10K"),
		.numwords_a                    (8192),
		.numwords_b                    (8192),
		.widthad_a                     (13),
		.widthad_b                     (13),
		.width_a                       (8),
		.width_b                       (8),
		.width_byteena_a               (1),
		.width_byteena_b               (1),
		.address_reg_b                 ("CLOCK1"),
		.indata_reg_b                  ("CLOCK1"),
		.wrcontrol_wraddress_reg_b     ("CLOCK1"),
		.outdata_reg_a                 ("UNREGISTERED"),
		.outdata_reg_b                 ("UNREGISTERED"),
		.outdata_aclr_a                ("NONE"),
		.outdata_aclr_b                ("NONE"),
		.clock_enable_output_a         ("BYPASS"),
		.clock_enable_output_b         ("BYPASS"),
		.power_up_uninitialized        ("FALSE"),
		.read_during_write_mode_port_a ("NEW_DATA_NO_NBE_READ"),
		.read_during_write_mode_port_b ("NEW_DATA_NO_NBE_READ")
	) u_lane (
		.clock0    (clk),
		.address_a (a[14:2]),
		.wren_a    (!cs_n && !we_n && a[1:0] == n),
		.data_a    (d_i),
		.q_a       (lane_q[n]),
		.clock1    (bk_clk),
		.address_b (bk_addr),
		.wren_b    (bk_we),
		.data_b    (bk_d[31-8*n -: 8]),
		.q_b       (bk_q[31-8*n -: 8])
	);
end endgenerate

logic [1:0] a_q;
always_ff @(posedge clk) a_q <= a[1:0];
assign d_o          = lane_q[a_q];
assign ss_mem_rdata = 8'd0;
`else

cache_ram_dp #(.ADDR_WIDTH(15), .DATA_WIDTH(8)) u_ram (
	.clk_i     (clk),
	.addr_a_i  (a),
	.wren_a_i  (!cs_n && !we_n),
	.wdata_a_i (d_i),
	.q_a_o     (d_o),
	.addr_b_i  (ss_mem_addr),
	.wren_b_i  (ss_mem_sel && ss_mem_we),
	.wdata_b_i (ss_mem_wdata),
	.q_b_o     (ss_mem_rdata)
);

`endif

assign d_oe = !cs_n && !oe_n && we_n;

endmodule
