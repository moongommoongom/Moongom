# PC-FX for Analogue Pocket (unofficial port) - 0.8

An unofficial Analogue Pocket port of the **PC-FX core for MiSTer by Kitrinx (Jamie Blanks)**:
https://github.com/MiSTer-devel/PC-FX_MiSTer

Shared with the original author's permission. This is not an official release by Kitrinx or the
MiSTer project, so please report problems with this port here (Issues), not to them.

Korean: [README.ko.md](README.ko.md). Bitstreams are in
[Releases](https://github.com/moongommoongom/Moongom/releases) only (`PCFX_Pocket_0.8.zip`; the
same source is attached there as `PCFX_Pocket_0.8_source.zip`).

---

## Status

Not finished, but games are fully playable. The emulation itself is Kitrinx's core, synced to
MiSTer-devel commit e81cc46 (2026-12-09) except the CD drive files (see Known limitations).

| | |
|---|---|
| CD games | `.bin` + `.cue` (single-bin dumps), data and CD audio tracks |
| PREGAP cue sheets | work as they are (e.g. Der Langrisser FX, Zeroigar) |
| Backup RAM (internal 32 KB save memory) | saved to the SD card |
| Video | 256- and 512-wide modes, both VDCs, KING backgrounds, Rainbow (FMV) |
| Controllers | PC-FX pad for player 1 and 2 (player 2 on the Dock) |
| Save states (Memories) | not supported |

## What's new in 0.8

- **Hardware-accurate timing from the latest MiSTer-devel code** (2026-12-09):
  - VDC (HuC6270) VRAM writes are taken in the next CPU slot, as on the console.
  - I/O write buffer: a write to the video / sound chips is held in a buffer and the CPU goes on,
    as on the console.
  - Main RAM refresh happens once per line, so the CPU pauses at the same points as on the console.
  - CPU cache dump / restore (CHCW) timing measured on the console.
  - KING / Rainbow (FMV decoder) and I/O address decode fixes.
- **Fixed: dots in blank text rows.** Red / garbage dots in rows that should be black, e.g. the
  Dragon Knight 4 game over and continue screens and event subtitles. This was an issue in the
  earlier upstream code, fixed upstream on 2026-12-09.
- **Pick only the `.bin`.** The core opens the `.cue` with the same name in the same folder.
- **Overscan crop** setting (4 lines per edge like MiSTer, 8, 12, 16 or off).
- Debug menu items removed.
- Timing work on the Pocket side (CPU operand checks and icache tag writes registered earlier).

## BIOS (required)

The core needs the PC-FX BIOS. It is not included; dump it from your own console.

- **File name:** `pcfx.rom` (exactly this name, lower case)
- **Location:** `/Assets/pcfx/common/pcfx.rom` on the SD card (directly in `common`, not in a subfolder)
- **Size:** exactly 1,048,576 bytes (1 MB)
- **Version:** PC-FX BIOS v1.00 (CRC32 `76FFB97A`)
- If your dump has another name (e.g. `pcfx_v100.bin`, `pcfxbios.bin`, or `boot.rom` from the
  MiSTer `PCFX` folder), just rename it to `pcfx.rom`.
- The zip contains `/Assets/pcfx/common/PUT_pcfx.rom_HERE.txt` to mark the folder.

If the BIOS is missing, has another name or the wrong size, the core shows a black screen.

## Installation

1. Unzip `PCFX_Pocket_0.8.zip` onto the root of the SD card.
2. Copy the BIOS and your games:

```
/Assets/pcfx/common/
    pcfx.rom          PC-FX BIOS v1.00, 1 MB (not included)
    Game.bin          disc image, single-bin dump
    Game.cue          its cue sheet, unchanged, SAME name as the .bin
/Saves/pcfx/common/
    pcfx.sav          backup RAM (created by the core)
```

3. Start the core and pick the `.bin`.

