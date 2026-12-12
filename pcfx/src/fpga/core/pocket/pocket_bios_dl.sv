// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`default_nettype none

// BIOS fetch over APF target commands (clk_74a).
//
// The BIOS data slot is deferload: the Pocket does not push it, the core pulls
// it with "Data slot read" (0x0180) in 1 KB chunks. Every chunk lands at bridge
// address = file offset, which pocket_hps_shim turns into ioctl bytes. A chunk
// is only requested when the shim FIFO has room for all of it, so the Pocket's
// write rate never matters.
//
// The ioctl_download start / end markers go through the same FIFO (as shim
// register writes to 0x3000_0000), so the end marker always arrives after the
// last data byte.
//
// Runs once per bitstream load, after the host has finished slot setup
// (dataslot_allcomplete) and released reset. On a read error it stops with the
// download still open, which keeps the PC-FX in reset.
module pocket_bios_dl #(
	parameter [15:0] SLOT_ID = 16'd0,
	parameter [31:0] SIZE    = 32'h0010_0000,   // 1 MB
	parameter [31:0] CHUNK   = 32'd1024
) (
	input  wire        clk_74a,
	input  wire        reset,                  // power-on (PLL not locked)
	input  wire        reset_n,                // APF
	input  wire        dataslot_allcomplete,

	output reg         target_dataslot_read,
	output wire [15:0] target_dataslot_id,
	output reg  [31:0] target_dataslot_slotoffset,
	output wire [31:0] target_dataslot_bridgeaddr,
	output wire [31:0] target_dataslot_length,
	input  wire        target_dataslot_done,
	input  wire  [2:0] target_dataslot_err,

	// FIFO space, write side of the shim FIFO
	input  wire  [9:0] fifo_wrusedw,

	// shim register writes, merged in front of the shim FIFO
	output reg         ctl_wr,
	output wire [31:0] ctl_addr,
	output reg  [31:0] ctl_data,

	output reg         busy,
	output reg         failed
);

assign target_dataslot_id         = SLOT_ID;
assign target_dataslot_bridgeaddr = target_dataslot_slotoffset;
assign target_dataslot_length     = CHUNK;
assign ctl_addr                   = 32'h3000_0000;

localparam S_WAIT  = 3'd0,   // for setup to finish
           S_START = 3'd1,   // open the download
           S_ROOM  = 3'd2,   // wait for FIFO space
           S_REQ   = 3'd3,   // command pulse
           S_CLR   = 3'd4,   // previous done to clear
           S_DONE  = 3'd5,   // chunk finished
           S_END   = 3'd6,   // close the download
           S_IDLE  = 3'd7;

reg [2:0] st;
reg [3:0] pulse;
reg [1:0] allc_s, rst_s;

// 1 KB = 256 FIFO words; the FIFO holds 1024. Two chunks may be in flight.
wire room = fifo_wrusedw < 10'd512;

always @(posedge clk_74a) begin
	allc_s <= {allc_s[0], dataslot_allcomplete};
	rst_s  <= {rst_s[0], reset_n};
	ctl_wr <= 1'b0;

	if (reset) begin
		st                         <= S_WAIT;
		target_dataslot_read       <= 1'b0;
		target_dataslot_slotoffset <= 32'd0;
		busy                       <= 1'b0;
		failed                     <= 1'b0;
	end else case (st)
	S_WAIT: if (allc_s[1] && rst_s[1]) begin
		busy <= 1'b1;
		st   <= S_START;
	end

	S_START: begin
		ctl_wr   <= 1'b1;
		ctl_data <= 32'h0000_0001;      // index 0, download on
		st       <= S_ROOM;
	end

	S_ROOM: if (room) begin
		target_dataslot_read <= 1'b1;
		pulse <= 4'd0;
		st    <= S_REQ;
	end

	// hold the request a few clocks (edge triggered), then wait for the
	// command handler to clear done from the previous chunk
	S_REQ: begin
		pulse <= pulse + 4'd1;
		if (pulse == 4'd7) begin
			target_dataslot_read <= 1'b0;
			st <= S_CLR;
		end
	end

	S_CLR: if (!target_dataslot_done) st <= S_DONE;

	S_DONE: if (target_dataslot_done) begin
		if (target_dataslot_err != 3'd0) begin
			failed <= 1'b1;
			busy   <= 1'b0;
			st     <= S_IDLE;
		end else if (target_dataslot_slotoffset + CHUNK >= SIZE) begin
			st <= S_END;
		end else begin
			target_dataslot_slotoffset <= target_dataslot_slotoffset + CHUNK;
			st <= S_ROOM;
		end
	end

	S_END: begin
		ctl_wr   <= 1'b1;
		ctl_data <= 32'h0000_0000;      // download off
		busy     <= 1'b0;
		st       <= S_IDLE;
	end

	default: ;
	endcase
end

endmodule

`default_nettype wire
