// PCFX Pocket 0.8 - Analogue Pocket port of PC-FX_MiSTer (Kitrinx). New file for the port.
// GNU General Public License version 2, see LICENSE.

// PC-FX for Analogue Pocket: board wiring.
//
// The middle of this file (BOOT .. CD host) is PCFX.sv from PC-FX_MiSTer with
// the MiSTer framework taken out:
//   - hps_io            -> pocket_hps_shim (APF bridge)
//   - pll (50 MHz ref)  -> pcfx_pll (74.25 MHz ref)
//   - VDC VRAM in M10K  -> VDC A in M10K, VDC B in Pocket SRAM (pcfx_vram_sram)
//   - savestates (DDR3) -> removed for now, SAVESTATE = 0
//   - pcfx_video        -> pocket_video (fixed 21.48 MHz pixel clock)
//   - OSD status bits   -> defaults
//
// Copyright of the PC-FX core: Jamie Blanks and contributors, GPL-2.0
// (see ../pcfx/LICENSE_PCFX). Pocket glue: GPL-2.0.

`default_nettype none

module pcfx_pocket (
	input  wire        clk_74a,
	input  wire        reset_n,          // APF, clk_74a

	// APF bridge, clk_74a
	input  wire [31:0] bridge_addr,
	input  wire        bridge_wr,
	input  wire [31:0] bridge_wr_data,
	output wire [31:0] shim_rd_data,
	output wire [31:0] bkram_rd_data,    // 0x4000_0000: backup SRAM (save)

	// APF target commands (BIOS fetch), clk_74a
	input  wire        dataslot_allcomplete,
	output wire        target_dataslot_read,
	output wire        target_dataslot_getfile,   // .bin path, for the .cue beside it
	output wire        target_dataslot_openfile,
	output wire [15:0] target_dataslot_id,
	output wire [31:0] target_dataslot_slotoffset,
	output wire [31:0] target_dataslot_bridgeaddr,
	output wire [31:0] target_dataslot_length,
	input  wire        target_dataslot_done,
	input  wire  [2:0] target_dataslot_err,
	output wire  [9:0] datatable_addr,
	input  wire [31:0] datatable_q,
	output wire        datatable_wren,
	output wire [31:0] datatable_data,
	input  wire        bridge_rd,

	input  wire [31:0] cont1_key,
	input  wire [31:0] cont2_key,

	// SDRAM
	output wire        SDRAM_CLK,
	output wire        SDRAM_CKE,
	output wire [12:0] SDRAM_A,
	output wire  [1:0] SDRAM_BA,
	inout  wire [15:0] SDRAM_DQ,
	output wire        SDRAM_DQML,
	output wire        SDRAM_DQMH,
	output wire        SDRAM_nCAS,
	output wire        SDRAM_nRAS,
	output wire        SDRAM_nWE,

	// cellular RAM 0 / 1 (KRAM A / B, PCFX_KRAM_PSRAM)
	output wire [21:16] cram0_a,
	inout  wire [15:0] cram0_dq,
	output wire        cram0_adv_n,
	output wire        cram0_ce_n,
	output wire        cram0_oe_n,
	output wire        cram0_we_n,
	output wire        cram0_ub_n,
	output wire        cram0_lb_n,
	output wire [21:16] cram1_a,
	inout  wire [15:0] cram1_dq,
	output wire        cram1_adv_n,
	output wire        cram1_ce_n,
	output wire        cram1_oe_n,
	output wire        cram1_we_n,
	output wire        cram1_ub_n,
	output wire        cram1_lb_n,

	// SRAM (VDC VRAM)
	output wire [16:0] sram_a,
	inout  wire [15:0] sram_dq,
	output wire        sram_oe_n,
	output wire        sram_we_n,
	output wire        sram_ub_n,
	output wire        sram_lb_n,

	// video to the Pocket scaler
	output wire [23:0] video_rgb,
	output wire        video_rgb_clock,
	output wire        video_rgb_clock_90,
	output wire        video_de,
	output wire        video_skip,
	output wire        video_vs,
	output wire        video_hs,

	// audio
	output wire        audio_mclk,
	output wire        audio_lrck,
	output wire        audio_dac,

	output wire        pll_locked_o
);

wire SDRAM_nCS;   // the Pocket SDRAM has no chip select pin

///////////////////////   CLOCKS   ///////////////////////////////

wire clk_sys, clk_sdram, clk_vid, clk_cap, clk_pix, clk_pix90, pll_locked;
wire dps_phase_en, dps_updn, dps_phase_done;

pcfx_pll pll
(
	.refclk     (clk_74a),
	.rst        (1'b0),
	.outclk_0   (clk_sys),        // 42.954545 MHz
	.outclk_1   (clk_sdram),      // 128.863636 MHz
	.outclk_2   (clk_vid),        // 85.909091 MHz
	.outclk_3   (clk_cap),        // 128.863636 MHz, phase stepped
	.outclk_4   (clk_pix),        // 21.477272 MHz
	.outclk_5   (clk_pix90),      // 21.477272 MHz, 90 degrees
	.locked     (pll_locked),
	.scanclk    (clk_sys),
	.cntsel     (5'd3),           // outclk_3
	.phase_en   (dps_phase_en),
	.updn       (dps_updn),
	.phase_done (dps_phase_done)
);

assign pll_locked_o = pll_locked;

// APF reset into clk_sys
reg [2:0] rst_sync = 3'b111;
always @(posedge clk_sys) rst_sync <= {rst_sync[1:0], ~reset_n};
wire core_reset = rst_sync[2];

///////////////////////   HPS STAND-IN   /////////////////////////

wire         ioctl_download;
wire  [15:0] ioctl_index;
wire         ioctl_wr;
wire  [26:0] ioctl_addr;
wire   [7:0] ioctl_dout;
wire         ioctl_wait;
wire   [5:0] cd_sd_blk_cnt;

wire  [31:0] sd_lba[3];
wire   [2:0] sd_rd, sd_wr, sd_ack;
wire  [13:0] sd_buff_addr;
wire   [7:0] sd_buff_dout;
wire   [7:0] sd_buff_din[3];
wire         sd_buff_wr;
wire   [2:0] img_mounted;
wire         img_readonly;
wire  [63:0] img_size;

wire        dl_ctl_wr, bios_busy, bios_failed;
wire [31:0] dl_ctl_addr, dl_ctl_data;
wire  [9:0] shim_fifo_used;
reg   [1:0] locked_74;
always @(posedge clk_74a) locked_74 <= {locked_74[0], pll_locked};

wire        cd_rd_74;
wire [31:0] cd_lba_74;
wire  [5:0] cd_cnt_74;
wire        toc_ok, cd_err;

// APF bridge reads: the data of a read is sampled at the next read strobe,
// so it is served from the address latched at its own strobe and held
reg [31:0] rd_addr_l = 32'd0;
always @(posedge clk_74a) if (bridge_rd) rd_addr_l <= bridge_addr;
// 0x4100_0000: the loader's file path buffer (APF get/open file structs)
wire [31:0] pm_q, bkr_q;
assign bkram_rd_data = rd_addr_l[27:24] == 4'h1 ? pm_q : bkr_q;

pocket_loader loader_apf
(
	.clk_74a                    (clk_74a),
	.reset                      (~locked_74[1]),
	.reset_n                    (reset_n),
	.dataslot_allcomplete       (dataslot_allcomplete),
	.target_dataslot_read       (target_dataslot_read),
	.target_dataslot_getfile    (target_dataslot_getfile),
	.target_dataslot_openfile   (target_dataslot_openfile),
	.pm_addr                    (rd_addr_l[8:2]),
	.pm_q                       (pm_q),
	.target_dataslot_id         (target_dataslot_id),
	.target_dataslot_slotoffset (target_dataslot_slotoffset),
	.target_dataslot_bridgeaddr (target_dataslot_bridgeaddr),
	.target_dataslot_length     (target_dataslot_length),
	.target_dataslot_done       (target_dataslot_done),
	.target_dataslot_err        (target_dataslot_err),
	.bridge_addr                (bridge_addr),
	.bridge_wr                  (bridge_wr),
	.bridge_wr_data             (bridge_wr_data),
	.datatable_addr             (datatable_addr),
	.datatable_q                (datatable_q),
	.datatable_wren             (datatable_wren),
	.datatable_data             (datatable_data),
	.fifo_wrusedw               (shim_fifo_used),
	.cd_rd                      (cd_rd_74),
	.cd_lba                     (cd_lba_74),
	.cd_cnt                     (cd_cnt_74),
	.ctl_wr                     (dl_ctl_wr),
	.ctl_addr                   (dl_ctl_addr),
	.ctl_data                   (dl_ctl_data),
	.busy                       (bios_busy),
	.failed                     (bios_failed),
	.toc_ok                     (toc_ok),
	.cd_err                     (cd_err)
);

pocket_hps_shim hps
(
	.clk_74a        (clk_74a),
	.clk_sys        (clk_sys),
	.reset          (~pll_locked),
	.bridge_addr    (bridge_addr),
	.bridge_wr      (bridge_wr),
	.bridge_wr_data (bridge_wr_data),
	.bridge_rd_data (shim_rd_data),
	.ctl_wr         (dl_ctl_wr),
	.ctl_addr       (dl_ctl_addr),
	.ctl_data       (dl_ctl_data),
	.fifo_wrusedw   (shim_fifo_used),
	.cd_rd_74       (cd_rd_74),
	.cd_lba_74      (cd_lba_74),
	.cd_cnt_74      (cd_cnt_74),
	.ioctl_download (ioctl_download),
	.ioctl_index    (ioctl_index),
	.ioctl_wr       (ioctl_wr),
	.ioctl_addr     (ioctl_addr),
	.ioctl_dout     (ioctl_dout),
	.ioctl_wait     (ioctl_wait),
	.sd_lba0        (sd_lba[0]),
	.sd_lba1        (sd_lba[1]),
	.sd_lba2        (sd_lba[2]),
	.sd_blk_cnt     (cd_sd_blk_cnt),
	.sd_rd          (sd_rd),
	.sd_wr          (sd_wr),
	.sd_ack         (sd_ack),
	.sd_buff_addr   (sd_buff_addr),
	.sd_buff_dout   (sd_buff_dout),
	.sd_buff_din0   (sd_buff_din[0]),
	.sd_buff_din1   (sd_buff_din[1]),
	.sd_buff_din2   (sd_buff_din[2]),
	.sd_buff_wr     (sd_buff_wr),
	.img_mounted    (img_mounted),
	.img_readonly   (img_readonly),
	.img_size       (img_size)
);

///////////////////////   DIAG CD SECTOR CHECK   ///////////////
// v66: every Mode 1 sector the loader hands the CD drive (slot 0) is
// checked as it arrives: its EDC (CRC over bytes 0..2063, stored at
// 2064..2067) and its header address (BCD MSF at 12..14) against the block
// the drive asked for. Zero blocks (gaps, before 00:02:00) and audio have no
// sync pattern and are skipped. Sticky until the core is reloaded.
// v74: CD sector check (v66 diag) removed to free logic.

///////////////////////   DIAG LAYER MENU   //////////////////////

// interact.json checkboxes "Hide ...": bridge writes to 0x6000_0000 + 4n,
// bit 0 = hide layer n (0 VDC A, 1 VDC B, 2..5 KING BG0..3, 6 Rainbow).
// Static settings, so a plain two-flop sync into clk_sys is enough.
reg  [8:0] layer_hide_74 = 9'd0;
// v73: 0x6000_0024 = overscan crop (0 = 4 lines, 1 = 8 lines, 2 = off)
reg  [2:0] crop_74 = 3'd0;
always @(posedge clk_74a) begin
	if (bridge_wr && bridge_addr[31:28] == 4'h6 && bridge_addr[5:2] <= 4'd8)
		layer_hide_74[bridge_addr[5:2]] <= bridge_wr_data[0];
	if (bridge_wr && bridge_addr[31:28] == 4'h6 && bridge_addr[5:2] == 4'd9)
		crop_74 <= bridge_wr_data[2:0];
end

(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
reg  [8:0] layer_hide_m = 9'd0;
reg  [8:0] layer_hide_s = 9'd0;
always @(posedge clk_sys) begin
	layer_hide_m <= layer_hide_74;
	layer_hide_s <= layer_hide_m;
end

///////////////////////   PADS   /////////////////////////////////

// MiSTer joystick bits: 0 R, 1 L, 2 D, 3 U, 4 I .. 9 VI, 10 Select, 11 Run,
// 13 Mode 1, 14 Mode 2. Pocket: A = I, B = II, X = III, Y = IV, L = V,
// R = VI, L3/R3 (dock pads) = Mode 1 / Mode 2.
function automatic [31:0] pocket_to_joy(input [31:0] k);
	pocket_to_joy = {17'd0, k[13], k[12], 1'b0, k[15], k[14], k[9], k[8],
	                 k[7], k[6], k[5], k[4], k[0], k[1], k[2], k[3]};
endfunction

reg  [31:0] joy0_r, joy0_m, joy1_r, joy1_m;
always @(posedge clk_sys) begin
	joy0_m <= pocket_to_joy(cont1_key); joy0_r <= joy0_m;
	joy1_m <= pocket_to_joy(cont2_key); joy1_r <= joy1_m;
end
wire  [31:0] joy0 = joy0_r, joy1 = joy1_r, joy2 = 32'd0, joy3 = 32'd0, joy4 = 32'd0;
wire  [24:0] ps2_mouse = 25'd0;

reg          mode_info_req = 1'b0;
reg    [7:0] mode_info     = 8'd0;

///////////////////////   SAVESTATES OFF   ///////////////////////


wire [15:0] vram0_a, vram0_d, vram0_q, vram1_a, vram1_d, vram1_q;
wire        vram0_rd_n, vram0_wr_n, vram1_rd_n, vram1_wr_n, vram_ce;
///////////////////////   BOOT   /////////////////////////////////

// The board stays in reset with memory frozen until the SDRAM is up and a
// BIOS is loaded. Memory thaws first; the board runs once it has.
wire bios_loaded, frozen;
wire bios_dl = ioctl_download && ioctl_index == 16'd0;
wire bk_loading, pause_req;
wire hold    = core_reset | bios_dl | ~bios_loaded | bk_loading;

reg       board_reset = 1'b1;
reg       run         = 1'b0;
reg       freeze      = 1'b1;
reg [19:0] hold_cnt   = 20'hFFFFF;

always @(posedge clk_sys) begin
	if (hold) begin
		board_reset <= 1'b1;
		run         <= 1'b0;
		freeze      <= 1'b1;
		hold_cnt    <= 20'hFFFFF;
	end else if (hold_cnt != 20'd0) begin
		// Any reset lasts about 24 ms, like the power switch.
		hold_cnt <= hold_cnt - 20'd1;
	end else if (pause_req) begin
		// Stopped, not reset, while a savestate is copied.
		run    <= 1'b0;
		freeze <= 1'b1;
	end else if (freeze) begin
		if (frozen) freeze <= 1'b0;
	end else if (!frozen) begin
		// Together with run, so the first clock out of reset carries ce_sck.
		board_reset <= 1'b0;
		run         <= 1'b1;
	end
end

wire        paused = freeze && frozen && !run;

// Boot hold state on the keyboard LEDs: caps = hold (blinks for a pause),
// num = freeze, scroll = frozen.
reg  [23:0] led_blink = 24'd0;
always @(posedge clk_sys) led_blink <= led_blink + 24'd1;
wire [2:0] dbg_led = {frozen, freeze, hold | (pause_req & led_blink[23])};
wire        bk_req, bk_we, bk_ack, ld_req, ld_we, ld_ack, sv_req, sv_we, sv_ack;
wire [23:0] bk_addr, ld_addr, sv_addr;
wire [15:0] bk_d, ld_d, sv_d, bk_q;
wire  [1:0] bk_be, ld_be, sv_be;
wire [31:0] bios_crc;

bios_loader bios_loader
(
	.clk            (clk_sys),
	.reset          (~pll_locked),
	.ioctl_download (ioctl_download),
	.ioctl_index    (ioctl_index),
	.ioctl_wr       (ioctl_wr),
	.ioctl_addr     (ioctl_addr),
	.ioctl_dout     (ioctl_dout),
	.ioctl_wait     (ioctl_wait),
	.bk_req         (ld_req),
	.bk_we          (ld_we),
	.bk_addr        (ld_addr),
	.bk_d           (ld_d),
	.bk_be          (ld_be),
	.bk_ack         (ld_ack),
	.loaded         (bios_loaded),
	.crc            (bios_crc)
);

// Internal backup SRAM on slot 1 and the FX-BMP card on slot 2.
wire        sv_mem_sel, sv_mem_we, sv_own, sv_gnt, bram_we;
wire        fx_cs_n, fx_wr_n;
wire [14:0] sv_mem_addr;
wire  [7:0] sv_mem_wdata, sv_din;
wire [15:0] ss_mem_rdata;
wire [31:0] sv_lba;
wire        bg_req, bg_we, bg_ack, card_in;
wire [15:0] bg_addr, bg_d, bg_q;

save_slot save_slot
(
	.clk          (clk_sys),
	.reset        (~pll_locked),
	.img_mounted  (img_mounted[2:1]),
	.img_readonly (img_readonly),
	.img_size     (img_size),
	.sd_lba       (sv_lba),
	.sd_rd        (sd_rd[2:1]),
	.sd_wr        (sd_wr[2:1]),
	.sd_ack       (sd_ack[2:1]),
	.sd_buff_addr (sd_buff_addr[8:0]),
	.sd_buff_dout (sd_buff_dout),
	.sd_buff_din  (sv_din),
	.sd_buff_wr   (sd_buff_wr),
	.osd_status   (1'b0),
	.bram_we      (bram_we),
	.fx_we        (!fx_cs_n && !fx_wr_n),
	.running      (run),
	.loading      (bk_loading),
	.card_in      (card_in),
	.paused       (paused),
	.own_req      (sv_own),
	.gnt          (sv_gnt),
	.mem_sel      (sv_mem_sel),
	.mem_addr     (sv_mem_addr),
	.mem_we       (sv_mem_we),
	.mem_wdata    (sv_mem_wdata),
	.mem_rdata    (ss_mem_rdata[7:0]),
	.bk_req       (sv_req),
	.bk_we        (sv_we),
	.bk_addr      (sv_addr),
	.bk_d         (sv_d),
	.bk_be        (sv_be),
	.bk_ack       (sv_ack),
	.bg_req       (bg_req),
	.bg_we        (bg_we),
	.bg_addr      (bg_addr),
	.bg_d         (bg_d),
	.bg_ack       (bg_ack),
	.bg_q         (bg_q)
);

assign sd_lba[1]      = sv_lba;
assign sd_lba[2]      = sv_lba;
assign sd_buff_din[1] = sv_din;
assign sd_buff_din[2] = sv_din;

// The memory ports that need the board stopped: loader, backup files,
// savestates.
wire        st_own, st_gnt, st_req, st_we, st_ack, st_mem_sel, st_mem_we;
wire [23:0] st_addr;
wire [15:0] st_d, st_mem_wdata;
wire  [1:0] st_be;
wire  [2:0] st_mem_chip, ss_mem_chip;
wire [16:0] st_mem_addr, ss_mem_addr;
wire        ss_mem_sel, ss_mem_we;
wire [15:0] ss_mem_wdata;

pcfx_bulk_arb pcfx_bulk_arb
(
	.clk          (clk_sys),
	.reset        (~pll_locked),
	.c0_req       (ld_req),
	.c0_we        (ld_we),
	.c0_addr      (ld_addr),
	.c0_d         (ld_d),
	.c0_be        (ld_be),
	.c0_ack       (ld_ack),
	.c1_own       (sv_own),
	.c1_gnt       (sv_gnt),
	.c1_req       (sv_req),
	.c1_we        (sv_we),
	.c1_addr      (sv_addr),
	.c1_d         (sv_d),
	.c1_be        (sv_be),
	.c1_ack       (sv_ack),
	.c1_ssm_chip  (3'd3),
	.c1_ssm_sel   (sv_mem_sel),
	.c1_ssm_addr  ({2'd0, sv_mem_addr}),
	.c1_ssm_we    (sv_mem_we),
	.c1_ssm_wdata ({8'd0, sv_mem_wdata}),
	.c2_own       (st_own),
	.c2_gnt       (st_gnt),
	.c2_req       (st_req),
	.c2_we        (st_we),
	.c2_addr      (st_addr),
	.c2_d         (st_d),
	.c2_be        (st_be),
	.c2_ack       (st_ack),
	.c2_ssm_chip  (st_mem_chip),
	.c2_ssm_sel   (st_mem_sel),
	.c2_ssm_addr  (st_mem_addr),
	.c2_ssm_we    (st_mem_we),
	.c2_ssm_wdata (st_mem_wdata),
	.bk_req       (bk_req),
	.bk_we        (bk_we),
	.bk_addr      (bk_addr),
	.bk_d         (bk_d),
	.bk_be        (bk_be),
	.bk_ack       (bk_ack),
	.ss_mem_chip  (ss_mem_chip),
	.ss_mem_sel   (ss_mem_sel),
	.ss_mem_addr  (ss_mem_addr),
	.ss_mem_we    (ss_mem_we),
	.ss_mem_wdata (ss_mem_wdata),
	.pause_req    (pause_req)
);

///////////////////////   BOARD   ////////////////////////////////

wire        ce_sys, ce_master, ce_sck, phi1, ce_timer, ce_kport, ce_dot;
wire        mr_ras_n, mr_we_n;
wire  [3:0] mr_cas_n;
wire  [9:0] mr_ma;
wire [31:0] mr_d, mr_q;
wire        rom_ce_n, rom_oe_n;
wire [19:1] rom_a;
wire [15:0] rom_q;
wire        fx_rd_n;
wire [16:0] fx_a;
wire  [7:0] fx_d, fx_q;
wire  [7:0] y, u, v;
wire        tv_hs, tv_vs, tv_hblank, tv_vblank, tv_ce_pix, tv_field, tv_interlace;
wire        ka_req, ka_we, kb_req, kb_we;
wire  [8:0] ka_row, ka_col, kb_row, kb_col;
wire  [1:0] ka_be, kb_be;
wire [15:0] ka_d, ka_q, kb_d, kb_q;
wire [19:0] cd_blk_lba;
wire [15:0] cd_blk_base, cd_buf_addr;
wire  [2:0] cd_blk_cnt;
wire        cd_blk_rd, cd_blk_done, cd_blk_err, cd_blk_busy, cd_blk_fault;
wire        cd_disc, cd_toc_busy, cd_toc_new;
wire  [7:0] cd_buf_dout;
wire  [6:0] cd_toc_first, cd_toc_last;
wire [15:0] audio_l, audio_r;
wire        late;

// Debug: memory deadline miss, held until power-off.
reg late_s1 = 1'b0, late_sticky = 1'b0;
always @(posedge clk_sys) begin
	late_s1 <= late;
	if (late_s1 && !board_reset) late_sticky <= 1'b1;
end
wire        ss_shift, ss_out, clk_ss_so, kport_ss_so, board_ss_so;
wire        ss_window, ss_busy, cd_ss_busy;
wire [10:0] pg_q, pg_d;
wire        pg_we;
wire        cpu_ss_pause_req, cpu_ss_pause_ready, cpu_ss_restore, cpu_ss_state_wren;
wire  [3:0] cpu_ss_state_addr;
wire [63:0] cpu_ss_state_wdata, cpu_ss_state_rdata;
wire        cpu_ss_mem_active, cpu_ss_mem_rden, cpu_ss_mem_wren;
wire [10:0] cpu_ss_mem_addr;
wire  [7:0] cpu_ss_mem_wdata, cpu_ss_mem_rdata;
wire [31:0] toc_hash;

pcfx_clocks pcfx_clocks
(
	.clk       (clk_sys),
	.reset     (board_reset),
	.run       (run),
	.ce_sys    (ce_sys),
	.ce_master (ce_master),
	.ce_sck    (ce_sck),
	.phi1      (phi1),
	.ce_timer  (ce_timer),
	.ce_kport  (ce_kport),
	.ss_shift  (ss_shift),
	.ss_si     (ss_out),
	.ss_so     (clk_ss_so)
);

pcfx_memory pcfx_memory
(
	.clk_sys    (clk_sys),
	.clk_sdram  (clk_sdram),
	.clk_cap    (clk_cap),
	.reset      (~pll_locked),
	.ce_sck     (ce_sck),
	.ce_dot     (ce_dot),
	.mr_ras_n   (mr_ras_n),
	.mr_cas_n   (mr_cas_n),
	.mr_ma      (mr_ma),
	.mr_we_n    (mr_we_n),
	.mr_d       (mr_d),
	.mr_q       (mr_q),
	.rom_ce_n   (rom_ce_n),
	.rom_oe_n   (rom_oe_n),
	.rom_a      (rom_a),
	.rom_q      (rom_q),
	.fx_cs_n    (fx_cs_n),
	.fx_rd_n    (fx_rd_n),
	.fx_wr_n    (fx_wr_n),
	.fx_a       (fx_a),
	.fx_d       (fx_d),
	.fx_q       (fx_q),
	.ka_req     (ka_req),
	.ka_we      (ka_we),
	.ka_row     (ka_row),
	.ka_col     (ka_col),
	.ka_be      (ka_be),
	.ka_d       (ka_d),
	.ka_q       (ka_q),
	.kb_req     (kb_req),
	.kb_we      (kb_we),
	.kb_row     (kb_row),
	.kb_col     (kb_col),
	.kb_be      (kb_be),
	.kb_d       (kb_d),
	.kb_q       (kb_q),
	.freeze     (freeze),
	.frozen     (frozen),
	.bk_req     (bk_req),
	.bk_we      (bk_we),
	.bk_addr    (bk_addr),
	.bk_d       (bk_d),
	.bk_be      (bk_be),
	.bk_ack     (bk_ack),
	.bk_q       (bk_q),
	.bg_req     (bg_req),
	.bg_we      (bg_we),
	.bg_addr    (bg_addr),
	.bg_d       (bg_d),
	.bg_ack     (bg_ack),
	.bg_q       (bg_q),
	.pg_q       (pg_q),
	.pg_we      (pg_we),
	.pg_d       (pg_d),
	.late       (late),
	.dps_phase_en   (dps_phase_en),
	.dps_updn       (dps_updn),
	.dps_phase_done (dps_phase_done),
	.cal_width  (),
	.cal_phase  (),
	.cal_rise   (),
	.cal_ok     (),
	.cal_done   (),
	.SDRAM_CLK  (SDRAM_CLK),
	.SDRAM_CKE  (SDRAM_CKE),
	.SDRAM_A    (SDRAM_A),
	.SDRAM_BA   (SDRAM_BA),
	.SDRAM_DQ   (SDRAM_DQ),
	.SDRAM_DQML (SDRAM_DQML),
	.SDRAM_DQMH (SDRAM_DQMH),
	.SDRAM_nCS  (SDRAM_nCS),
	.SDRAM_nCAS (SDRAM_nCAS),
	.SDRAM_nRAS (SDRAM_nRAS),
	.SDRAM_nWE  (SDRAM_nWE)
`ifdef PCFX_KRAM_PSRAM
	,
	// v64 DIAG: KRAM A in cellular RAM 1, KRAM B in cellular RAM 0 (swapped)
	.cram0_a     (cram1_a),
	.cram0_dq    (cram1_dq),
	.cram0_adv_n (cram1_adv_n),
	.cram0_ce_n  (cram1_ce_n),
	.cram0_oe_n  (cram1_oe_n),
	.cram0_we_n  (cram1_we_n),
	.cram0_ub_n  (cram1_ub_n),
	.cram0_lb_n  (cram1_lb_n),
	.cram1_a     (cram0_a),
	.cram1_dq    (cram0_dq),
	.cram1_adv_n (cram0_adv_n),
	.cram1_ce_n  (cram0_ce_n),
	.cram1_oe_n  (cram0_oe_n),
	.cram1_we_n  (cram0_we_n),
	.cram1_ub_n  (cram0_ub_n),
	.cram1_lb_n  (cram0_lb_n)
