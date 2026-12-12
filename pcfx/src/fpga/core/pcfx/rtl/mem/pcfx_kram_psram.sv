// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`timescale 1ns/1ps
`default_nettype none

// One KRAM (A or B, 256K x 16) in one Pocket cellular RAM die, used in its
// power-up asynchronous mode (address/data multiplexed, CLK low, CRE low).
//
// pcfx_memory starts an access on the clk_sdram edge that takes a KING
// request (at_d1) and hands kx_q to the board XF_KR clocks later, exactly as
// it did with the SDRAM; this port only has to finish inside that window.
// At 128.86 MHz (7.76 ns a clock), counted from the first clock with CE low:
//
//   S0-S2  CE low, ADV low, address on A21:16 / DQ15:0        (23.3 ns)
//   S3     ADV high, address held                             (7.8 ns hold)
//   read:  S4 DQ released, OE low; DQ sampled on the edge that ends S15
//          (124 ns after ADV fell, 93 ns after OE fell); S16 q out
//   write: S4 data on DQ, WE low through S10 (54 ns); S11 WE high, data
//          held; end of S11 CE high, DQ released
//
// v65: one more clock of address setup before ADV rises and of address hold
// after it (the AD-muxed DQ pins run at 4 mA and their timing is not
// analysed), and a later read sample. Counted from the request edge a read
// is done after 18 clocks and a write after 13, against the 21 the board
// allows. 70 ns parts need tAA 70 / tOE 20 / tWP 45 ns.
module pcfx_kram_psram (
	input  wire        clk,
	input  wire        rst,

	input  wire        start,
	input  wire        we,
	input  wire [17:0] addr,          // {row[8:0], col[8:0]}
	input  wire  [1:0] be,            // byte enables, active high
	input  wire [15:0] d,
	output logic       rd_done,       // one-clock pulse, q valid with it
	output logic       wr_done,       // one-clock pulse
	output logic [15:0] q,

	output logic [21:16] cram_a,
	inout  wire  [15:0] cram_dq,
	output logic        cram_adv_n,
	output logic        cram_ce_n,
	output logic        cram_oe_n,
	output logic        cram_we_n,
	output logic        cram_ub_n,
	output logic        cram_lb_n
);

logic  [4:0] st;          // clock within the access
logic        busy, w;
// The request is registered here first: its fields come from clk_sys and
// the pins' output registers sit in the I/O cells, too far for one clock.
logic        pend, we_r;
logic [17:0] addr_r;
logic  [1:0] be_r;
logic [15:0] d_r;
logic [15:0] dq_out;
logic        dq_oe;
logic [15:0] dq_in;
logic [15:0] dq_wr;
// After power-on the whole die is written with zeros, so the last game's
// pictures are gone before the BIOS turns the display on (about 26 ms; the
// board waits for the BIOS load, which takes far longer).
logic        clr_run;
logic [17:0] clr_a;

assign cram_dq = dq_oe ? dq_out : 16'hZZZZ;

// Address and data outputs carry no reset: they only matter while CE is low
// or dq_oe is set, and both are reset below. Keeping rst out of their load
// enables takes the reset fan-out off the pin registers' paths.
always_ff @(posedge clk) begin
	if (!busy && pend) begin
		cram_a <= {4'd0, addr_r[17:16]};
		dq_out <= addr_r[15:0];
	end else if (busy && st == 5'd3 && w)
		dq_out <= dq_wr;
end

// Input register at the pin (FAST_INPUT_REGISTER in the qsf).
always_ff @(posedge clk) dq_in <= cram_dq;

always_ff @(posedge clk) begin
	rd_done <= 1'b0;
	wr_done <= 1'b0;
	if (rst) begin
		busy       <= 1'b0;
		pend       <= 1'b0;
		st         <= 5'd0;
		cram_ce_n  <= 1'b1;
		cram_adv_n <= 1'b1;
		cram_oe_n  <= 1'b1;
		cram_we_n  <= 1'b1;
		cram_ub_n  <= 1'b1;
		cram_lb_n  <= 1'b1;
		dq_oe      <= 1'b0;
		clr_run    <= 1'b1;
		clr_a      <= 18'd0;
	end else if (!busy) begin
		pend <= 1'b0;
		if (clr_run && !pend) begin
			pend   <= 1'b1;
			we_r   <= 1'b1;
			addr_r <= clr_a;
			be_r   <= 2'b11;
			d_r    <= 16'd0;
			clr_a  <= clr_a + 18'd1;
			if (clr_a == 18'h3FFFF) clr_run <= 1'b0;
		end else if (start && !pend) begin
			pend   <= 1'b1;
			we_r   <= we;
			addr_r <= addr;
			be_r   <= be;
			d_r    <= d;
		end else if (pend) begin
			busy       <= 1'b1;
			st         <= 5'd0;
			w          <= we_r;
			cram_ce_n  <= 1'b0;
			cram_adv_n <= 1'b0;
			dq_oe      <= 1'b1;
			cram_ub_n  <= we_r ? !be_r[1] : 1'b0;
			cram_lb_n  <= we_r ? !be_r[0] : 1'b0;
			// write data is driven from S4
			dq_wr      <= d_r;
		end
	end else begin
		st <= st + 5'd1;
		case (st)
		5'd2: cram_adv_n <= 1'b1;                 // end of S2: ADV rises
		5'd3: begin                               // end of S3: address hold done
			if (w) begin
				cram_we_n <= 1'b0;
			end else begin
				dq_oe     <= 1'b0;
				cram_oe_n <= 1'b0;
			end
		end
		5'd10: if (w) cram_we_n <= 1'b1;         // end of S10
		5'd11: if (w) begin                       // end of S11
			cram_ce_n <= 1'b1;
			dq_oe     <= 1'b0;
			cram_ub_n <= 1'b1;
			cram_lb_n <= 1'b1;
			busy      <= 1'b0;
			wr_done   <= 1'b1;
		end
		5'd15: if (!w) begin                      // end of S15: data in dq_in next
			cram_oe_n <= 1'b1;
			cram_ce_n <= 1'b1;
			cram_ub_n <= 1'b1;
			cram_lb_n <= 1'b1;
		end
		5'd16: if (!w) begin
			q       <= dq_in;
			busy    <= 1'b0;
			rd_done <= 1'b1;
		end
		default: ;
		endcase
	end
end

endmodule

`default_nettype wire
