// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`default_nettype none

// 48 kHz I2S out for the Pocket, from the template's MCLK/SCLK generator.
//
// The PC-FX mixer output lives on clk_sys. It crosses into clk_74a with a
// toggle handshake: clk_sys copies a sample pair into `hold` and flips `req`;
// clk_74a sees the flip through three registers, by which time `hold` has
// been steady for at least two clk_74a clocks, takes the whole pair at once
// and answers with `ack`. `hold` only changes again after that answer, so no
// sample can ever be taken half old, half new (the old two-register copy of
// the 16-bit buses could tear and made audible ticks).
module pocket_i2s (
	input  wire        clk_74a,
	input  wire        clk_sys,
	input  wire [15:0] audio_l,
	input  wire [15:0] audio_r,
	output reg         audio_mclk,
	output reg         audio_lrck,
	output reg         audio_dac
);

reg [21:0] accum;
localparam [20:0] CYCLE_48KHZ = 21'd122880 * 2;

always @(posedge clk_74a) begin
	accum <= accum + CYCLE_48KHZ;
	if (accum >= 21'd742500) begin
		audio_mclk <= ~audio_mclk;
		accum      <= accum - 21'd742500 + CYCLE_48KHZ;
	end
end

// ---- clk_sys -> clk_74a, whole sample pairs
reg        req = 1'b0;                 // clk_sys
reg        ack = 1'b0;                 // clk_74a
reg [31:0] hold = 32'd0;               // clk_sys, steady while req != ack
reg  [1:0] ack_s = 2'b00;

always @(posedge clk_sys) begin
	ack_s <= {ack_s[0], ack};
	if (ack_s[1] == req) begin
		hold <= {audio_l, audio_r};
		req  <= ~req;
	end
end

reg  [2:0] req_s = 3'b000;
reg [15:0] l_s = 16'd0, r_s = 16'd0;

always @(posedge clk_74a) begin
	req_s <= {req_s[1:0], req};
	if (req_s[2] != ack) begin
		l_s <= hold[31:16];
		r_s <= hold[15:0];
		ack <= req_s[2];
	end
end

// ---- I2S
reg  [1:0] mclk_div;
always @(posedge audio_mclk) mclk_div <= mclk_div + 2'd1;
wire sclk = mclk_div[1] /* synthesis keep */;

reg  [4:0] bit_cnt;
reg [31:0] shift;
reg [15:0] l_f, r_f;

always @(negedge sclk) begin
	bit_cnt <= bit_cnt + 5'd1;
	if (bit_cnt == 5'd31) begin
		audio_lrck <= ~audio_lrck;
		if (audio_lrck) begin
			// starting the left channel: take a new frame
			l_f   <= l_s;
			r_f   <= r_s;
			shift <= {l_s, 16'd0};
		end else begin
			shift <= {r_f, 16'd0};
		end
	end else begin
		shift <= {shift[30:0], 1'b0};
	end
	audio_dac <= shift[31];
end

endmodule

`default_nettype wire
