# PC-FX for Analogue Pocket (unofficial port) - 0.8

Unofficial Analogue Pocket port of the PC-FX core for MiSTer by Kitrinx (Jamie Blanks),
https://github.com/MiSTer-devel/PC-FX_MiSTer - shared with the original author's permission.
Not an official Kitrinx / MiSTer release: please report problems to the port, not to them.

All of the PC-FX emulation is Kitrinx's work. Thanks also to the MiSTer project and to
Analogue (openFPGA template).

## License and source

GNU General Public License version 2 (see LICENSE), like the original core.
The complete source of this release is published next to it as
PCFX_Pocket_0.8_source.zip (same release page).

## Setup

Unzip onto the root of the SD card, then put in /Assets/pcfx/common/ :
- pcfx.rom - the PC-FX BIOS (1 MB, not included)
- Game.bin + Game.cue - single-bin disc dumps with the same name. Pick only the .bin;
  the core opens the .cue beside it. Merge multi-bin dumps first (e.g. binmerge).

Backup RAM is saved to /Saves/pcfx/common/pcfx.sav (written when you quit the core,
sleep or power off).

## 0.8

- Synced with MiSTer-devel 2026-12-09: VDC write timing, I/O write buffer, DRAM refresh,
  CPU cache timing, KING / Rainbow fixes. Fixes the dots in blank text rows
  (e.g. Dragon Knight 4).
- Pick only the .bin.
- Debug menu items removed.
- Not yet: the CD drive timing changes from the same upstream update (FPGA space).
