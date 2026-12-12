# Changes from PC-FX_MiSTer (GPLv2 section 2(a) notice)

Base: PC-FX_MiSTer by Kitrinx (Jamie Blanks), https://github.com/MiSTer-devel/PC-FX_MiSTer ,
commit e81cc46 (2026-12-09). Changes made for the Analogue Pocket port, 2026-11 to 2026-12-13.
Every file listed here carries a note at its top.

## Not taken from the base

- `PCFX.sv`, `sys/`, the MiSTer PLL and SDCs, `rtl/pll*`, savestates (DDR3) and the MiSTer
  scaler path: replaced by the Pocket top level (`src/fpga/core/pocket/`, `core_top.v`).
- The CD drive files `rtl/cdrom/cd_mech.sv`, `cd_scsi_target.sv`, `pcfx_cd_drive.sv` and
  `pcfx_cd_pkg.sv` are the earlier upstream version (2026-12-08). The 2026-12-09 read-ahead
  buffer / seek model changes do not fit in the Pocket's FPGA yet.

## New files (Pocket port)

- `core/pocket/pcfx_pocket.sv` - Pocket board wiring (the MiSTer `PCFX.sv` role).
- `core/pocket/pocket_loader.sv` - APF loader: BIOS, .cue parsing into the TOC (PREGAP
  aware), .bin sectors on demand, backup RAM size; opens the .cue named after the .bin
  (APF target commands 0x0190 / 0x0192).
- `core/pocket/pocket_hps_shim.sv` - APF bridge to the MiSTer-style ioctl / sd_buff traffic.
- `core/pocket/pocket_bios_dl.sv`, `pocket_video.sv`, `pocket_i2s.v`, `pcfx_pll.v`,
  `pcfx_vram_sram.sv` (VDC B VRAM in the Pocket SRAM).
- `core/pcfx/rtl/mem/pcfx_kram_psram.sv` - KRAM in the Pocket cellular RAM.

## Modified files

- `mem/pcfx_memory.sv` - memory controller rewritten for the Pocket SDRAM (main RAM, BIOS,
  FX-BMP) and the KRAM PSRAM ports.
- `memchips/sram_upd43256.sv` - backup SRAM with a second port on the APF bridge (save file).
- `mainboard/pcfx_mainboard.sv`, `mainboard/pcfx_vdc_slot.sv` - external VRAM and backup SRAM
  ports (`PCFX_EXT_VRAM`), debug outputs.
- `chips/huc6270/huc6270.sv`, `huc6270_sprite.sv` - optional asynchronous sprite cache for
  the VDC whose VRAM is the external SRAM; debug outputs.
- `chips/huc6261/huc6261.sv` - debug outputs only.
- `cpu/v810/necv810_sysctl.sv` - the address trap (PSW.AE / ADTRE debug feature) left out
  for timing.
- `cpu/v810/NECv810.sv`, `necv810_ufp.sv`, `necv810_useq.sv` - FP operand classes and the
  divide-by-zero test registered with the operands (timing only, same behaviour).
- `cpu/v810/necv810_fetch.sv` - icache tag write data no longer waits for the redirect
  (timing only, same behaviour).
- `core/core_top.v`, `core/pcfx_files.qip`, `core/core_constraints.sdc`,
  `ap_core.qsf` - Analogue core template adapted for this core.
- `pkg/Cores/PCFXPort.PCFX/*.json` - Pocket core definition.