`endif
);

`ifndef PCFX_KRAM_PSRAM
// v69 diag: KRAM back in SDRAM as in the MiSTer core; cellular RAMs idle.
assign cram0_a = 6'd0;  assign cram0_dq = 16'hZZZZ; assign cram0_adv_n = 1'b1;
assign cram0_ce_n = 1'b1; assign cram0_oe_n = 1'b1; assign cram0_we_n = 1'b1;
assign cram0_ub_n = 1'b1; assign cram0_lb_n = 1'b1;
assign cram1_a = 6'd0;  assign cram1_dq = 16'hZZZZ; assign cram1_adv_n = 1'b1;
assign cram1_ce_n = 1'b1; assign cram1_oe_n = 1'b1; assign cram1_we_n = 1'b1;
assign cram1_ub_n = 1'b1; assign cram1_lb_n = 1'b1;
`endif

// Pads, mouse and multitap on the two K-ports.
wire k0_latch_n, k0_clk, k0_rw, k0_data_o, k0_data_oe, k0_data_i;
wire k1_latch_n, k1_clk, k1_rw, k1_data_o, k1_data_oe, k1_data_i;

// Each player's MODE 1 / MODE 2 pad switches, flipped by the mapped buttons
// and announced on screen (info 18 is "P1 MODE 1: A", then four per player).
// Like the real switches they keep their place through resets and savestates.
reg  [4:0] pad_mode1  = 5'd0;
reg  [4:0] pad_mode2  = 5'd0;
reg  [9:0] mode_btn_q = 10'd0;
wire [9:0] mode_btn   = {joy4[14:13], joy3[14:13], joy2[14:13], joy1[14:13], joy0[14:13]};

always @(posedge clk_sys) begin
	mode_btn_q    <= mode_btn;
	mode_info_req <= 1'b0;
	for (int p = 0; p < 5; p = p + 1) begin
		if (mode_btn[2*p] && !mode_btn_q[2*p]) begin
			pad_mode1[p]  <= !pad_mode1[p];
			mode_info     <= 8'(18 + 4*p + !pad_mode1[p]);
			mode_info_req <= 1'b1;
		end
		if (mode_btn[2*p+1] && !mode_btn_q[2*p+1]) begin
			pad_mode2[p]  <= !pad_mode2[p];
			mode_info     <= 8'(20 + 4*p + !pad_mode2[p]);
			mode_info_req <= 1'b1;
		end
	end
end

kport_devices #(.SAVESTATE(1'b0)) kport_devices
(
	.clk        (clk_sys),
	.reset      (~pll_locked),
	.port0_dev  (2'd0),
	.port1_dev  (2'd0),
	.mode1      (pad_mode1),
	.mode2      (pad_mode2),
	.joy0       (joy0[11:0]),
	.joy1       (joy1[11:0]),
	.joy2       (joy2[11:0]),
	.joy3       (joy3[11:0]),
	.joy4       (joy4[11:0]),
	.ps2_mouse  (ps2_mouse),
	.k0_latch_n (k0_latch_n),
	.k0_clk     (k0_clk),
	.k0_rw      (k0_rw),
	.k0_data_o  (k0_data_o),
	.k0_data_oe (k0_data_oe),
	.k0_data_i  (k0_data_i),
	.k1_latch_n (k1_latch_n),
	.k1_clk     (k1_clk),
	.k1_rw      (k1_rw),
	.k1_data_o  (k1_data_o),
	.k1_data_oe (k1_data_oe),
	.k1_data_i  (k1_data_i),
	.ss_shift   (ss_shift),
	.ss_si      (clk_ss_so),
	.ss_so      (kport_ss_so)
);

// v79 diag: VDC B per-line state, drawn as bars at the right edge
wire [5:0] vdcb_dbg;
wire [159:0] regs_dbg;
pcfx_mainboard #(
	.SAVESTATE (1'b0),
	.DEBUG     (1'b0)
) pcfx_mainboard (
	.clk                (clk_sys),
	.reset              (board_reset),
	.ce_sys             (ce_sys),
	.ce_sck             (ce_sck),
	.phi1               (phi1),
	.ce_timer           (ce_timer),
	.ce_kport           (ce_kport),
	.mr_ras_n           (mr_ras_n),
	.mr_cas_n           (mr_cas_n),
	.mr_ma              (mr_ma),
	.mr_we_n            (mr_we_n),
	.mr_d               (mr_d),
	.mr_q               (mr_q),
	.rom_ce_n           (rom_ce_n),
	.rom_oe_n           (rom_oe_n),
	.rom_a              (rom_a),
	.rom_q              (rom_q),
	.fx_cs_n            (fx_cs_n),
	.fx_rd_n            (fx_rd_n),
	.fx_wr_n            (fx_wr_n),
	.fx_a               (fx_a),
	.fx_d               (fx_d),
	.fx_q               (fx_q),
	.fx_inserted        (card_in),
	.ka_req             (ka_req),
	.ka_we              (ka_we),
	.ka_row             (ka_row),
	.ka_col             (ka_col),
	.ka_be              (ka_be),
	.ka_d               (ka_d),
	.ka_q               (ka_q),
	.kb_req             (kb_req),
	.kb_we              (kb_we),
	.kb_row             (kb_row),
	.kb_col             (kb_col),
	.kb_be              (kb_be),
	.kb_d               (kb_d),
	.kb_q               (kb_q),
	.fx_battery_ok      (1'b1),
	.ce_dot             (ce_dot),
	.y                  (y),
	.u                  (u),
	.v                  (v),
	.tv_hs              (tv_hs),
	.tv_vs              (tv_vs),
	.tv_hblank          (tv_hblank),
	.tv_vblank          (tv_vblank),
	.tv_ce_pix          (tv_ce_pix),
	.tv_field           (tv_field),
	.tv_interlace       (tv_interlace),
	.audio_l            (audio_l),
	.audio_r            (audio_r),
	.adpcm_enc_compat   (1'b1),
	.adpcm_no_click     (1'b0),
	.cd_speed           (2'd0),
	.k0_latch_n         (k0_latch_n),
	.k0_clk             (k0_clk),
	.k0_rw              (k0_rw),
	.k0_data_i          (k0_data_i),
	.k0_data_o          (k0_data_o),
	.k0_data_oe         (k0_data_oe),
	.k1_latch_n         (k1_latch_n),
	.k1_clk             (k1_clk),
	.k1_rw              (k1_rw),
	.k1_data_i          (k1_data_i),
	.k1_data_o          (k1_data_o),
	.k1_data_oe         (k1_data_oe),
	.cd_blk_lba         (cd_blk_lba),
	.cd_blk_base        (cd_blk_base),
	.cd_blk_cnt         (cd_blk_cnt),
	.cd_blk_rd          (cd_blk_rd),
	.cd_blk_done        (cd_blk_done),
	.cd_blk_err         (cd_blk_err),
	.cd_blk_busy        (cd_blk_busy),
	.cd_blk_fault       (cd_blk_fault),
	.cd_buf_addr        (cd_buf_addr),
	.cd_buf_dout        (cd_buf_dout),
	.cd_disc            (cd_disc),
	.cd_toc_busy        (cd_toc_busy),
	.cd_toc_new         (cd_toc_new),
	.cd_toc_first       (cd_toc_first),
	.cd_toc_last        (cd_toc_last),
	.cd_ss_busy         (cd_ss_busy),
	.bram_we            (bram_we),
	.ss_window          (ss_window),
	.ss_busy            (ss_busy),
	.ss_shift           (ss_shift),
	.ss_si              (kport_ss_so),
	.ss_so              (board_ss_so),
	.ss_mem_chip        (ss_mem_chip),
	.ss_mem_sel         (ss_mem_sel),
	.ss_mem_addr        (ss_mem_addr),
	.ss_mem_we          (ss_mem_we),
	.ss_mem_wdata       (ss_mem_wdata),
	.ss_mem_rdata       (ss_mem_rdata),
	.cpu_ss_pause_req   (cpu_ss_pause_req),
	.cpu_ss_pause_ready (cpu_ss_pause_ready),
	.cpu_ss_restore     (cpu_ss_restore),
	.cpu_ss_state_addr  (cpu_ss_state_addr),
	.cpu_ss_state_wdata (cpu_ss_state_wdata),
	.cpu_ss_state_wren  (cpu_ss_state_wren),
	.cpu_ss_state_rdata (cpu_ss_state_rdata),
	.cpu_ss_mem_active  (cpu_ss_mem_active),
	.cpu_ss_mem_addr    (cpu_ss_mem_addr),
	.cpu_ss_mem_rden    (cpu_ss_mem_rden),
	.cpu_ss_mem_wren    (cpu_ss_mem_wren),
	.cpu_ss_mem_wdata   (cpu_ss_mem_wdata),
	.cpu_ss_mem_rdata   (cpu_ss_mem_rdata),
	.dbg_retire         (),
	.dbg_retire_pc      (),
	.dbg_a              (),
	.dbg_d              (),
	.dbg_be_n           (),
	.dbg_mrq_n          (),
	.dbg_rw             (),
	.dbg_bcyst_n        (),
	.dbg_ready_n        (),
	.vram0_a            (vram0_a),
	.vram0_rd_n         (vram0_rd_n),
	.vram0_wr_n         (vram0_wr_n),
	.vram0_d            (vram0_d),
	.vram0_q            (vram0_q),
	.vram1_a            (vram1_a),
	.vram1_rd_n         (vram1_rd_n),
	.vram1_wr_n         (vram1_wr_n),
	.vram1_d            (vram1_d),
	.vram1_q            (vram1_q),
	.vram_ce            (vram_ce),
	.bk_clk             (clk_74a),
	.bk_addr            (bridge_wr ? bridge_addr[14:2] : rd_addr_l[14:2]),
	.bk_we              (bridge_wr && bridge_addr[31:24] == 8'h40),
	.bk_d               (bridge_wr_data),
	.bk_q               (bkr_q),
	.dbg_layer_hide     (layer_hide_s),
	.dbg_vdcb           (),
	.dbg_regs           ()
);

// CD sectors and TOC from the HPS, slot 0 and ioctl index 250.
pcfx_cd_host pcfx_cd_host
(
	.clk            (clk_sys),
	.reset          (~pll_locked),
	.sd_lba         (sd_lba[0]),
	.sd_blk_cnt     (cd_sd_blk_cnt),
	.sd_rd          (sd_rd[0]),
	.sd_wr          (sd_wr[0]),
	.sd_ack         (sd_ack[0]),
	.sd_buff_addr   (sd_buff_addr),
	.sd_buff_dout   (sd_buff_dout),
	.sd_buff_din    (sd_buff_din[0]),
	.sd_buff_wr     (sd_buff_wr),
	.img_mounted    (img_mounted[0]),
	.img_readonly   (img_readonly),
	.img_size       (img_size),
	.ioctl_download (ioctl_download),
	.ioctl_index    (ioctl_index),
	.ioctl_wr       (ioctl_wr),
	.ioctl_addr     (ioctl_addr),
	.ioctl_dout     (ioctl_dout),
	.blk_lba        (cd_blk_lba),
	.blk_base       (cd_blk_base),
	.blk_cnt        (cd_blk_cnt),
	.blk_rd         (cd_blk_rd),
	.blk_done       (cd_blk_done),
	.blk_err        (cd_blk_err),
	.blk_busy       (cd_blk_busy),
	.blk_fault      (cd_blk_fault),
	.buf_addr       (cd_buf_addr),
	.buf_dout       (cd_buf_dout),
	.toc_busy       (cd_toc_busy),
	.toc_new        (cd_toc_new),
	.disc           (cd_disc),
	.toc_first      (cd_toc_first),
	.toc_last       (cd_toc_last),
	.toc_hash       (toc_hash)
);


// Savestate side of the board, idle (SAVESTATE = 0, no pcfx_savestates).
assign st_own        = 1'b0;
assign st_req        = 1'b0;
assign st_we         = 1'b0;
assign st_addr       = 24'd0;
assign st_d          = 16'd0;
assign st_be         = 2'd0;
assign st_mem_chip   = 3'd0;
assign st_mem_sel    = 1'b0;
assign st_mem_addr   = 17'd0;
assign st_mem_we     = 1'b0;
assign st_mem_wdata  = 16'd0;
assign pg_we         = 1'b0;
assign pg_d          = 11'd0;
assign ss_shift      = 1'b0;
assign ss_out        = 1'b0;
assign cpu_ss_pause_req   = 1'b0;
assign cpu_ss_restore     = 1'b0;
assign cpu_ss_state_addr  = 4'd0;
assign cpu_ss_state_wdata = 64'd0;
assign cpu_ss_state_wren  = 1'b0;
assign cpu_ss_mem_active  = 1'b0;
assign cpu_ss_mem_addr    = 11'd0;
assign cpu_ss_mem_rden    = 1'b0;
assign cpu_ss_mem_wren    = 1'b0;
assign cpu_ss_mem_wdata   = 8'd0;

///////////////////////   VRAM   /////////////////////////////////

// v74: as v65..v69: VDC A in block RAM (original sprite cache), VDC B in
// the Pocket SRAM (asynchronous sprite cache).
cache_ram #(.ADDR_WIDTH(16), .DATA_WIDTH(16)) vram_a_bram
(
	.clk_i   (clk_sys),
	.addr_i  (vram0_a),
	.wren_i  (!vram0_wr_n),
	.wdata_i (vram0_d),
	.q_o     (vram0_q)
);

// VDC B: the Pocket's 55 ns async SRAM, one access per 6270 dot.
wire vram_ovf, vram_late, vram_vfy_err, vram_vfy_ran;
pcfx_vram_sram vram_b
(
	.clk_sys   (clk_sys),
	.ce_dck    (vram_ce),
	.v_a       (vram1_a),
	.v_rd_n    (vram1_rd_n),
	.v_wr_n    (vram1_wr_n),
	.v_d       (vram1_d),
	.v_q       (vram1_q),
	.sram_a    (sram_a),
	.sram_dq   (sram_dq),
	.sram_oe_n (sram_oe_n),
	.sram_we_n (sram_we_n),
	.sram_ub_n (sram_ub_n),
	.sram_lb_n (sram_lb_n),
	.ovf       (vram_ovf),
	.vfy_err   (vram_vfy_err),
	.vfy_ran   (vram_vfy_ran),
	.late_rd   (vram_late),
	.clr       (board_reset)
);

///////////////////////   AUDIO   ////////////////////////////////

pocket_i2s i2s
(
	.clk_74a    (clk_74a),
	.clk_sys    (clk_sys),
	.audio_l    (audio_l),
	.audio_r    (audio_r),
	.audio_mclk (audio_mclk),
	.audio_lrck (audio_lrck),
	.audio_dac  (audio_dac)
);

///////////////////////   VIDEO   ////////////////////////////////

// While the board is held (BIOS load, reset) the 6261 gets no clock
// enables and sends no frames, so the Pocket would keep showing the last
// frame it has (the previous game's). Send black 256x240 frames instead.
reg  [2:0] fb_div = 3'd0;
reg  [8:0] fb_x   = 9'd0;
reg  [8:0] fb_y   = 9'd0;
wire       fb_ce  = fb_div == 3'd0;
always @(posedge clk_sys) begin
	fb_div <= fb_div + 3'd1;
	if (fb_ce) begin
		if (fb_x == 9'd340) begin
			fb_x <= 9'd0;
			fb_y <= (fb_y == 9'd262) ? 9'd0 : fb_y + 9'd1;
		end else begin
			fb_x <= fb_x + 9'd1;
		end
	end
end
wire held = !run;
wire       v_hs  = held ? (fb_x >= 9'd290 && fb_x < 9'd315) : tv_hs;
wire       v_vs  = held ? (fb_y >= 9'd250 && fb_y < 9'd253) : tv_vs;
wire       v_hb  = held ? (fb_x >= 9'd256) : tv_hblank;
wire       v_vb  = held ? (fb_y >= 9'd240) : tv_vblank;
wire       v_ce  = held ? fb_ce : tv_ce_pix;

// Black for the first 60 frames after every board reset: the VDC VRAM in
// the Pocket SRAM and KRAM in PSRAM keep the last game's picture through a
// core reload, and the BIOS shows a frame or two of it before it clears them.
reg [6:0] mute_cnt = 7'd60;
reg       mute_vs  = 1'b0;
always @(posedge clk_sys) begin
	mute_vs <= v_vs;
	if (board_reset)
		mute_cnt <= 7'd60;
	else if (v_vs && !mute_vs && mute_cnt != 7'd0)
		mute_cnt <= mute_cnt - 7'd1;
end

pocket_video #(.SHOW_DBG(1'b0)) video
(
	.clk_sys    (clk_sys),
	.clk_pix    (clk_pix),
	.clk_pix90  (clk_pix90),
	.y          (y),
	.u          (u),
	.v          (v),
	.hs         (v_hs),
	.vs         (v_vs),
	.hblank     (v_hb),
	.vblank     (v_vb),
	.ce_pix     (v_ce),
	.dbg        ({2'b00, vram_late, late_sticky}),
	.mute       (held || mute_cnt != 7'd0),
	.crop       (crop_74),
	.vflags     (6'd0),
	.vregs      (160'd0),
	.video_rgb          (video_rgb),
	.video_rgb_clock    (video_rgb_clock),
	.video_rgb_clock_90 (video_rgb_clock_90),
	.video_de   (video_de),
	.video_skip (video_skip),
	.video_vs   (video_vs),
	.video_hs   (video_hs)
);

endmodule


// v66 diag: CD sector EDC / header check (see pcfx_pocket).
module pocket_cd_check (
	input  wire        clk,
	input  wire        reset,
	input  wire        ack,
	input  wire        wr,
	input  wire  [7:0] d,
	input  wire [19:0] lba,
	output reg         edc_err = 1'b0,
	output reg         hdr_err = 1'b0
);

function automatic [31:0] edc_byte(input [31:0] c, input [7:0] b);
	integer i;
	reg [31:0] x;
	begin
		x = c ^ {24'd0, b};
		for (i = 0; i < 8; i = i + 1)
			x = x[0] ? ((x >> 1) ^ 32'hD801_8001) : (x >> 1);
		edc_byte = x;
	end
endfunction

function automatic [6:0] bcd(input [7:0] v);
	bcd = {3'd0, v[7:4]} * 7'd10 + {3'd0, v[3:0]};
endfunction

reg        ack_d = 1'b0;
reg [11:0] pos;
reg  [2:0] blkn;
reg [31:0] crc, edc_rd;
reg        sync_ok, chk;
reg  [7:0] hm, hs, hf, mode;

wire [19:0] hdr_fr = {13'd0, bcd(hm)} * 20'd4500 + {13'd0, bcd(hs)} * 20'd75 + {13'd0, bcd(hf)};
wire [19:0] want   = lba + {17'd0, blkn};

always @(posedge clk) begin
	ack_d <= ack;
	chk   <= 1'b0;

	if (ack && !ack_d) begin
		pos  <= 12'd0;
		blkn <= 3'd0;
	end else if (ack && wr) begin
		if (pos == 12'd0) begin
			crc     <= edc_byte(32'd0, d);
			sync_ok <= d == 8'h00;
		end else begin
			if (pos < 12'd2064) crc <= edc_byte(crc, d);
			if (pos <= 12'd11) sync_ok <= sync_ok && d == ((pos == 12'd11) ? 8'h00 : 8'hFF);
		end
		case (pos)
		12'd12: hm   <= d;
		12'd13: hs   <= d;
		12'd14: hf   <= d;
		12'd15: mode <= d;
		12'd2064: edc_rd[7:0]   <= d;
		12'd2065: edc_rd[15:8]  <= d;
		12'd2066: edc_rd[23:16] <= d;
		12'd2067: edc_rd[31:24] <= d;
		default: ;
		endcase
		chk <= pos == 12'd2067;
		if (pos == 12'd2447) begin
			pos  <= 12'd0;
			blkn <= blkn + 3'd1;
		end else begin
			pos <= pos + 12'd1;
		end
	end

	if (chk && sync_ok && mode == 8'd1) begin
		if (edc_rd != crc)  edc_err <= 1'b1;
		if (hdr_fr != want) hdr_err <= 1'b1;
	end

	if (reset) begin
		edc_err <= 1'b0;
		hdr_err <= 1'b0;
	end
end

endmodule

`default_nettype wire
