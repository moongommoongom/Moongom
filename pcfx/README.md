# PC-FX for Analogue Pocket (unofficial port) - 0.8

An unofficial Analogue Pocket port of the **PC-FX core for MiSTer by Kitrinx (Jamie Blanks)**:
https://github.com/MiSTer-devel/PC-FX_MiSTer

Shared with the original author's permission. This is not an official release by Kitrinx or
the MiSTer project. Please report problems with this port to the port, not to them.

Korean: [README.ko.md](README.ko.md). Bitstreams are in [Releases](https://github.com/moongommoongom/Moongom/releases)
only (`PCFX_Pocket_0.8.zip`; the same source is also attached there as `PCFX_Pocket_0.8_source.zip`).

## 0.8

- Synced with MiSTer-devel 2026-12-09 (commit e81cc46): VDC write timing, I/O write buffer, DRAM
  refresh, CPU cache timing, KING / Rainbow fixes. Fixes the dots in blank text rows
  (Dragon Knight 4 game over / continue screens, event subtitles).
- Pick only the .bin; the core opens the .cue with the same name.
- Debug menu items removed; only Overscan crop remains.
- Not yet: the CD drive timing changes of the same upstream update (FPGA space). Not finished,
  but games are fully playable.

## Credits

- **Kitrinx (Jamie Blanks)** - author of the MiSTer PC-FX core: the NEC V810 CPU, HuC6270 VDCs,
  HuC6261, HuC6272 KING, HuC6271 Rainbow, HuC6230 sound, CD drive, glue logic and mainboard.
  All of the PC-FX emulation in this core is Kitrinx's work.
- MiSTer project (Sorgelig and contributors) - the framework the original core was written for.
- Analogue - openFPGA core template and the APF framework files in `src/fpga/apf/`.
- Pocket port - the Pocket-side glue (APF loader for BIOS / .bin / .cue / backup RAM, SDRAM /
  PSRAM / SRAM memory mapping, video output, menu) and the changes listed in CHANGES.md.
  This port was made with heavy use of AI tools.

## License

GNU General Public License version 2, the same as the original core (see `LICENSE`).
This archive is the complete source of the PCFX Pocket 0.8 release, including the build
scripts. Files changed from PC-FX_MiSTer carry a "MODIFIED" note at the top; new files a
"New file for the port" note. CHANGES.md lists every change.

The files in `src/fpga/apf/` and `src/fpga/core/core_bridge_cmd.v` come from Analogue's
openFPGA core template and keep Analogue's notice; that notice states that the GPL prevails
where it applies.

No BIOS, game or other copyrighted data is included.

## Based on

- PC-FX_MiSTer, MiSTer-devel, commit e81cc46 (2026-12-09, "Many fixes and adjustments to
  match hardware testing"), except the CD drive files (see CHANGES.md).

## Building

1. Intel Quartus Prime Lite 25.1 (Cyclone V). Open `src/fpga/ap_core.qpf` and compile, or run
   `python sweep.py <tag> 10` from this folder (fitter seed 10, as used for 0.8).
2. `python make_package.py <tag>` turns `src/fpga/output_files/ap_core.rbf` into
   `pkg/Cores/PCFXPort.PCFX/bitstream.rbf_r` (bit-reversed) and zips `pkg/` into
   `output/PCFX_Pocket_<tag>.zip` (create the `output` folder first).

Defines used (set in ap_core.qsf): `PCFX_EXT_VRAM=1`, `PCFX_KRAM_PSRAM=1`, `SYNTHESIS=1`.

## Using the core

Put on the SD card, in `/Assets/pcfx/common/`:
- `pcfx.rom` - the PC-FX BIOS (1 MB, v1.00)
- `Game.bin` + `Game.cue` - single-bin disc dumps with the same name. Pick only the .bin;
  the core opens the .cue beside it. PREGAP cue sheets work as they are. Merge multi-bin
  dumps first (e.g. binmerge).

Backup RAM is saved to `/Saves/pcfx/common/pcfx.sav`.
