// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

`default_nettype none

// HuC6261 Y/U/V to the Pocket scaler at one fixed pixel clock.
//
// The 6261 changes its pixel rate per field (5.37, 10.74 or 21.48 MHz, i.e.
// 256, 511 or 1024 pixels a line). The Pocket wants one pixel per
// video_rgb_clock, so the output runs at 21.48 MHz (clk_sys / 2, same PLL,
// edges aligned) and holds the last converted pixel between source pixels.
//
// video_skip drops the repeated clocks, so the scaler sees each source pixel
// once, inside a fixed 256x240 window (see below).
module pocket_video #(
	parameter bit SHOW_DBG = 1'b1      // debug squares in the top-left corner
) (
	input  wire        clk_sys,
	input  wire        clk_pix,
	input  wire        clk_pix90,

	input  wire  [7:0] y,
	input  wire  [7:0] u,
	input  wire  [7:0] v,
	input  wire        hs,
	input  wire        vs,
	input  wire        hblank,
	input  wire        vblank,
	input  wire        ce_pix,

	// debug flags, shown as squares in the top-left corner (red = set)
	input  wire  [3:0] dbg,
	// black picture (clk_sys): hides what the video RAMs still hold from the
	// last game until the BIOS has drawn its own screen
	input  wire        mute,
	// overscan crop like the MiSTer core: 0 = 4 lines per edge (MiSTer
	// default), 1 = 8 lines, 2 = off, 3 = 12 lines, 4 = 16 lines.
	// Cropped lines are sent black.
	input  wire  [2:0] crop,
	// v79 diag: {VDC B disp, VDC B BG enable, VDC B RCR irq flag, VDC B BYR
	// written, KING opaque dot, Rainbow opaque dot}; each line's state is
	// drawn as six 4-pixel bars at the right edge of the NEXT line (green,
	// blue, red, yellow, white, magenta; dark grey = no).
	input  wire  [5:0] vflags,
	// v80 diag: ten 16-bit words shown in hex at the top right, two per row:
	// VDC B RCR BYR / VDS VDW / VCR VSW / {BB,SB,MWR} 6261 PRI1 / PRI2 enables
	input  wire [159:0] vregs,

	output reg  [23:0] video_rgb,
	output wire        video_rgb_clock,
	output wire        video_rgb_clock_90,
	output reg         video_de,
	output reg         video_skip,
	output reg         video_vs,
	output reg         video_hs
);

wire       c_ce, c_hs, c_vs, c_hb, c_vb;
wire [7:0] r, g, b;

yuv2rgb yuv2rgb
(
	.clk      (clk_sys),
	.jfif     (1'b0),
	.ce_pix   (ce_pix),
	.hs       (hs),
	.vs       (vs),
	.hblank   (hblank),
	.vblank   (vblank),
	.y        (y),
	.u        (u),
	.v        (v),
	.ce_pix_o (c_ce),
	.hs_o     (c_hs),
	.vs_o     (c_vs),
	.hblank_o (c_hb),
	.vblank_o (c_vb),
	.r        (r),
	.g        (g),
	.b        (b)
);

// ---------------------------------------------------------------- window
// Scaler slots in video.json: 0 = 256x240 (5.37 MHz pixels), 1 = 512x240
// (10.74 MHz; 21.48 MHz modes send every other pixel). The pixel rate is
// measured from the spacing of ce_pix and chosen once per frame. Each line's
// window starts at the first active source pixel and lasts exactly W pixels
// (black past the end of the source line); a frame takes the first H lines
// that have active pixels.
localparam int H = 240;

reg  [3:0] gap_cnt = 4'd0, gap = 4'd8;
reg  [1:0] fmode = 2'd0;             // 0: 5.37, 1: 10.74, 2: 21.48 MHz
// A new pixel rate is taken only after 8 frames in a row agree: a single
// odd gap measurement must not flip the scaler mode (the picture jumped).
reg  [1:0] fcand = 2'd0;
reg  [2:0] fcnt  = 3'd0;
reg        half = 1'b0;              // 21.48 MHz: pixel pair phase
always @(posedge clk_sys) begin
	if (c_ce) begin
		gap     <= gap_cnt + 4'd1;
		gap_cnt <= 4'd0;
	end else if (gap_cnt != 4'd15) begin
		gap_cnt <= gap_cnt + 4'd1;
	end
end
wire [1:0] lmode = (gap >= 4'd6) ? 2'd0 : (gap >= 4'd3) ? 2'd1 : 2'd2;
wire [9:0] W     = (fmode == 2'd0) ? 10'd256 : 10'd512;

// pixels taken into the window (every other one at 21.48 MHz)
wire       p_ce  = c_ce && (fmode != 2'd2 || !half);

reg        hs_c = 1'b0, vs_c = 1'b0;
reg  [9:0] xn = 10'd0;         // pixels sent this line
reg  [8:0] yn = 9'd0;          // lines sent this frame
reg        run = 1'b0;         // inside this line's window
reg        line_used = 1'b0;

// Hand-off to clk_pix: value, DE and a toggle per source pixel.
reg [23:0] px;
reg        px_hs = 1'b0, px_vs = 1'b0, px_de = 1'b0, px_tog = 1'b0;

wire act = !(c_hb || c_vb);

always @(posedge clk_sys) begin
	if (c_ce) half <= !half;
	if (p_ce) begin
		hs_c <= c_hs;
		vs_c <= c_vs;
		if (c_vs && !vs_c) begin
			if (lmode == fmode) begin
				fcnt <= 3'd0;
			end else if (lmode != fcand) begin
				fcand <= lmode;
				fcnt  <= 3'd1;
			end else if (fcnt == 3'd7) begin
				fmode <= lmode;
				fcnt  <= 3'd0;
			end else begin
				fcnt <= fcnt + 3'd1;
			end
			yn        <= 9'd0;
			run       <= 1'b0;
			line_used <= 1'b0;
		end else if (c_hs && !hs_c) begin
			if (line_used && yn != 9'(H)) yn <= yn + 9'd1;
			run       <= 1'b0;
			line_used <= 1'b0;
			xn        <= 10'd0;
		end else if (run) begin
			if (xn == W - 10'd1) run <= 1'b0;
			xn <= xn + 10'd1;
		end else if (act && !line_used && yn != 9'(H)) begin
			run       <= 1'b1;
			line_used <= 1'b1;
			xn        <= 10'd1;
		end

		px_hs  <= c_hs;
		px_vs  <= c_vs;
		px_tog <= ~px_tog;
	end
end

// px / px_de follow the window state above one source pixel later, so
// compute them from the same conditions.
wire start = act && !line_used && yn != 9'(H) && !run &&
             !(c_vs && !vs_c) && !(c_hs && !hs_c);

wire win   = start || (run && !(c_hs && !hs_c) && !(c_vs && !vs_c));

// Debug squares: 8x8 each, 10 pixels apart, on the first 8 window lines.
reg  [3:0] dbg_s1, dbg_s;
always @(posedge clk_sys) begin
	dbg_s1 <= dbg;
	dbg_s  <= dbg_s1;
end

wire [9:0] x_cur = start ? 10'd0 : xn;
wire       dsq   = yn < 9'd8 && x_cur < 10'd40 &&
                   (x_cur < 10'd8  || (x_cur >= 10'd10 && x_cur < 10'd18) ||
                    (x_cur >= 10'd20 && x_cur < 10'd28) || x_cur >= 10'd30);
wire       dbit  = x_cur < 10'd10 ? dbg_s[0] : x_cur < 10'd20 ? dbg_s[1] :
                   x_cur < 10'd30 ? dbg_s[2] : dbg_s[3];

reg  [2:0] crop_s1, crop_s;
always @(posedge clk_sys) begin
	crop_s1 <= crop;
	crop_s  <= crop_s1;
end
wire [4:0] crop_n   = crop_s == 3'd0 ? 5'd4 : crop_s == 3'd1 ? 5'd8 :
                      crop_s == 3'd3 ? 5'd12 : crop_s == 3'd4 ? 5'd16 : 5'd0;
wire       crop_ln  = yn < {4'd0, crop_n} || yn >= 9'(H) - {4'd0, crop_n};

// v79 diag: per-line VDC B state
reg  [5:0] vf_acc = 6'd0, vf_line = 6'd0;
reg        rcr_q = 1'b0;
always @(posedge clk_sys) begin
	rcr_q <= vflags[3];
	if (p_ce && c_hs && !hs_c) begin
		vf_line <= vf_acc;
		vf_acc  <= 6'd0;
	end else begin
		if (act && vflags[5]) vf_acc[5] <= 1'b1;
		if (act && vflags[4]) vf_acc[4] <= 1'b1;
		if (vflags[3] && !rcr_q) vf_acc[3] <= 1'b1;
		if (vflags[2]) vf_acc[2] <= 1'b1;
		if (act && vflags[1]) vf_acc[1] <= 1'b1;
		if (act && vflags[0]) vf_acc[0] <= 1'b1;
	end
end
// v80 diag: register words in hex, latched once per frame
reg  [159:0] vr_f = 160'd0;
always @(posedge clk_sys) if (p_ce && c_vs && !vs_c) vr_f <= vregs;
// 3x5 hex font, rows top to bottom, 3 bits each (MSB left)
function automatic [14:0] hexfont(input [3:0] d);
	case (d)
		4'h0: hexfont = 15'b111_101_101_101_111;
		4'h1: hexfont = 15'b010_110_010_010_111;
		4'h2: hexfont = 15'b111_001_111_100_111;
		4'h3: hexfont = 15'b111_001_111_001_111;
		4'h4: hexfont = 15'b101_101_111_001_001;
		4'h5: hexfont = 15'b111_100_111_001_111;
		4'h6: hexfont = 15'b111_100_111_101_111;
		4'h7: hexfont = 15'b111_001_010_010_010;
		4'h8: hexfont = 15'b111_101_111_101_111;
		4'h9: hexfont = 15'b111_101_111_001_111;
		4'hA: hexfont = 15'b111_101_111_101_101;
		4'hB: hexfont = 15'b110_101_110_101_110;
		4'hC: hexfont = 15'b111_100_100_100_111;
		4'hD: hexfont = 15'b110_101_101_101_110;
		4'hE: hexfont = 15'b111_100_111_100_111;
		default: hexfont = 15'b111_100_111_100_100;
	endcase
endfunction
wire [9:0] hx    = x_cur - (W - 10'd88);   // 64 px: two 32 px word slots
wire       hreg  = x_cur >= W - 10'd88 && x_cur < W - 10'd24 && yn < 9'd40;
wire [2:0] hrow  = yn[5:3];
wire [3:0] hword = {hrow, 1'b0} + {3'd0, hx[5]};            // 0..9
wire [2:0] hdig  = hx[4:2];                                  // 0..3 used
wire [1:0] hpx   = hx[1:0];
wire [2:0] hgy   = yn[2:0];
wire [15:0] hval = vr_f[159 - {hword, 4'd0} -: 16];
wire [3:0] hnib  = hdig == 3'd0 ? hval[15:12] : hdig == 3'd1 ? hval[11:8] :
                   hdig == 3'd2 ? hval[7:4] : hval[3:0];
wire [14:0] hg   = hexfont(hnib);
wire       hon   = hreg && hdig[2] == 1'b0 && hpx != 2'd3 && hgy < 3'd5 &&
                   hg[14 - (hgy * 3 + {1'b0, hpx})];
wire       hbox  = hreg;

wire [9:0] vx    = x_cur - (W - 10'd24);
wire       vbar  = x_cur >= W - 10'd24;
wire [2:0] vsel  = vx[4:2];
wire       vbit  = vf_line[3'd5 - vsel];
wire [23:0] vcol = !vbit ? 24'h202020 :
                   vsel == 3'd0 ? 24'h00FF00 : vsel == 3'd1 ? 24'h3060FF :
                   vsel == 3'd2 ? 24'hFF0000 : vsel == 3'd3 ? 24'hFFFF00 :
                   vsel == 3'd4 ? 24'hFFFFFF : 24'hFF00FF;

always @(posedge clk_sys) begin
	if (p_ce) begin
		px_de <= win;
		px    <= (SHOW_DBG && win && dsq) ? (dbit ? 24'hFF0000 : 24'h00A000) :
		         (SHOW_DBG && win && vbar) ? vcol :
		         (SHOW_DBG && win && hbox) ? (hon ? 24'hFFFFFF : 24'h000040) :
		         (win && act && !mute && !crop_ln) ? {r, g, b} : 24'd0;
	end
end

// ---------------------------------------------------------------- clk_pix
// One unskipped clock per source pixel. HS / VS are one-clock pulses on
// their leading edges; an HS within 3 clocks of VS waits until it is 3 clocks
// past.
reg       hs_q = 1'b0, vs_q = 1'b0, tog_q = 1'b0, hs_pend = 1'b0;
reg [1:0] vs_age = 2'd3;

wire hs_edge = px_hs && !hs_q;
wire vs_edge = px_vs && !vs_q;
wire hs_ok   = !vs_edge && vs_age == 2'd3;

reg  [1:0] slot_s1, slot_74;
always @(posedge clk_pix) begin
	slot_s1 <= {1'b0, fmode != 2'd0};
	slot_74 <= slot_s1;
end

always @(posedge clk_pix) begin
	hs_q  <= px_hs;
	vs_q  <= px_vs;
	tog_q <= px_tog;

	video_vs <= vs_edge;
	if (vs_edge)                vs_age <= 2'd0;
	else if (vs_age != 2'd3)    vs_age <= vs_age + 2'd1;

	video_hs <= 1'b0;
	if (hs_edge || hs_pend) begin
		if (hs_ok) begin
			video_hs <= 1'b1;
			hs_pend  <= 1'b0;
		end else begin
			hs_pend  <= 1'b1;
		end
	end

	video_de   <= px_de;
	video_skip <= px_de && (px_tog == tog_q);
	// outside DE: the end-of-line word "set scaler slot" (slot in 23:13),
	// only on the clock after DE falls (during VS these bits are frame flags)
	video_rgb  <= px_de ? px : (video_de && !vs_edge) ? {9'd0, slot_74, 13'd0} : 24'd0;
end

assign video_rgb_clock    = clk_pix;
assign video_rgb_clock_90 = clk_pix90;

endmodule

`default_nettype wire
