// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`default_nettype none

// Stand-in for MiSTer's hps_io on the Pocket: APF bridge writes drive the
// same ioctl_* and sd_* signals the PC-FX core's loaders expect.
//
// STATUS: fit-test scaffold. The register map below is enough to load a BIOS
// and to push CD / save blocks by hand from a host, and it keeps every loader
// and buffer in the design so the Fitter sees the real logic. The real Pocket
// CD path (APF target_dataslot_read of .bin sectors, TOC from the .cue) is a
// later step; it will replace region 1/2/3 writes from the host.
//
// Bridge map (big-endian words, bridge_endian_little = 0):
//   0x0000_0000 - 0x0FFF_FFFF  ioctl bytes, index = ioctl_index register
//                              (APF data slot for the BIOS lands here)
//   0x2000_0000 - 0x2FFF_FFFF  sd_buff bytes, sd_buff_addr = addr[13:0]
//   0x3000_0000  W  [31:16] ioctl_index, [0] ioctl_download
//   0x3000_0004  W  [2:0] sd_ack
//   0x3000_0008  W  [2:0] img_mounted pulse, [4] img_readonly
//   0x3000_000C  W  img_size[31:0]
//   0x3000_0010  W  img_size[63:32]
//   0x3000_0014  W  [13:0] sd_buff_addr for a read-back, [17:16] slot
//   0x3000_0000  R  [8:6] sd_wr, [5:3] sd_rd, [0] ioctl_wait
//   0x3000_0004  R  sd_lba[0]
//   0x3000_0008  R  sd_lba[1]
//   0x3000_000C  R  sd_lba[2]
//   0x3000_0010  R  [13:8] sd_blk_cnt, [7:0] read-back byte
module pocket_hps_shim (
	input  wire        clk_74a,
	input  wire        clk_sys,
	input  wire        reset,

	// APF bridge, clk_74a
	input  wire [31:0] bridge_addr,
	input  wire        bridge_wr,
	input  wire [31:0] bridge_wr_data,
	output reg  [31:0] bridge_rd_data,

	// register writes from the core's own loaders, clk_74a
	input  wire        ctl_wr,
	input  wire [31:0] ctl_addr,
	input  wire [31:0] ctl_data,
	output wire  [9:0] fifo_wrusedw,

	// CD request (slot 0) for pocket_loader, clk_74a
	output wire        cd_rd_74,
	output wire [31:0] cd_lba_74,
	output wire  [5:0] cd_cnt_74,

	// hps_io-like side, clk_sys
	output reg         ioctl_download,
	output reg  [15:0] ioctl_index,
	output reg         ioctl_wr,
	output reg  [26:0] ioctl_addr,
	output reg   [7:0] ioctl_dout,
	input  wire        ioctl_wait,

	input  wire [31:0] sd_lba0,
	input  wire [31:0] sd_lba1,
	input  wire [31:0] sd_lba2,
	input  wire  [5:0] sd_blk_cnt,
	input  wire  [2:0] sd_rd,
	input  wire  [2:0] sd_wr,
	output reg   [2:0] sd_ack,
	output reg  [13:0] sd_buff_addr,
	output reg   [7:0] sd_buff_dout,
	input  wire  [7:0] sd_buff_din0,
	input  wire  [7:0] sd_buff_din1,
	input  wire  [7:0] sd_buff_din2,
	output reg         sd_buff_wr,
	output reg   [2:0] img_mounted,
	output reg         img_readonly,
	output reg  [63:0] img_size
);