Subfolders under `/Assets/pcfx/common/` are fine; keep each `.cue` next to its `.bin`.
Dumps with one `.bin` per track (multi-bin cue) must be merged first, e.g. with
[binmerge](https://github.com/putnam/binmerge). The cue sheet is read by the core as it is.

## Controls

| PC-FX | Pocket |
|---|---|
| I | A |
| II | B |
| III | X |
| IV | Y |
| V | L |
| VI | R |
| Select | Select |
| Run | Start |

## Core settings

- **Overscan crop** - lines hidden at the top and bottom edge: 4 (default, like MiSTer), 8, 12,
  16 or Off.

## Saves

The PC-FX keeps game saves in its internal 32 KB backup RAM. It is shared by all games, like on
the console, and stored in `/Saves/pcfx/common/pcfx.sav`. The Pocket writes the file when you
quit the core (Quit in the menu), sleep or power off. On first use the BIOS or the game asks to
initialize the backup RAM: choose the first option (初期化する).

## Known limitations

- **CD drive timing** - the 2026-12-09 upstream changes to the CD drive (read-ahead buffer,
  seek time model) are not in yet: they do not fit in the Pocket's FPGA. The CD drive files are
  the previous upstream version (2026-12-08).
- No save states (Memories).
- Single-bin dumps only (merge multi-bin dumps first).
- Players 1 and 2 only; no PC-FX mouse or multitap.
- The FPGA is nearly full (over 98% of the logic blocks in use), so new features need space freed first.
- Timing analysis is not fully met at the slow corner (a fraction of a nanosecond); no effect has
  been seen in play.

## Troubleshooting

- **"No disc" / the BIOS screen stays** - check that the `.cue` has exactly the same name as the
  `.bin` and is in the same folder.
- **The Pocket asks for a cue sheet** - an older version of the core was installed; delete the old
  `Cores/PCFXPort.PCFX` folder and unzip 0.8 again.
- **Black screen at start** - check `pcfx.rom` (BIOS v1.00, exactly 1 MB) in `/Assets/pcfx/common/`.
- **Saves disappear** - quit the core from the menu (or sleep / power off) so the Pocket writes
  `pcfx.sav`.

## Technical notes

How the PC-FX memories are placed on the Pocket:

| PC-FX | Pocket |
|---|---|
| Main RAM 2 MB, BIOS ROM 1 MB, FX-BMP | SDRAM (128.9 MHz, 3 x the system clock) |
| KING KRAM A / B (2 x 512 KB) | the two cellular RAMs (PSRAM) |
| VDC A VRAM (64 KB) | FPGA block RAM |
| VDC B VRAM (64 KB) | 55 ns SRAM |
| Backup RAM 32 KB | FPGA block RAM, saved through the APF bridge |

- System clock 42.954545 MHz from a Pocket PLL with the same VCO as the MiSTer build.
- CD: the APF loader reads the `.cue` into the drive's table of contents (TRACK / INDEX / PREGAP)
  and reads 2352-byte sectors from the `.bin` on demand. A PREGAP gap is not in the `.bin`, so the
  loader shifts every later position by the gap length and returns zeros inside the gap.
- The `.cue` is found with the APF target commands 0x0190 (path of the selected `.bin`) and
  0x0192 (open the file with the extension changed to `.cue`).
- `PCFX_EXT_VRAM` and `PCFX_KRAM_PSRAM` select the external VRAM and KRAM paths.

## Version history

- **0.8** (2026-12-13) - synced with MiSTer-devel 2026-12-09 (timing fixes above), blank-row dots
  fixed, `.bin`-only loading, Overscan crop setting, debug menu removed.
- **0.5.9** - earlier public build: CD games from `.bin` + `.cue`, PREGAP cue sheets, backup RAM
  saved to the SD card, audio fix, no old picture at start.

## Credits

- **Kitrinx (Jamie Blanks)** - author of the MiSTer PC-FX core: the NEC V810 CPU, HuC6270 VDCs,
  HuC6261, HuC6272 KING, HuC6271 Rainbow, HuC6230 sound, CD drive, glue logic and mainboard.
  All of the PC-FX emulation in this core is Kitrinx's work.
- MiSTer project (Sorgelig and contributors) - the framework the original core was written for.
- Analogue - openFPGA core template and the APF framework files in `src/fpga/apf/`.
- Pocket port - the Pocket-side glue (APF loader for BIOS / `.bin` / `.cue` / backup RAM, SDRAM /
  PSRAM / SRAM memory placement, video output, menu) and the changes listed in CHANGES.md.
  Made with heavy use of AI tools (Claude); the repository owner set the direction and tested.

## License

Copyright (C) Jamie Blanks (Kitrinx) and the PC-FX_MiSTer contributors (the PC-FX core).
Pocket port changes copyright (C) 2026 moongommoongom.

GNU General Public License version 2, the same as the original core (see `LICENSE`).
This folder is the complete source of the 0.8 release, including the build scripts. Files changed
from PC-FX_MiSTer carry a "MODIFIED" note at the top; new files a "New file for the port" note.
[CHANGES.md](CHANGES.md) lists every change.

The files in `src/fpga/apf/` and `src/fpga/core/core_bridge_cmd.v` come from Analogue's openFPGA
core template and keep Analogue's notice; that notice states that the GPL prevails where it applies.

No BIOS, game or other copyrighted data is included.

## Building

1. Intel Quartus Prime Lite 25.1 (Cyclone V 5CEBA4F23C8). Open `src/fpga/ap_core.qpf` and compile,
   or run `python sweep.py <tag> 10` from this folder (fitter seed 10, as used for 0.8).
2. `python make_package.py <tag>` turns `src/fpga/output_files/ap_core.rbf` into
   `pkg/Cores/PCFXPort.PCFX/bitstream.rbf_r` (bit-reversed) and zips `pkg/` into
   `output/PCFX_Pocket_<tag>.zip` (create the `output` folder first).

Defines (set in `ap_core.qsf`): `PCFX_EXT_VRAM=1`, `PCFX_KRAM_PSRAM=1`, `SYNTHESIS=1`.
