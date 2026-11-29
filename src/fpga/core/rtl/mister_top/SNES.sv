module MAIN_SNES (
    input wire clk_mem_85_9,
    input wire clk_sys_21_48,

    input wire core_reset,

    input [64:0] rtc,

    // Settings
    input wire [1:0] cpu_turbo_enabled,
    input wire gsu_turbo_enabled,

    input wire multitap_enabled,
    input wire lightgun_enabled,
    input wire lightgun_type,
    input wire [7:0] dpad_aim_speed,
    input wire mouse_enabled,

    input wire blend_enabled,

    // Inputs
    input wire p1_button_a,
    input wire p1_button_b,
    input wire p1_button_x,
    input wire p1_button_y,
    input wire p1_button_trig_l,
    input wire p1_button_trig_r,
    input wire p1_button_start,
    input wire p1_button_select,
    input wire p1_dpad_up,
    input wire p1_dpad_down,
    input wire p1_dpad_left,
    input wire p1_dpad_right,

    input wire [7:0] p1_lstick_x,
    input wire [7:0] p1_lstick_y,

    input wire p2_button_a,
    input wire p2_button_b,
    input wire p2_button_x,
    input wire p2_button_y,
    input wire p2_button_trig_l,
    input wire p2_button_trig_r,
    input wire p2_button_start,
    input wire p2_button_select,
    input wire p2_dpad_up,
    input wire p2_dpad_down,
    input wire p2_dpad_left,
    input wire p2_dpad_right,

    input wire p3_button_a,
    input wire p3_button_b,
    input wire p3_button_x,
    input wire p3_button_y,
    input wire p3_button_trig_l,
    input wire p3_button_trig_r,
    input wire p3_button_start,
    input wire p3_button_select,
    input wire p3_dpad_up,
    input wire p3_dpad_down,
    input wire p3_dpad_left,
    input wire p3_dpad_right,

    input wire p4_button_a,
    input wire p4_button_b,
    input wire p4_button_x,
    input wire p4_button_y,
    input wire p4_button_trig_l,
    input wire p4_button_trig_r,
    input wire p4_button_start,
    input wire p4_button_select,
    input wire p4_dpad_up,
    input wire p4_dpad_down,
    input wire p4_dpad_left,
    input wire p4_dpad_right,

    // ROM loading
    input wire ioctl_download,
    input wire ioctl_wr,
    input wire [24:0] ioctl_addr,
    input wire [15:0] ioctl_dout,

    input wire [7:0] rom_type,
    input wire [3:0] rom_size,
    input wire [3:0] ram_size,
    input wire PAL,

    // Saves
    input wire save_download,
    input wire sd_rd,
    input wire sd_wr,
    input wire [16:0] sd_buff_addr,
    output wire [15:0] sd_buff_din,
    input wire [15:0] sd_buff_dout,

    output reg [3:0] sram_size,

    // Savestates (USE_SS)
    input wire ss_save,
    input wire ss_hold_msu,   // clk_74a: save state staging / walk running (MSU-1 PSRAM caches stand still)
    input wire ss_load,
    input wire ss_ctrl_idle,
    output wire ss_busy,
    output wire ss_load_reject,
    output wire ss_avail,
    output wire ss_stage_lost,

    input wire ss_stage_wr,
    input wire [19:0] ss_stage_addr,
    input wire [15:0] ss_stage_data,

    input wire ss_blob_rd,
    input wire [19:0] ss_blob_addr,
    output wire [15:0] ss_blob_q,

    // SDRAM
    output wire [12:0] dram_a,
    output wire [ 1:0] dram_ba,
    inout  wire [15:0] dram_dq,
    output wire [ 1:0] dram_dqm,
    output wire        dram_clk,
    output wire        dram_cke,
    output wire        dram_ras_n,
    output wire        dram_cas_n,
    output wire        dram_we_n,

    // PSRAM
    output wire [21:16] cram0_a,
    inout wire [15:0] cram0_dq,
    input wire cram0_wait,
    output wire cram0_clk,
    output wire cram0_adv_n,
    output wire cram0_cre,
    output wire cram0_ce0_n,
    output wire cram0_ce1_n,
    output wire cram0_oe_n,
    output wire cram0_we_n,
    output wire cram0_ub_n,
    output wire cram0_lb_n,

    output wire [21:16] cram1_a,
    inout wire [15:0] cram1_dq,
    input wire cram1_wait,
    output wire cram1_clk,
    output wire cram1_adv_n,
    output wire cram1_cre,
    output wire cram1_ce0_n,
    output wire cram1_ce1_n,
    output wire cram1_oe_n,
    output wire cram1_we_n,
    output wire cram1_ub_n,
    output wire cram1_lb_n,

    // Video
    output wire vblank,
    output wire hblank,
    output wire vsync,
    output wire hsync,

    output wire [7:0] video_r,
    output wire [7:0] video_g,
    output wire [7:0] video_b,

    // MSU-1 (clk_sys domain, bridge side is in msu_bridge)
    input  wire        msu_enable,
    input  wire  [3:0] msu_diag,
    input  wire        msu_track_mounting,
    input  wire        msu_track_missing,
    input  wire        msu_idx_hit,          // selected music track is in the pack index: busy may end at once
    input  wire        msu_idx_miss,         // selected music track is not in the pack index: missing at once
    input  wire [31:0] msu_audio_size,
    input  wire [31:0] msu_data_size,
    output wire [15:0] msu_track_num,
    output wire        msu_track_request,

    // MSU-1 boot preload (from core_top)
    input  wire        msu_pre_req,
    input  wire [15:0] msu_pre_num,
    input  wire        msu_pre_flush,
    input  wire        msu_pre_active,
    output wire        msu_pre_done,

    // external async SRAM: ARAM in the builds without save states (0.8.5), idle otherwise
    output wire [16:0] sram_a,
    output wire [15:0] sram_do,
    output wire        sram_oe,
    input  wire [15:0] sram_di,
    output wire        sram_we_n,
    output wire        sram_oe_n,
    output wire        sram_ub_n,
    output wire        sram_lb_n,

    input  wire        pcm_wr,          // PCM words (data_loader, 0x3xxxxxxx)
    input  wire [15:0] pcm_data,
    output wire        a_fetch_tgl,
    output wire [31:0] a_fetch_off,
    output wire [31:0] a_fetch_len,
    input  wire        a_done_tgl,
    input  wire        a_err,

    // MSU-1 voice stream (tracks >= 1000), second player fed from the pack file
    input  wire        v_en,
    input  wire        v_mounting,
    input  wire        v_missing,
    input  wire [31:0] v_size,
    input  wire        v_pcm_wr,
    input  wire [15:0] v_pcm_data,
    output wire        v_fetch_tgl,
    output wire [31:0] v_fetch_off,
    output wire [31:0] v_fetch_len,
    input  wire        v_done_tgl,
    input  wire        v_err,
    output wire        v_track_request,
    output wire [15:0] v_track_num,

    input  wire        dw_wr,           // data cache words (data_loader, 0x4xxxxxxx)
    input  wire [13:0] dw_addr,
    input  wire [15:0] dw_data,
    output wire        d_fill_tgl,
    output wire [31:0] d_fill_off,
    output wire [15:0] d_fill_len,
    output wire  [1:0] d_fill_slot,
    input  wire        d_done_tgl,
    input  wire        d_err,

    // Audio
    output wire [15:0] audio_l,
    output wire [15:0] audio_r
);
  parameter USE_CX4 = 1'b0;
  parameter USE_SDD1 = 1'b0;
  parameter USE_GSU = 1'b0;
  parameter USE_SA1 = 1'b0;
  parameter USE_DSPn = 1'b0;
  parameter USE_SPC7110 = 1'b0;
  parameter USE_BSX = 1'b0;
  parameter USE_MSU = 1'b0;
  parameter USE_SS = 1'b0;
  // Save state build for coprocessor carts (0.8.5): ARAM on the async SRAM (BRAM goes to the 128 KB cart RAM and
  // the chip), 4096-frame MSU-1 FIFO, no voice stream (voice packs are FF6 only) and no light gun
  parameter SS_CHIP = 1'b0;
  // Builds without the light gun and the voice stream (also the SPC7110 / BS-X build, which is short of ALMs)
  parameter NO_EXTRAS = 1'b0;
  // (set_parameter passes '1 as an integer, so compare instead of inverting)
  localparam USE_LIGHTGUN = (SS_CHIP == 1'b1 || NO_EXTRAS == 1'b1) ? 1'b0 : 1'b1;
  localparam USE_VOICE = (SS_CHIP == 1'b1 || NO_EXTRAS == 1'b1) ? 1'b0 : 1'b1;
  // Coprocessor save state builds: the music stream is fetched straight from the bridge (as in R1, no PSRAM stream
  // cache: without the voice stream there is nothing to share the SD channel with), no MSU-1 data track, no S-RTC
  localparam USE_MCACHE = (SS_CHIP == 1'b1) ? 1'b0 : 1'b1;
  localparam USE_MSU_DATA = (SS_CHIP == 1'b1) ? 1'b0 : 1'b1;
  localparam USE_SRTC = (SS_CHIP == 1'b1) ? 1'b0 : 1'b1;

  initial begin
    $info("Selected chips");
    $info("CX4 %d", USE_CX4);
    $info("SDD1 %d", USE_SDD1);
    $info("GSU %d", USE_GSU);
    $info("SA1 %d", USE_SA1);
    $info("DSPn %d", USE_DSPn);
    $info("SPC7110 %d", USE_SPC7110);
    $info("BSX %d", USE_BSX);
    $info("MSU %d", USE_MSU);
  end

  // Hardcoded wires
  wire [63:0] status = 0;
  wire [5:0] ioctl_index = 0;  // TODO
  wire GUN_BTN = status[27];
  wire [1:0] GUN_MODE = (USE_LIGHTGUN && lightgun_enabled) ? 2'd1 : 0;
  wire [1:0] mouse_mode = status[6:5];
  wire joy_swap = status[7] | piano;

  wire [6:0] USER_IN = 0;
  wire [6:0] USER_OUT;

  reg [128:0] gg_code = 0;
  wire gg_available;

  wire OSD_STATUS = 0;

  wire piano = 0;
  wire piano_joypad_do = 0;

  // Renamed wires
  wire clk_sys = clk_sys_21_48;
  wire clk_mem = clk_mem_85_9;

  wire code_index = &ioctl_index;
  wire code_download = ioctl_download & code_index;
  wire cart_download = ioctl_download & ioctl_index[5:0] == 0;
  // wire spc_download = ioctl_download & ioctl_index[5:0] == 6'h01;
  wire spc_download = 0;

  reg new_vmode;
  always @(posedge clk_sys) begin
    reg old_pal;
    int to;

    if (~reset) begin
      old_pal <= PAL;
      if (old_pal != PAL) to <= 2000000;
    end

    if (to) begin
      to <= to - 1;
      if (to == 1) new_vmode <= ~new_vmode;
    end
  end

  //////////////////////////  ROM DETECT  /////////////////////////////////

  reg [23:0] rom_mask, ram_mask;
  // Replaced by rom_parser
  // always @(posedge clk_sys) begin
  // 	reg [3:0] rom_size;
  // 	reg [3:0] ram_size;
  // 	reg       rom_region = 0;

  // 	if (cart_download) begin
  // 		if(ioctl_wr) begin
  // 			if (ioctl_addr == 0) begin
  // 				rom_size <= 4'hC;
  // 				ram_size <= 4'h0;
  // 				if(!LHRom_type && ioctl_dout[7:0]) {ram_size,rom_size} <= ioctl_dout[7:0];

  // 				case(LHRom_type)
  // 					1: rom_type <= 0;
  // 					2: rom_type <= 0;
  // 					3: rom_type <= 1;
  // 					4: rom_type <= 2;
  // 					default: rom_type <= ioctl_dout[15:8];
  // 				endcase
  // 			end

  // 			if (ioctl_addr == 2) begin
  // 				rom_region <= ioctl_dout[8];
  // 			end

  // 			if(LHRom_type == 2) begin
  // 				if(ioctl_addr == ('h7FD6+'h200)) rom_size <= ioctl_dout[11:8];
  // 				if(ioctl_addr == ('h7FD8+'h200)) ram_size <= ioctl_dout[3:0];
  // 			end
  // 			else if(LHRom_type == 3) begin
  // 				if(ioctl_addr == ('hFFD6+'h200)) rom_size <= ioctl_dout[11:8];
  // 				if(ioctl_addr == ('hFFD8+'h200)) ram_size <= ioctl_dout[3:0];
  // 			end
  // 			else if(LHRom_type == 4) begin
  // 				if(ioctl_addr == ('h40FFD6+'h200)) rom_size <= ioctl_dout[11:8];
  // 				if(ioctl_addr == ('h40FFD8+'h200)) ram_size <= ioctl_dout[3:0];
  // 			end

  // 			rom_mask <= (24'd1024 << rom_size) - 1'd1;
  // 			ram_mask <= ram_size ? (24'd1024 << ram_size) - 1'd1 : 24'd0;

  // 			sram_size <= ram_size;
  // 		end
  // 	end
  // 	else begin
  // 		PAL <= (!status[15:14]) ? rom_region : status[15];
  // 	end
  // end

  reg prev_cart_download;
  reg [2:0] parser_delay = 7;

  always @(posedge clk_sys) begin
    prev_cart_download <= cart_download;
    if (prev_cart_download && ~cart_download) begin
      parser_delay <= 6;
    end

    if (parser_delay != 7 && parser_delay != 0) begin
      parser_delay <= parser_delay - 1;
    end

    if (parser_delay == 1) begin
      // Set up masks before core starts
      rom_mask  <= (24'd1024 << rom_size) - 1'd1;
      ram_mask  <= ram_size > 0 ? (24'd1024 << ram_size) - 1'd1 : 24'd0;

      sram_size <= ram_size;
    end
  end

  reg spc_mode = 0;
  always @(posedge clk_sys) begin
    if (ioctl_wr) begin
      spc_mode <= spc_download;
    end
  end

  // Per-ROM signature for savestate cross-load rejection (same hash as the savestate core)
  reg [31:0] ss_game_id = 0;
  always @(posedge clk_sys) begin
    if (cart_download & ioctl_wr) begin
      if (ioctl_addr == 0)
        ss_game_id <= 32'h811C9DC5 ^ {16'd0, ioctl_dout};
      else
        ss_game_id <= {ss_game_id[30:0], ss_game_id[31]}
                      ^ {16'd0, ioctl_dout}
                      ^ {7'd0, ioctl_addr[1], ioctl_addr[8], ioctl_addr[16], 22'd0};
    end
  end
  wire [31:0] ss_game_id_out = (ss_game_id == 0) ? 32'hFFFFFFFF : ss_game_id;

  ////////////////////////////  SYSTEM  ///////////////////////////////////

  wire turbo_allow;

  wire [15:0] main_audio_l;
  wire [15:0] main_audio_r;

  // MSU-1 wires (declared before use by main)
  wire  [7:0] msu_volume;
  wire  [7:0] msu_v_volume;
  wire        msu_audio_repeat;
  wire        msu_audio_playing;
  wire        msu_audio_stop;
  wire        msu_audio_ready;
  wire        msu_head_hit;
  wire        msu_audio_resume;
  wire [21:0] msu_audio_sector;
  wire [21:0] msu_resume_sector;
  wire [31:0] msu_data_addr;
  wire  [7:0] msu_data;
  wire        msu_data_ack;
  wire        msu_data_seek;
  wire        msu_data_req;
  wire [15:0] msu_l;
  wire [15:0] msu_r;
  wire [15:0] msu_vl;
  wire [15:0] msu_vr;
  wire        msu_v_play;
  wire        msu_v_stop;
  wire        msu_v_ready;
  wire  [4:0] msu_dbg_code;
  wire  [2:0] msu_dbg_lat;
  wire  [3:0] msu_dbg_reqs;

  wire vblank_n;
  wire hblank_n;
  wire dotclk;

  assign vblank = ~vblank_n;
  assign hblank = ~hblank_n;

  wire [7:0] R;
  wire [7:0] G;
  wire [7:0] B;

  main #(
      .USE_CX4(USE_CX4),
      .USE_SDD1(USE_SDD1),
      .USE_GSU(USE_GSU),
      .USE_SA1(USE_SA1),
      .USE_DSPn(USE_DSPn),
      .USE_SPC7110(USE_SPC7110),
      .USE_BSX(USE_BSX),
      .USE_MSU(USE_MSU),
      .USE_SS(USE_SS),
      .USE_SRTC(USE_SRTC)
  ) main (
      .RESET_N(RESET_N),

      .MCLK(clk_sys),  // 21.47727 / 21.28137
      .ACLK(clk_sys),

      // .GSU_ACTIVE(GSU_ACTIVE),
      .GSU_TURBO(gsu_turbo_enabled),

      .ROM_TYPE(rom_type),
      .ROM_MASK(rom_mask),
      .RAM_MASK(ram_mask),
      .RAM_SIZE(ram_size),
      .PAL(PAL),
      .BLEND(blend_enabled),

      .ROM_ADDR(ROM_ADDR),
      .ROM_D(ROM_D),
      .ROM_Q(ROM_Q),
      .ROM_OE_N(ROM_OE_N),
      .ROM_WE_N(ROM_WE_N),
      .ROM_WORD(ROM_WORD),

      .BSRAM_ADDR(BSRAM_ADDR),
      .BSRAM_D(BSRAM_D),
      .BSRAM_Q(BSRAM_Q),
      .BSRAM_CE_N(BSRAM_CE_N),
      .BSRAM_OE_N(BSRAM_OE_N),
      .BSRAM_WE_N(BSRAM_WE_N),

      .WRAM_ADDR(WRAM_ADDR),
      .WRAM_D(WRAM_D),
      .WRAM_Q(WRAM_Q),
      .WRAM_CE_N(WRAM_CE_N),
      .WRAM_OE_N(WRAM_OE_N),
      .WRAM_WE_N(WRAM_WE_N),

      .VRAM1_ADDR(VRAM1_ADDR),
      .VRAM1_DI  (VRAM1_Q),
      .VRAM1_DO  (VRAM1_D),
      .VRAM1_WE_N(VRAM1_WE_N),

      .VRAM2_ADDR(VRAM2_ADDR),
      .VRAM2_DI  (VRAM2_Q),
      .VRAM2_DO  (VRAM2_D),
      .VRAM2_WE_N(VRAM2_WE_N),

      .ARAM_ADDR(ARAM_ADDR),
      .ARAM_D(ARAM_D),
      .ARAM_Q(ARAM_Q),
      .ARAM_CE_N(ARAM_CE_N),
      .ARAM_OE_N(ARAM_OE_N),
      .ARAM_WE_N(ARAM_WE_N),

      .R(R),
      .G(G),
      .B(B),

      // .FIELD(FIELD), // TODO
      // .INTERLACE(INTERLACE),
      // .HIGH_RES(HIGH_RES),
      .DOTCLK(dotclk),

      .HBLANKn(hblank_n),
      .VBLANKn(vblank_n),
      .HSYNC  (hsync),
      .VSYNC  (vsync),

      .JOY1_DI(JOY1_DI),
      .JOY2_DI(GUN_MODE ? LG_DO : JOY2_DI),
      .JOY_STRB(JOY_STRB),
      .JOY1_CLK(JOY1_CLK),
      .JOY2_CLK(JOY2_CLK),
      .JOY1_P6(JOY1_P6),
      .JOY2_P6(JOY2_P6),
      .JOY2_P6_in(JOY2_P6_DI),

      .EXT_RTC(rtc),

      .GG_EN(status[24]),
      .GG_CODE(gg_code),
      .GG_RESET((code_download && ioctl_wr && !ioctl_addr) || cart_download),
      .GG_AVAILABLE(gg_available),

      .SPC_MODE(spc_mode),

      .IO_ADDR(ioctl_addr[16:0]),
      .IO_DAT (ioctl_dout),
      .IO_WR  (spc_download & ioctl_wr),

      .TURBO(cpu_turbo_enabled & {2{turbo_allow}}),
      .TURBO_ALLOW(turbo_allow),

`ifdef DEBUG_BUILD
      .DBG_BG_EN (DBG_BG_EN),
      .DBG_CPU_EN(DBG_CPU_EN),
`else
      .DBG_BG_EN (5'b11111),
      .DBG_CPU_EN(1'b1),
`endif

      // MSU register handling
      .MSU_TRACK_NUM(msu_track_num),
      .MSU_TRACK_REQUEST(msu_track_request),
      .MSU_TRACK_MOUNTING(msu_track_mounting),
      .MSU_TRACK_MISSING(msu_track_missing),
      .MSU_VOLUME(msu_volume),
      .MSU_AUDIO_REPEAT(msu_audio_repeat),
      .MSU_AUDIO_RESUME(msu_audio_resume),
      .MSU_V_EN(v_en & USE_VOICE),
      .MSU_V_NUM(v_track_num),
      .MSU_V_REQUEST(v_track_request),
      .MSU_V_MOUNTING(v_mounting),
      .MSU_V_NOT_READY(~msu_v_ready),
      .MSU_V_MISSING(v_missing),
      .MSU_V_PLAY(msu_v_play),
      .MSU_V_STOP(msu_v_stop),
      .MSU_V_VOLUME(msu_v_volume),
      .MSU_AUDIO_STOP(msu_audio_stop),
      .MSU_AUDIO_READY(msu_audio_ready),
      .MSU_HEAD_HIT(msu_head_hit | msu_idx_hit),
      .MSU_IDX_MISS(msu_idx_miss),
      .MSU_AUDIO_PLAYING(msu_audio_playing),
      .MSU_AUDIO_SECTOR(msu_audio_sector),
      .MSU_RESUME_SECTOR(msu_resume_sector),
      .MSU_DATA_ADDR(msu_data_addr),
      .MSU_DATA(msu_data),
      .MSU_DATA_ACK(msu_data_ack),
      .MSU_DATA_SEEK(msu_data_seek),
      .MSU_DATA_REQ(msu_data_req),
      .MSU_ENABLE(msu_enable),

      .SS_SAVE(ss_save),
      .SS_TOSD(1'b1),
      .SS_LOAD(ss_load),
      .SS_SLOT(2'b0),
      .SS_GAME_ID(ss_game_id_out),
      .SS_AVAIL(ss_avail),
      .SS_DDR_DI(ss_ddr_di),
      .SS_DDR_ACK(ss_ddr_ack),
      .SS_DDR_DO(ss_ddr_do),
      .SS_DDR_ADDR(ss_ddr_addr),
      .SS_DDR_WE(ss_ddr_we),
      .SS_DDR_BE(ss_ddr_be),
      .SS_DDR_REQ(ss_ddr_req),
      .SS_BUSY(ss_busy),
      .SS_LOAD_REJECT(ss_load_reject),

      .AUDIO_L(main_audio_l),
      .AUDIO_R(main_audio_r)
  );

  wire reset = core_reset | cart_download | spc_download | bk_loading | clearing_ram | msu_data_download | parser_delay != 0;

  reg RESET_N = 0;
  reg RFSH = 0;
  always @(posedge clk_sys) begin
    reg [1:0] div;

    div  <= div + 1'd1;
    RFSH <= !div;

    if (div == 2) RESET_N <= ~reset;
  end

  always @(posedge clk_sys) begin
    video_r <= (LG_TARGET && lightgun_enabled && USE_LIGHTGUN) ? {8{LG_TARGET[0]}} : R;
    video_g <= (LG_TARGET && lightgun_enabled && USE_LIGHTGUN) ? {8{LG_TARGET[1]}} : G;
    video_b <= (LG_TARGET && lightgun_enabled && USE_LIGHTGUN) ? {8{LG_TARGET[2]}} : B;
  end

  ////////////////////////////  MEMORY  ///////////////////////////////////

  reg [16:0] mem_fill_addr;
  // Slowed down for PSRAM
  reg [1:0] clear_div = 0;
  reg clearing_ram = 0;
  always @(posedge clk_sys) begin
    if (~old_downloading & cart_download) clearing_ram <= 1'b1;

    if (&mem_fill_addr) clearing_ram <= 0;

    clear_div <= clear_div + 1;

    if (clearing_ram) begin
      if (clear_div == 0) begin
        mem_fill_addr <= mem_fill_addr + 1'b1;
      end
    end else mem_fill_addr <= 0;
  end

  reg [7:0] wram_fill_data;
  always @* begin
    case (status[22:21])
      0: wram_fill_data = (mem_fill_addr[8] ^ mem_fill_addr[2]) ? 8'h66 : 8'h99;
      1: wram_fill_data = (mem_fill_addr[9] ^ mem_fill_addr[0]) ? 8'hFF : 8'h00;
      2: wram_fill_data = 8'h55;
      3: wram_fill_data = 8'hFF;
    endcase
  end

  reg [7:0] aram_fill_data;
  always @* begin
    case (status[45:44])
      0: aram_fill_data = (mem_fill_addr[8] ^ mem_fill_addr[2]) ? 8'h66 : 8'h99;
      1: aram_fill_data = (mem_fill_addr[9] ^ mem_fill_addr[0]) ? 8'hFF : 8'h00;
      2: aram_fill_data = 8'h55;
      3: aram_fill_data = 8'hFF;
    endcase
  end

  wire [23:0] ROM_ADDR;
  wire ROM_OE_N;
  wire ROM_WE_N;
  wire ROM_WORD;
  wire [15:0] ROM_D;
  wire [15:0] ROM_Q;
  wire [15:0] rom_sdram_q;

  // savestate engine <-> blob store
  wire [63:0] ss_ddr_di;
  wire        ss_ddr_ack;
  wire [63:0] ss_ddr_do;
  wire [21:3] ss_ddr_addr;
  wire [ 7:0] ss_ddr_be;
  wire        ss_ddr_we;
  wire        ss_ddr_req;

  sdram sdram (
      .init(0),  //~clock_locked),
      .clk(clk_mem),

      .addr(cart_download ? ioctl_addr : ROM_ADDR),
      .din (cart_download ? ioctl_dout : ROM_D),
      .dout(rom_sdram_q),
      .rd  (~cart_download & (RESET_N ? ~ROM_OE_N : RFSH)),
      .wr  (cart_download ? ioctl_wr : ~ROM_WE_N),
      .word(cart_download | ROM_WORD),
      .busy(),

      // Actual SDRAM interface
      .SDRAM_DQ(dram_dq),
      .SDRAM_A(dram_a),
      .SDRAM_DQML(dram_dqm[0]),
      .SDRAM_DQMH(dram_dqm[1]),
      .SDRAM_BA(dram_ba),
      .SDRAM_nWE(dram_we_n),
      .SDRAM_nRAS(dram_ras_n),
      .SDRAM_nCAS(dram_cas_n),
      .SDRAM_CLK(dram_clk),
      .SDRAM_CKE(dram_cke)
  );

  wire [16:0] WRAM_ADDR;
  wire        WRAM_CE_N;
  wire        WRAM_OE_N;
  wire        WRAM_WE_N;
  wire [7:0] WRAM_Q, WRAM_D;

  wire [16:0] psram_wram_addr = clearing_ram ? mem_fill_addr[16:0] : WRAM_ADDR;
  wire [15:0] wram_data_in = clearing_ram ? {wram_fill_data, wram_fill_data} : // TODO: This isn't correct
  // Data either goes in high or low byte
  psram_wram_addr[0] ? {WRAM_D, 8'h0} : {8'h0, WRAM_D};
  wire [15:0] wram_data_out;

  assign WRAM_Q = psram_wram_addr[0] ? wram_data_out[15:8] : wram_data_out[7:0];

  psram #(
      .CLOCK_SPEED(85.9),
      .MSU_FORCE_EN(0)
  ) wram (
      .clk(clk_mem_85_9),

      .bank_sel(0),
      // Remove bottom most bit, since this is a 8bit address and the RAM wants a 16bit address
      .addr(psram_wram_addr[16:1]),

      .write_en(clearing_ram ? 1'b1 : ~WRAM_CE_N & ~WRAM_WE_N),
      .data_in(wram_data_in),
      .write_high_byte(psram_wram_addr[0]),
      .write_low_byte(~psram_wram_addr[0]),

      .read_en (clearing_ram ? 1'b0 : ~WRAM_CE_N & ~WRAM_OE_N),
      .data_out(wram_data_out),

      .m_req_tgl(1'b0),
      .m_we(1'b0),
      .m_bank(1'b0),
      .m_addr(22'd0),
      .m_wdata(16'd0),
      .m_ack_tgl(),
      .m_rdata(),

      // Actual PSRAM interface
      .cram_a(cram0_a),
      .cram_dq(cram0_dq),
      .cram_wait(cram0_wait),
      .cram_clk(cram0_clk),
      .cram_adv_n(cram0_adv_n),
      .cram_cre(cram0_cre),
      .cram_ce0_n(cram0_ce0_n),
      .cram_ce1_n(cram0_ce1_n),
      .cram_oe_n(cram0_oe_n),
      .cram_we_n(cram0_we_n),
      .cram_ub_n(cram0_ub_n),
      .cram_lb_n(cram0_lb_n)
  );

  wire [15:0] VRAM1_ADDR;
  wire        VRAM1_WE_N;
  wire [7:0] VRAM1_D, VRAM1_Q;
  dpram #(15) vram1 (
      .clock(clk_sys),
      .address_a(VRAM1_ADDR[14:0]),
      .data_a(VRAM1_D),
      .wren_a(~VRAM1_WE_N),
      .q_a(VRAM1_Q),

      // clear the RAM on loading
      .address_b(mem_fill_addr[14:0]),
      .wren_b(clearing_ram)
  );

  wire [15:0] VRAM2_ADDR;
  wire        VRAM2_WE_N;
  wire [7:0] VRAM2_D, VRAM2_Q;
  dpram #(15) vram2 (
      .clock(clk_sys),
      .address_a(VRAM2_ADDR[14:0]),
      .data_a(VRAM2_D),
      .wren_a(~VRAM2_WE_N),
      .q_a(VRAM2_Q),

      // clear the RAM on loading
      .address_b(mem_fill_addr[14:0]),
      .wren_b(clearing_ram)
  );

  wire [15:0] ARAM_ADDR;
  wire        ARAM_CE_N;
  wire        ARAM_OE_N;
  wire        ARAM_WE_N;
  wire [7:0] ARAM_Q, ARAM_D;

  // MSU-1 track-head cache port (clk_sys -> clk_mem toggle handshake) into a PSRAM die
  wire        msu_pr_req, msu_pr_we, msu_pr_bank, msu_pr_ack;
  wire [21:0] msu_pr_addr;
  wire [15:0] msu_pr_wd, msu_pr_rd;

  wire inject_savestate_rom;

  // async SRAM pins (driven by the ARAM controller in the builds without save states)
  wire [16:0] aram_sram_a;
  wire [15:0] aram_sram_do;
  wire        aram_sram_doe, aram_sram_oe_n, aram_sram_we_n, aram_sram_ub_n, aram_sram_lb_n;
  assign sram_a    = aram_sram_a;
  assign sram_do   = aram_sram_do;
  assign sram_oe   = aram_sram_doe;
  assign sram_oe_n = aram_sram_oe_n;
  assign sram_we_n = aram_sram_we_n;
  assign sram_ub_n = aram_sram_ub_n;
  assign sram_lb_n = aram_sram_lb_n;

  generate
    if (USE_SS == 1'b1) begin : g_ss_mem
      if (SS_CHIP == 1'b1) begin : g_ss_aram_sram
        // Coprocessor save state build: ARAM on the async SRAM (as in the 0.8 SS core and the 0.8.5 chip builds),
        // so the BRAM holds the 128 KB cart RAM (SA-1 BW-RAM, Super FX RAM) and the coprocessor
        wire [15:0] aram_16_out;
        wire [15:0] ss_aram_addr = clearing_ram ? mem_fill_addr[15:0] : ARAM_ADDR;

        assign ARAM_Q = ss_aram_addr[0] ? aram_16_out[15:8] : aram_16_out[7:0];

        wire [ 7:0] ss_aram_data = clearing_ram ? aram_fill_data : ARAM_D;
        wire [15:0] ss_aram_16_data = ss_aram_addr[0] ? {ss_aram_data, 8'h0} : {8'h0, ss_aram_data};

        sram_ctrl_split aram (
            .clk(clk_mem_85_9),
            .addr(ss_aram_addr[15:1]),

            .write_en(clearing_ram ? 1'b1 : ~ARAM_CE_N & ~ARAM_WE_N),
            .data_in(ss_aram_16_data),
            .write_high_byte(ss_aram_addr[0]),
            .write_low_byte(~ss_aram_addr[0]),

            .read_en (~ARAM_CE_N & ~ARAM_OE_N),
            .data_out(aram_16_out),

            .sram_a(aram_sram_a),
            .sram_do(aram_sram_do),
            .sram_doe(aram_sram_doe),
            .sram_di(sram_di),
            .sram_oe_n(aram_sram_oe_n),
            .sram_we_n(aram_sram_we_n),
            .sram_ub_n(aram_sram_ub_n),
            .sram_lb_n(aram_sram_lb_n)
        );
      end else begin : g_ss_aram_bram
        assign aram_sram_a    = 17'd0;
        assign aram_sram_do   = 16'd0;
        assign aram_sram_doe  = 1'b0;
        assign aram_sram_oe_n = 1'b1;
        assign aram_sram_we_n = 1'b1;
        assign aram_sram_ub_n = 1'b1;
        assign aram_sram_lb_n = 1'b1;

        // Savestate build: ARAM lives in BRAM (as on MiSTer); the cram1 die holds the savestate blob
        // and, through its second port, the MSU-1 stream caches
        dpram #(16) aram (
            .clock(clk_sys),
            .address_a(ARAM_ADDR),
            .data_a(ARAM_D),
            .wren_a(~ARAM_CE_N & ~ARAM_WE_N),
            .q_a(ARAM_Q),

            // fill on ROM load
            .address_b(mem_fill_addr[15:0]),
            .data_b(aram_fill_data),
            .wren_b(clearing_ram)
        );
      end

      savestate ss_mem (
          .clk_sys(clk_sys_21_48),
          .clk_mem(clk_mem_85_9),

          .ss_ddr_do(ss_ddr_do),
          .ss_ddr_addr(ss_ddr_addr),
          .ss_ddr_be(ss_ddr_be),
          .ss_ddr_we(ss_ddr_we),
          .ss_ddr_req(ss_ddr_req),
          .ss_ddr_di(ss_ddr_di),
          .ss_ddr_ack(ss_ddr_ack),

          .ss_busy(ss_busy),

          .blocked(cart_download),
          .ctrl_idle(ss_ctrl_idle),
          .stage_lost(ss_stage_lost),

          .stage_wr(ss_stage_wr),
          .stage_addr(ss_stage_addr),
          .stage_data(ss_stage_data),

          .blob_rd(ss_blob_rd),
          .blob_addr(ss_blob_addr),
          .blob_q(ss_blob_q),

          .m_req_tgl(msu_pr_req),
          .m_we(msu_pr_we),
          .m_bank(msu_pr_bank),
          .m_addr(msu_pr_addr),
          .m_wdata(msu_pr_wd),
          .m_ack_tgl(msu_pr_ack),
          .m_rdata(msu_pr_rd),

          .cram_a(cram1_a),
          .cram_dq(cram1_dq),
          .cram_wait(cram1_wait),
          .cram_clk(cram1_clk),
          .cram_adv_n(cram1_adv_n),
          .cram_cre(cram1_cre),
          .cram_ce0_n(cram1_ce0_n),
          .cram_ce1_n(cram1_ce1_n),
          .cram_oe_n(cram1_oe_n),
          .cram_we_n(cram1_we_n),
          .cram_ub_n(cram1_ub_n),
          .cram_lb_n(cram1_lb_n)
      );

      wire [15:0] savestate_rom_q;

      boot1_rom savestate_rom (
          .clk (clk_mem_85_9),
          .addr(ROM_ADDR[11:0]),
          .word(ROM_WORD),
          .q(savestate_rom_q)
      );

      assign inject_savestate_rom = ss_busy & (ROM_ADDR[23:16] == 8'hFF) & ~cart_download;
      assign ROM_Q = inject_savestate_rom ? savestate_rom_q : rom_sdram_q;
    end else begin : g_r1_mem
      // 0.8.5 builds without save states (coprocessor carts): ARAM on the async SRAM (as in the save state core),
      // so the cram1 PSRAM belongs to the MSU-1 stream caches alone (ARAM traffic on the same die would starve them)
      wire [15:0] aram_16_out;

      wire [15:0] psram_aram_addr = clearing_ram ? mem_fill_addr[15:0] : ARAM_ADDR;

      assign ARAM_Q = psram_aram_addr[0] ? aram_16_out[15:8] : aram_16_out[7:0];

      wire [ 7:0] aram_data = clearing_ram ? aram_fill_data : ARAM_D;
      wire [15:0] aram_16_data = psram_aram_addr[0] ? {aram_data, 8'h0} : {8'h0, aram_data};

      sram_ctrl_split aram (
          .clk(clk_mem_85_9),
          // byte address to word address; the low bit picks the byte lane
          .addr(psram_aram_addr[15:1]),

          .write_en(clearing_ram ? 1'b1 : ~ARAM_CE_N & ~ARAM_WE_N),
          .data_in(aram_16_data),
          .write_high_byte(psram_aram_addr[0]),
          .write_low_byte(~psram_aram_addr[0]),

          .read_en (~ARAM_CE_N & ~ARAM_OE_N),
          .data_out(aram_16_out),

          .sram_a(aram_sram_a),
          .sram_do(aram_sram_do),
          .sram_doe(aram_sram_doe),
          .sram_di(sram_di),
          .sram_oe_n(aram_sram_oe_n),
          .sram_we_n(aram_sram_we_n),
          .sram_ub_n(aram_sram_ub_n),
          .sram_lb_n(aram_sram_lb_n)
      );

      // cram1: MSU-1 stream caches only (second port; the first port stays idle)
      psram #(
          .CLOCK_SPEED(85.9),
          .MSU_FORCE_EN(0)
      ) msu_ring (
          .clk(clk_mem_85_9),

          .bank_sel(0),
          .addr(22'd0),

          .write_en(1'b0),
          .data_in(16'd0),
          .write_high_byte(1'b0),
          .write_low_byte(1'b0),

          .read_en (1'b0),
          .data_out(),

          .m_req_tgl(msu_pr_req),
          .m_we(msu_pr_we),
          .m_bank(msu_pr_bank),
          .m_addr(msu_pr_addr),
          .m_wdata(msu_pr_wd),
          .m_ack_tgl(msu_pr_ack),
          .m_rdata(msu_pr_rd),

          .cram_a(cram1_a),
          .cram_dq(cram1_dq),
          .cram_wait(cram1_wait),
          .cram_clk(cram1_clk),
          .cram_adv_n(cram1_adv_n),
          .cram_cre(cram1_cre),
          .cram_ce0_n(cram1_ce0_n),
          .cram_ce1_n(cram1_ce1_n),
          .cram_oe_n(cram1_oe_n),
          .cram_we_n(cram1_we_n),
          .cram_ub_n(cram1_ub_n),
          .cram_lb_n(cram1_lb_n)
      );

      assign ss_ddr_di = 64'd0;
      assign ss_ddr_ack = 1'b0;
      assign ss_blob_q = 16'd0;
      assign ss_stage_lost = 1'b0;
      assign inject_savestate_rom = 1'b0;
      assign ROM_Q = rom_sdram_q;
    end
  endgenerate

  // 1Mbit cart RAM in R1 and in the coprocessor save state builds; the no-chip savestate build keeps 32KB so ARAM fits in BRAM
  localparam BSRAM_BITS = (USE_SS == 1'b1 && SS_CHIP == 1'b0) ? 15 : 17;
  wire [19:0] BSRAM_ADDR;
  wire        BSRAM_CE_N;
  wire        BSRAM_OE_N;
  wire        BSRAM_WE_N;
  wire [7:0] BSRAM_Q, BSRAM_D;

  // The loader raises ioctl_download a second time for the .sav file (ioctl_index is always 0), so the RAM clear
  // below also runs while the save is written into BSRAM through port b. The clear sweeps 2^17 addresses; with the
  // 32 KB BSRAM of the no-chip savestate build that wrapped the cart RAM four times (about 24 ms) and filled a save
  // that had already arrived with FF (0.8.5: in-game saves lost after quitting the core).
  // Fill the cart RAM only during the first pass over its own size, and stop as soon as save data arrives.
  reg bsram_save_seen = 0;
  always @(posedge clk_sys) begin
    if (~old_downloading & cart_download) bsram_save_seen <= 1'b0;
    else if (sd_wr) bsram_save_seen <= 1'b1;
  end
  wire bsram_clear = clearing_ram & ~bsram_save_seen & ~sd_wr & ((mem_fill_addr >> BSRAM_BITS) == 0);

  dpram_dif #(BSRAM_BITS, 8, BSRAM_BITS - 1, 16) bsram (
      .clock(clk_sys),

      //Thrash the BSRAM upon ROM loading
      .address_a(clearing_ram ? mem_fill_addr[BSRAM_BITS-1:0] : BSRAM_ADDR[BSRAM_BITS-1:0]),
      .data_a(clearing_ram ? 8'hFF : BSRAM_D),
      .wren_a(clearing_ram ? bsram_clear : ~BSRAM_CE_N & ~BSRAM_WE_N),
      .q_a(BSRAM_Q),

      // .address_b({sd_lba[BSRAM_BITS-10:0],sd_buff_addr}),
      .address_b(sd_buff_addr),
      .data_b(sd_buff_dout),
      .wren_b(sd_wr),
      // .wren_b(sd_buff_wr & sd_ack),
      .q_b(sd_buff_din)
  );

  ////////////////////////////  I/O PORTS  ////////////////////////////////

  // assign {UART_RTS, UART_DTR} = 1;
  // wire [15:0] uart_data;
  // wire piano_joypad_do;
  // wire piano = status[43];
  // miraclepiano miracle(
  // 	.clk(clk_sys),
  // 	.reset(reset || !piano),
  // 	.strobe(JOY_STRB),
  // 	.joypad_o(piano_joypad_do),
  // 	.joypad_clock(JOY1_CLK),
  // 	.data_o(uart_data),
  // 	.txd(UART_TXD),
  // 	.rxd(UART_RXD)
  // );
  // Trigger r = 9,
  // Trigger l = 8
  // x = 6
  // a = 4
  // right = 0
  // left = 1
  // down = 2
  // up = 3
  // start = 11
  // select = 10
  // y = 7
  // b = 5
  wire [11:0] joy0 = {
    p1_button_start,
    p1_button_select,
    p1_button_trig_r,
    p1_button_trig_l,
    p1_button_y,
    p1_button_x,
    p1_button_b,
    p1_button_a,
    p1_dpad_up,
    p1_dpad_down,
    p1_dpad_left,
    p1_dpad_right
  };

  wire [11:0] joy1 = {
    p2_button_start,
    p2_button_select,
    p2_button_trig_r,
    p2_button_trig_l,
    p2_button_y,
    p2_button_x,
    p2_button_b,
    p2_button_a,
    p2_dpad_up,
    p2_dpad_down,
    p2_dpad_left,
    p2_dpad_right
  };

  wire [11:0] joy2 = {
    p3_button_start,
    p3_button_select,
    p3_button_trig_r,
    p3_button_trig_l,
    p3_button_y,
    p3_button_x,
    p3_button_b,
    p3_button_a,
    p3_dpad_up,
    p3_dpad_down,
    p3_dpad_left,
    p3_dpad_right
  };

  wire [11:0] joy3 = {
    p4_button_start,
    p4_button_select,
    p4_button_trig_r,
    p4_button_trig_l,
    p4_button_y,
    p4_button_x,
    p4_button_b,
    p4_button_a,
    p4_dpad_up,
    p4_dpad_down,
    p4_dpad_left,
    p4_dpad_right
  };

  wire [1:0] JOY1_DO = piano ? {1'b1, piano_joypad_do} : JOY1_DO_t;

  wire JOY_STRB;

  wire [1:0] JOY1_DO_t;
  wire JOY1_CLK;
  wire JOY1_P6;
  ioport port1 (
      .CLK(clk_sys),

      .PORT_LATCH(JOY_STRB),
      .PORT_CLK(JOY1_CLK),
      .PORT_P6(JOY1_P6),
      .PORT_DO(JOY1_DO_t),

      .JOYSTICK1(joy_swap ? joy1 : joy0),
      .JOY_X(p1_lstick_x),
      .JOY_Y(p1_lstick_y),

      .DPAD_AIM_SPEED(dpad_aim_speed),
      .MOUSE_EN(mouse_enabled)
  );

  wire [1:0] JOY2_DO;
  wire       JOY2_CLK;
  wire       JOY2_P6;
  ioport port2 (
      .CLK(clk_sys),

      .MULTITAP(multitap_enabled),

      .PORT_LATCH(JOY_STRB),
      .PORT_CLK(JOY2_CLK),
      .PORT_P6(JOY2_P6),
      .PORT_DO(JOY2_DO),

      .JOYSTICK1((joy_swap ^ raw_serial) ? joy0 : joy1),
      .JOYSTICK2(joy2),
      .JOYSTICK3(joy3),
      // .JOYSTICK4(joy4),

      // .MOUSE(ps2_mouse),
      // .MOUSE_EN(mouse_mode[1])
  );

  wire LG_P6_out;
  wire [1:0] LG_DO;
  wire [2:0] LG_TARGET;

  generate
  if (USE_LIGHTGUN) begin : g_lightgun
  lightgun lightgun (
      .CLK  (clk_sys),
      .RESET(reset),

      .JOY_X(p1_lstick_x),
      .JOY_Y(p1_lstick_y),

      .F(p1_button_a),
      .C(p1_button_b),
      .T(p1_button_x),
      .P(p1_button_y),

      .UP(p1_dpad_up),
      .DOWN(p1_dpad_down),
      .LEFT(p1_dpad_left),
      .RIGHT(p1_dpad_right),
      .DPAD_AIM_SPEED(dpad_aim_speed),

      .HDE(hblank_n),
      .VDE(vblank_n),
      .CLKPIX(dotclk),

      .TARGET(LG_TARGET),
      .SIZE(0),
      .GUN_TYPE(lightgun_type),

      .PORT_LATCH(JOY_STRB),
      .PORT_CLK(JOY2_CLK),
      .PORT_P6(LG_P6_out),
      .PORT_DO(LG_DO)
  );
  end else begin : g_nolightgun
    assign LG_P6_out = 1'b1;
    assign LG_DO = 2'b00;
    assign LG_TARGET = 3'd0;
  end
  endgenerate

  // 1 [oooo|ooo) 7 - 1:+5V  2:Clk  3:Strobe   4:D0  5:D1  6: I/O  7:Gnd

  // Indexes:
  // IDXDIR   Function    USBPIN
  // 0  OUT   Strobe      D+
  // 1  OUT   Clk (P1)    D-
  // 2  IN    D1          TX-
  // 3  OUT   CLK (P2)    GND_d
  // 4  BI    I/O         RX+
  // 5  IN    P1D0        RX-
  // 6  IN    P2D0        TX+

  wire raw_serial = status[8];
  reg                          snac_p2 = 0;

  assign USER_OUT[2] = 1'b1;
  assign USER_OUT[5] = 1'b1;
  assign USER_OUT[6] = 1'b1;

  wire [1:0] datajoy0_DI = snac_p2 ? {1'b1, USER_IN[6]} : JOY1_DO;
  wire [1:0] datajoy1_DI = snac_p2 ? {USER_IN[2], USER_IN[6]} : JOY2_DO;

  // JOYX_DO[0] is P4, JOYX_DO[1] is P5
  wire [1:0] JOY1_DI;
  wire [1:0] JOY2_DI;
  wire JOY2_P6_DI;

  always @(posedge clk_sys) begin
    if (raw_serial) begin
      if (~USER_IN[6]) snac_p2 <= 1;
    end else begin
      snac_p2 <= 0;
    end
  end

  always_comb begin
    if (raw_serial) begin
      USER_OUT[0] = JOY_STRB;
      USER_OUT[1] = joy_swap ? ~JOY2_CLK : ~JOY1_CLK;
      USER_OUT[3] = joy_swap ? ~JOY1_CLK : ~JOY2_CLK;
      USER_OUT[4] = joy_swap ? JOY2_P6 : snac_p2 ? JOY2_P6 : JOY1_P6;
      JOY1_DI = joy_swap ? datajoy0_DI : snac_p2 ? {1'b1, USER_IN[5]} : {USER_IN[2], USER_IN[5]};
      JOY2_DI = joy_swap ? {USER_IN[2], USER_IN[5]} : datajoy1_DI;
      JOY2_P6_DI = joy_swap ? USER_IN[4] : snac_p2 ? USER_IN[4] : (LG_P6_out | !GUN_MODE);
    end else begin
      USER_OUT[0] = 1'b1;
      USER_OUT[1] = 1'b1;
      USER_OUT[3] = 1'b1;
      USER_OUT[4] = 1'b1;
      JOY1_DI = JOY1_DO;
      JOY2_DI = JOY2_DO;
      JOY2_P6_DI = (LG_P6_out | !GUN_MODE);
    end
  end

  /////////////////////////  STATE SAVE/LOAD  /////////////////////////////

  // wire bk_save_write = ~BSRAM_CE_N & ~BSRAM_WE_N;
  // reg bk_pending;

  // always @(posedge clk_sys) begin
  // 	if (bk_ena && ~OSD_STATUS && bk_save_write)
  // 		bk_pending <= 1'b1;
  // 	else if (bk_state | ~bk_ena)
  // 		bk_pending <= 1'b0;
  // end

  reg bk_ena = 0;
  reg old_downloading = 0;
  always @(posedge clk_sys) begin
    old_downloading <= cart_download;
    if (~old_downloading & cart_download) bk_ena <= 0;

    //Save file always mounted in the end of downloading state.
    // if(cart_download && img_mounted && !img_readonly) bk_ena <= |ram_mask; // TODO
  end

  // wire bk_load    = status[12];
  // wire bk_save    = status[13] | (bk_pending & OSD_STATUS && status[23]);
  reg bk_loading = 0;
  reg bk_state = 0;

  // always @(posedge clk_sys) begin
  // 	reg old_load = 0, old_save = 0, old_ack;

  // 	old_load <= bk_load & bk_ena;
  // 	old_save <= bk_save & bk_ena;
  // 	old_ack  <= sd_ack;

  // 	if(~old_ack & sd_ack) {sd_rd, sd_wr} <= 0;

  // 	if(!bk_state) begin
  // 		if((~old_load & bk_load) | (~old_save & bk_save)) begin
  // 			bk_state <= 1;
  // 			bk_loading <= bk_load;
  // 			sd_lba <= 0;
  // 			sd_rd <=  bk_load;
  // 			sd_wr <= ~bk_load;
  // 		end
  // 		if(old_downloading & ~cart_download & |img_size & bk_ena) begin
  // 			bk_state <= 1;
  // 			bk_loading <= 1;
  // 			sd_lba <= 0;
  // 			sd_rd <= 1;
  // 			sd_wr <= 0;
  // 		end
  // 	end else begin
  // 		if(old_ack & ~sd_ack) begin
  // 			if(sd_lba >= ram_mask[23:9]) begin
  // 				bk_loading <= 0;
  // 				bk_state <= 0;
  // 			end else begin
  // 				sd_lba <= sd_lba + 1'd1;
  // 				sd_rd  <=  bk_loading;
  // 				sd_wr  <= ~bk_loading;
  // 			end
  // 		end
  // 	end
  // end

  ///////////////////////////  MSU1  ///////////////////////////////////

  wire msu_data_download = 0;

  generate
    if (USE_MSU == 1'b1) begin : g_msu
      wire msu_fill_ok;
      assign msu_pre_done = msu_fill_ok | msu_head_hit;

      // Stream caches (same scheme as the save state core): the SD card is read through ONE command channel with a
      // large fixed latency per request, so music + voice refilling small FIFOs with small reads starve each other.
      // Each stream gets a PSRAM ring on cram1 that is read ahead in big pieces; msu_audio's small fetches are
      // answered from the ring in microseconds.
      wire        mc_fetch_tgl, mc_done_tgl, mc_err, mc_pcm_wr;
      wire [31:0] mc_fetch_off;
      wire [15:0] mc_fetch_len, mc_pcm_data;
      wire        vc_fetch_tgl, vc_done_tgl, vc_err, vc_pcm_wr;
      wire [31:0] vc_fetch_off;
      wire [15:0] vc_fetch_len, vc_pcm_data;

      // FIFO 16384 frames in the save state build (tested in R1SS test9); 4096 in the coprocessor builds, where the
      // M10K blocks are short and the stream cache answers each small read from PSRAM in microseconds
      msu_audio #(.FIFO_AW((USE_SS == 1'b1 && SS_CHIP == 1'b0) ? 14 : 12)) msu_audio (
          .reset(reset & ~msu_pre_active),

          .clk(clk_sys),
          .clk_rate(PAL ? 32'd21281370 : 32'd21477270),

          .ctl_volume(msu_volume),
          .ctl_stop(msu_audio_stop),
          .audio_ready(msu_audio_ready),
          .track_num(msu_pre_req ? msu_pre_num : msu_track_num),
          .track_req(msu_track_request | msu_pre_req),
          .cache_flush(1'b0),   // head cache / boot preload removed (the .msp pack file replaces it)
          .pre_mode(1'b0),
          .pr_req_tgl(), .pr_we(), .pr_bank(), .pr_addr(), .pr_wdata(),   // head cache unused (tn_ok = 0): the PSRAM port now serves the stream caches
          .pr_ack_tgl(1'b0), .pr_rdata(16'd0),
          .fill_ok(msu_fill_ok),
          .head_hit(msu_head_hit),
          .sram_a(),
          .sram_do(),
          .sram_oe(),
          .sram_di(16'd0),
          .sram_we_n(),
          .sram_oe_n(),
          .ctl_play(msu_audio_playing),
          .ctl_resume(msu_audio_resume),
          .ctl_repeat(msu_audio_repeat),

          .track_size(msu_audio_size),
          .track_processing(msu_track_missing | msu_track_mounting | msu_track_request),

          .pcm_wr(mc_pcm_wr),
          .pcm_data(mc_pcm_data),

          .fetch_tgl(mc_fetch_tgl),
          .fetch_off(mc_fetch_off),
          .fetch_len(mc_fetch_len),
          .fetch_done_tgl(mc_done_tgl),
          .fetch_err(mc_err),

          .audio_sector(msu_audio_sector),
          .resume_sector(msu_resume_sector),

          .audio_l(msu_l),
          .audio_r(msu_r),
          .dbg_code(msu_dbg_code),
          .dbg_lat(msu_dbg_lat),
          .dbg_reqs(msu_dbg_reqs)
      );

      wire        mp_req, mp_we, mp_done, vp_req, vp_we, vp_done;
      wire [21:0] mp_addr, vp_addr;
      wire [15:0] mp_wd, vp_wd, mp_rd, vp_rd;

      if (USE_VOICE) begin : g_voice
      // voice FIFO 8192 frames (~0.19 s) in the no-CX4 builds; volume from its own register ($2016)
      msu_audio #(.FIFO_AW((USE_SS == 1'b1) ? 13 : 12)) msu_voice (
          .reset(reset),
          .clk(clk_sys),
          .clk_rate(PAL ? 32'd21281370 : 32'd21477270),
          .ctl_volume(msu_v_volume),
          .ctl_stop(msu_v_stop),
          .audio_ready(msu_v_ready),
          .track_num(v_track_num),
          .track_req(v_track_request),
          .cache_flush(1'b0),
          .pre_mode(1'b0),
          .pr_req_tgl(), .pr_we(), .pr_bank(), .pr_addr(), .pr_wdata(),
          .pr_ack_tgl(1'b0), .pr_rdata(16'd0),
          .fill_ok(),
          .head_hit(),
          .sram_a(),
          .sram_do(),
          .sram_oe(),
          .sram_di(16'd0),
          .sram_we_n(),
          .sram_oe_n(),
          .ctl_play(msu_v_play),
          .ctl_resume(1'b0),
          .ctl_repeat(1'b0),
          .track_size(v_size),
          .track_processing(v_missing | v_mounting | v_track_request),
          .pcm_wr(vc_pcm_wr),
          .pcm_data(vc_pcm_data),
          .fetch_tgl(vc_fetch_tgl),
          .fetch_off(vc_fetch_off),
          .fetch_len(vc_fetch_len),
          .fetch_done_tgl(vc_done_tgl),
          .fetch_err(vc_err),
          .audio_sector(),
          .resume_sector(22'd0),
          .audio_l(msu_vl),
          .audio_r(msu_vr),
          .dbg_code(),
          .dbg_lat(),
          .dbg_reqs()
      );

      // cram1 layout (word addresses): save state blob / R1 ARAM below 0x100000, voice ring 2 MB at 0x100000,
      // music ring 4 MB at 0x200000. Reads of 64 KB first, then 128 KB for both streams: a 512 KB music read held the
      // single SD channel so long that the voice ring ran dry (test6: music and voice played together but kept cutting out).
      // Music reads ahead at most 1 MB (~6 s): after a song change it no longer keeps the SD channel busy for seconds.
      // voice: the first read is 256 KB (~1.5 s): a clip starts with a cushion big enough that the next read never arrives
      // late (test8: the first lines of the FF6 opening still hiccuped once after ~0.4 s)
      msu_scache #(.PS_BASE(22'h100000), .FIXED(1), .OW(22), .RING_LOG2(21), .FIRST_BYTES(32'd262144), .CHUNK_BYTES(32'd262144)) msu_vcache (
          .clk(clk_sys),
          .reset(reset),
          .mounting(v_mounting),
          .missing(v_missing),
          .size(v_size),
          .a_fetch_tgl(vc_fetch_tgl),
          .a_off(vc_fetch_off),
          .a_len(vc_fetch_len),
          .a_done_tgl(vc_done_tgl),
          .a_err(vc_err),
          .a_pcm_wr(vc_pcm_wr),
          .a_pcm_data(vc_pcm_data),
          .b_fetch_tgl(v_fetch_tgl),
          .b_off(v_fetch_off),
          .b_len(v_fetch_len),
          .b_done_tgl(v_done_tgl),
          .b_err(v_err),
          .b_pcm_wr(v_pcm_wr),
          .b_pcm_data(v_pcm_data),
          .pr_req(vp_req),
          .pr_we(vp_we),
          .pr_addr(vp_addr),
          .pr_wdata(vp_wd),
          .pr_done(vp_done),
          .pr_rdata(vp_rd)
      );
      end else begin : g_novoice
        // no voice stream: voice clips read as missing (MSU_V_EN is 0), the music stream has the PSRAM port alone
        assign msu_vl = 16'd0;
        assign msu_vr = 16'd0;
        assign msu_v_ready = 1'b1;
        assign msu_v_stop = 1'b0;
        assign v_fetch_tgl = 1'b0;
        assign v_fetch_off = 32'd0;
        assign v_fetch_len = 32'd0;
        assign vp_req = 1'b0;
        assign vp_we = 1'b0;
        assign vp_addr = 22'd0;
        assign vp_wd = 16'd0;
      end

      if (USE_MCACHE) begin : g_mcache
      msu_scache #(.PS_BASE(22'h200000), .RING_LOG2(22), .FIRST_BYTES(32'd65536), .CHUNK_BYTES(32'd131072), .LEAD_BYTES(32'd1048576)) msu_mcache (
          .clk(clk_sys),
          .reset(reset),
          .mounting(msu_track_mounting),
          .missing(msu_track_missing),
          .size(msu_audio_size),
          .a_fetch_tgl(mc_fetch_tgl),
          .a_off(mc_fetch_off),
          .a_len(mc_fetch_len),
          .a_done_tgl(mc_done_tgl),
          .a_err(mc_err),
          .a_pcm_wr(mc_pcm_wr),
          .a_pcm_data(mc_pcm_data),
          .b_fetch_tgl(a_fetch_tgl),
          .b_off(a_fetch_off),
          .b_len(a_fetch_len),
          .b_done_tgl(a_done_tgl),
          .b_err(a_err),
          .b_pcm_wr(pcm_wr),
          .b_pcm_data(pcm_data),
          .pr_req(mp_req),
          .pr_we(mp_we),
          .pr_addr(mp_addr),
          .pr_wdata(mp_wd),
          .pr_done(mp_done),
          .pr_rdata(mp_rd)
      );

      // A load stages the blob into cram1 through a 4-word FIFO: MSU-1 cache traffic on the same PSRAM made it drop a
      // word (stage_lost -> load refused) whenever music/voice were streaming. Hold the caches while a save state runs.
      reg [2:0] ss_hold_sr = 3'b000;
      always @(posedge clk_sys) ss_hold_sr <= {ss_hold_sr[1:0], ss_hold_msu};

      msu_pr_arb msu_pr_arb (
          .clk(clk_sys),
          .reset(reset),
          .hold(ss_hold_sr[2]),
          .c0_req(mp_req), .c0_we(mp_we), .c0_addr(mp_addr), .c0_wd(mp_wd), .c0_done(mp_done), .c0_rd(mp_rd),
          .c1_req(vp_req), .c1_we(vp_we), .c1_addr(vp_addr), .c1_wd(vp_wd), .c1_done(vp_done), .c1_rd(vp_rd),
          .pr_req_tgl(msu_pr_req),
          .pr_we(msu_pr_we),
          .pr_addr(msu_pr_addr),
          .pr_wdata(msu_pr_wd),
          .pr_ack_tgl(msu_pr_ack),
          .pr_rdata(msu_pr_rd)
      );
      assign msu_pr_bank = 1'b0;
      end else begin : g_nomcache
        // music fetched straight from the bridge (R1 scheme); cram1 holds only the save state blob
        assign a_fetch_tgl = mc_fetch_tgl;
        assign a_fetch_off = mc_fetch_off;
        assign a_fetch_len = {16'd0, mc_fetch_len};
        assign mc_done_tgl = a_done_tgl;
        assign mc_err = a_err;
        assign mc_pcm_wr = pcm_wr;
        assign mc_pcm_data = pcm_data;
        assign msu_pr_req = 1'b0;
        assign msu_pr_we = 1'b0;
        assign msu_pr_addr = 22'd0;
        assign msu_pr_wd = 16'd0;
        assign msu_pr_bank = 1'b0;
      end

      if (USE_MSU_DATA) begin : g_msu_data
      msu_data_store msu_data_store (
          .clk_sys(clk_sys),
          .reset(reset),

          .enable(msu_enable),
          .data_size(msu_data_size),

          .rd_next(msu_data_req),
          .rd_seek(msu_data_seek),
          .rd_seek_done(msu_data_ack),
          .rd_addr(msu_data_addr),
          .rd_dout(msu_data),

          .dw_wr(dw_wr),
          .dw_addr(dw_addr),
          .dw_data(dw_data),

          .fill_tgl(d_fill_tgl),
          .fill_off(d_fill_off),
          .fill_len(d_fill_len),
          .fill_slot(d_fill_slot),
          .fill_done_tgl(d_done_tgl),
          .fill_err(d_err)
      );
      end else begin : g_nomsu_data
        // no MSU-1 data track: reads return 0, a seek completes at once
        reg msu_seek_ack = 1'b0;
        always @(posedge clk_sys) msu_seek_ack <= msu_data_seek;
        assign msu_data_ack = msu_seek_ack;
        assign msu_data = 8'h00;
        assign d_fill_tgl = 1'b0;
        assign d_fill_off = 32'd0;
        assign d_fill_len = 16'd0;
        assign d_fill_slot = 2'd0;
      end
    end else begin : g_nomsu
      assign msu_l = 16'd0;
      assign msu_r = 16'd0;
      assign msu_vl = 16'd0;
      assign msu_vr = 16'd0;
      assign msu_v_ready = 1'b1;
      assign v_fetch_tgl = 1'b0;
      assign v_fetch_off = 32'd0;
      assign v_fetch_len = 32'd0;
      assign msu_dbg_code = 5'd0;
      assign msu_dbg_lat = 3'd0;
      assign msu_dbg_reqs = 4'd0;
      assign msu_audio_stop = 1'b0;
      assign msu_v_stop = 1'b0;
      assign msu_audio_ready = 1'b1;
      assign msu_head_hit = 1'b0;
      assign msu_pre_done = 1'b1;
      assign msu_pr_req = 1'b0;
      assign msu_pr_we = 1'b0;
      assign msu_pr_bank = 1'b0;
      assign msu_pr_addr = 22'd0;
      assign msu_pr_wd = 16'd0;
      assign msu_audio_sector = 22'd0;
      assign msu_data = 8'd0;
      assign msu_data_ack = 1'b1;
      assign a_fetch_tgl = 1'b0;
      assign a_fetch_off = 32'd0;
      assign a_fetch_len = 32'd0;
      assign d_fill_tgl = 1'b0;
      assign d_fill_off = 32'd0;
      assign d_fill_len = 16'd0;
      assign d_fill_slot = 2'd0;
    end
  endgenerate

  // ---- debug beeper: reports the MSU-1 init result as N beeps (3 repeats) ----
  //  1: ROM path query failed   2: bad path        3: open -> slot undefined
  //  4: .msu not found          5: other open error 6: .msu opened OK
  //  7: Pocket did not answer in time
  reg [21:0] bp_tick = 0;
  reg  [7:0] bp_slot = 0;
  reg  [1:0] bp_rep  = 0;
  reg [14:0] bp_sq   = 0;
  reg [11:0] bp_diag_d = 0;
  // Beeper. Silent while everything works.
  //  low tone  (init / track open problems): 1 ROM path query failed, 2 bad path, 3 open: slot undefined,
  //            4 .msu or track fetch error, 5 file not found, 7 Pocket did not answer, 8 malformed path, 9 other
  //  high tone (a track is playing but something is wrong; reported after 1.5 s):
  //            1 no pcm words, 2 no fifo fill, 3 never played, 4 output always 0, 5 stopped < 1 s (unknown),
  //            6 underruns, 8 core reset, 9 fetch error, 10 end of track reached early, 11 game stopped play
  wire       bp_aud   = (msu_diag == 4'd3);
  wire [4:0] bp_raw   = bp_aud ? ((msu_dbg_code == 5'd16) ? 5'd0 : (msu_dbg_code == 5'd21) ? 5'd7 : (msu_dbg_code - 5'd9)) : {1'b0, msu_diag};
  reg  [4:0] bp_prev  = 0;
  reg [25:0] bp_stab  = 0;
  always @(posedge clk_sys) begin
    if (bp_raw != bp_prev) begin
      bp_prev <= bp_raw;
      bp_stab <= 0;
    end else if (!bp_stab[25]) bp_stab <= bp_stab + 1'd1;
  end
  localparam BEEP_ENABLE = 1'b0;   // debug beeper off in release builds
  wire [4:0] bp_code = (BEEP_ENABLE && (bp_aud ? bp_stab[25] : bp_stab[22])) ? bp_prev : 5'd0;
  wire [2:0] bp_c2   = 3'd0;
  wire [3:0] bp_c3   = 4'd0;
  wire       bp_run  = (bp_code != 5'd0);
  wire [7:0] bp_e1   = {bp_code, 1'b0};
  wire [7:0] bp_g2   = bp_e1 + 8'd4;
  wire [7:0] bp_e2   = bp_g2 + {bp_c2, 1'b0};
  wire [7:0] bp_g3   = bp_e2 + 8'd4;
  wire [7:0] bp_e3   = bp_g3 + {bp_c3, 1'b0};
  wire [7:0] bp_len  = bp_e1 + 8'd9;
  wire       bp_on   = bp_run && (bp_rep != 2'd3) && !bp_slot[0] && (bp_slot < bp_e1);
  always @(posedge clk_sys) begin
    bp_sq <= bp_sq + 1'd1;
    bp_diag_d <= {bp_c3, bp_c2, bp_code};
    if (!bp_run || ({bp_c3, bp_c2, bp_code} != bp_diag_d)) begin
      bp_tick <= 0;
      bp_slot <= 0;
      bp_rep  <= 0;
    end else begin
      bp_tick <= bp_tick + 1'd1;
      if (bp_tick == 22'd3_221_000) begin
        bp_tick <= 0;
        if (bp_slot == bp_len - 1'd1) begin
          bp_slot <= 0;
          if (bp_rep != 2'd3) bp_rep <= bp_rep + 1'd1;
        end else bp_slot <= bp_slot + 1'd1;
      end
    end
  end
  wire       bp_wave = bp_aud ? bp_sq[12] : bp_sq[14];
  wire signed [17:0] bp_s = bp_on ? (bp_wave ? 18'sd3000 : -18'sd3000) : 18'sd0;

  // Mix SNES audio with MSU-1 audio and beeper (saturating)
  reg [15:0] mixed_l = 0, mixed_r = 0;
  reg signed [17:0] mix_l, mix_r;

  always @(posedge clk_sys) begin
    mix_l = $signed({{2{main_audio_l[15]}}, main_audio_l}) + $signed({{2{msu_l[15]}}, msu_l}) + $signed({{2{msu_vl[15]}}, msu_vl}) + bp_s;
    mix_r = $signed({{2{main_audio_r[15]}}, main_audio_r}) + $signed({{2{msu_r[15]}}, msu_r}) + $signed({{2{msu_vr[15]}}, msu_vr}) + bp_s;

    mixed_l <= (mix_l > 18'sd32767) ? 16'h7FFF : (mix_l < -18'sd32768) ? 16'h8000 : mix_l[15:0];
    mixed_r <= (mix_r > 18'sd32767) ? 16'h7FFF : (mix_r < -18'sd32768) ? 16'h8000 : mix_r[15:0];
  end

  assign audio_l = mixed_l;
  assign audio_r = mixed_r;

endmodule