// ---------------------------------------------------------------- crossing
wire        fifo_empty;
wire [63:0] fifo_q;
reg         fifo_rd;
wire        br_wr   = bridge_wr && (bridge_addr[31:28] <= 4'h3);

// A core register write waits for a clock without a bridge write.
reg         ctl_pend;
reg  [63:0] ctl_word;
always @(posedge clk_74a) begin
	if (ctl_wr) begin
		ctl_pend <= 1'b1;
		ctl_word <= {ctl_addr, ctl_data};
	end else if (!br_wr) begin
		ctl_pend <= 1'b0;
	end
end

wire        fifo_wr = br_wr || ctl_pend;
wire [63:0] fifo_d  = br_wr ? {bridge_addr, bridge_wr_data} : ctl_word;

dcfifo #(
	.intended_device_family ("Cyclone V"),
	.lpm_numwords           (1024),
	.lpm_showahead          ("ON"),
	.lpm_type               ("dcfifo"),
	.lpm_width              (64),
	.lpm_widthu             (10),
	.overflow_checking      ("ON"),
	.rdsync_delaypipe       (4),
	.underflow_checking     ("ON"),
	.use_eab                ("ON"),
	.wrsync_delaypipe       (4)
) u_fifo (
	.aclr    (1'b0),
	.data    (fifo_d),
	.rdclk   (clk_sys),
	.rdreq   (fifo_rd),
	.wrclk   (clk_74a),
	.wrreq   (fifo_wr),
	.q       (fifo_q),
	.rdempty (fifo_empty),
	.wrfull  (),
	.rdfull  (),
	.rdusedw (),
	.wrempty (),
	.wrusedw (fifo_wrusedw)
);

// ---------------------------------------------------------------- dispatch
localparam S_IDLE = 2'd0, S_IOCTL = 2'd1, S_BUFF = 2'd2;

reg  [1:0] state;
reg  [1:0] byte_n;
reg [31:0] word;
reg [27:0] base;
reg  [1:0] rb_slot;
reg  [7:0] rb_byte;
reg        rb_pend;

wire [3:0]  f_region = fifo_q[63:60];
wire [27:0] f_off    = fifo_q[59:32];
wire [31:0] f_data   = fifo_q[31:0];
wire [7:0]  cur_byte = word[31 - 8*byte_n -: 8];

always @(posedge clk_sys) begin
	fifo_rd     <= 1'b0;
	ioctl_wr    <= 1'b0;
	sd_buff_wr  <= 1'b0;
	img_mounted <= 3'd0;
	rb_pend     <= 1'b0;

	if (rb_pend)
		rb_byte <= rb_slot == 2'd0 ? sd_buff_din0 :
		           rb_slot == 2'd1 ? sd_buff_din1 : sd_buff_din2;

	if (reset) begin
		state          <= S_IDLE;
		ioctl_download <= 1'b0;
		ioctl_index    <= 16'd0;
		sd_ack         <= 3'd0;
		img_readonly   <= 1'b0;
		img_size       <= 64'd0;
	end else case (state)
	S_IDLE: if (!fifo_empty && !fifo_rd) begin
		fifo_rd <= 1'b1;
		word    <= f_data;
		base    <= f_off;
		byte_n  <= 2'd0;
		case (f_region)
		4'h0, 4'h1: state <= S_IOCTL;
		4'h2:       state <= S_BUFF;
		default: begin
			case (f_off[7:0])
			8'h00: begin
				ioctl_download <= f_data[0];
				ioctl_index    <= f_data[31:16];
			end
			8'h04: sd_ack <= f_data[2:0];
			8'h08: begin
				img_mounted  <= f_data[2:0];
				img_readonly <= f_data[4];
			end
			8'h0C: img_size[31:0]  <= f_data;
			8'h10: img_size[63:32] <= f_data;
			8'h14: begin
				sd_buff_addr <= f_data[13:0];
				rb_slot      <= f_data[17:16];
				rb_pend      <= 1'b1;
			end
			default: ;
			endcase
		end
		endcase
	end

	S_IOCTL: if (!ioctl_wait && !ioctl_wr) begin
		ioctl_wr   <= 1'b1;
		ioctl_addr <= 27'(base) + 27'(byte_n);
		ioctl_dout <= cur_byte;
		byte_n     <= byte_n + 2'd1;
		if (byte_n == 2'd3) state <= S_IDLE;
	end

	S_BUFF: begin
		sd_buff_wr   <= 1'b1;
		sd_buff_addr <= base[13:0] + 14'(byte_n);
		sd_buff_dout <= cur_byte;
		byte_n       <= byte_n + 2'd1;
		if (byte_n == 2'd3) state <= S_IDLE;
	end

	default: state <= S_IDLE;
	endcase
end

// ---------------------------------------------------------------- status
// Plain two-flop synchronizers per bit. Values that change while the host
// reads them can tear; the host polls until two reads agree.
reg [31:0] st_sys [0:4];
reg [31:0] st_m   [0:4];
reg [31:0] st_74  [0:4];

always @(posedge clk_sys) begin
	st_sys[0] <= {23'd0, sd_wr, sd_rd, 2'd0, ioctl_wait};
	st_sys[1] <= sd_lba0;
	st_sys[2] <= sd_lba1;
	st_sys[3] <= sd_lba2;
	st_sys[4] <= {18'd0, sd_blk_cnt, rb_byte};
end

assign cd_rd_74  = st_74[0][3];
assign cd_lba_74 = st_74[1];
assign cd_cnt_74 = st_74[4][13:8];

integer i;
always @(posedge clk_74a) begin
	for (i = 0; i < 5; i = i + 1) begin
		st_m[i]  <= st_sys[i];
		st_74[i] <= st_m[i];
	end
	case (bridge_addr[4:2])
	3'd0:    bridge_rd_data <= st_74[0];
	3'd1:    bridge_rd_data <= st_74[1];
	3'd2:    bridge_rd_data <= st_74[2];
	3'd3:    bridge_rd_data <= st_74[3];
	3'd4:    bridge_rd_data <= st_74[4];
	default: bridge_rd_data <= 32'd0;
	endcase
end

endmodule

`default_nettype wire
