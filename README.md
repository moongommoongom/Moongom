# PC-FX 0.8 (`PCFXPort.PCFX`) — new

Unofficial Analogue Pocket port of **Kitrinx's MiSTer PC-FX core** ([PC-FX_MiSTer](https://github.com/MiSTer-devel/PC-FX_MiSTer)), shared with the original author's permission. Source and documentation: [`pcfx/`](pcfx/) ([English](pcfx/README.md), [한국어](pcfx/README.ko.md), [changes](pcfx/CHANGES.md)). 0.8 syncs the latest MiSTer-devel timing fixes (VDC writes, I/O write buffer, DRAM refresh, CPU cache), fixes the dots in blank text rows (Dragon Knight 4), and loads the .cue by itself — pick only the .bin. The upstream CD drive timing changes are not in yet (FPGA space). GPLv2. Bitstreams are in [Releases](https://github.com/moongommoongom/Moongom/releases) only. BIOS (`pcfx.rom`) and games are not included.

---

# Genesis MD+ 0.8.1 (`Moongom.GenesisMDplus`)

Sega Genesis / Mega Drive core with **MD+ CD audio** (cue + wav, no conversion tool) and **save states (Memories)**, based on the Analogizer Genesis core. Source and documentation: [`genesis_mdplus/`](genesis_mdplus/) ([English](genesis_mdplus/README.md), [한국어](genesis_mdplus/README.ko.md), [changes](genesis_mdplus/CHANGELOG.md), [technical notes](genesis_mdplus/docs/TECHNICAL.md)). 0.8.1 fixes wrong colours / empty-looking pixels that appeared on some power-ons. Bitstreams are in [Releases](https://github.com/moongommoongom/Moongom/releases) only.

---

# SNES MSU-1 + Save States 0.8.7 (`Moongom.SNES_MSU_SS`) — improved 0.8

**Version 0.8.5** is the improved 0.8 and replaces it (same core folder `Moongom.SNES_MSU_SS`). It is built on the R1 line in [`src/`](src/) (clean MSU-1 audio) with the MiSTer SNES save states ported in. Bitstreams are in [Releases](https://github.com/moongommoongom/Moongom/releases) only. Technical notes: [`docs/0.8.5.md`](docs/0.8.5.md).

**0.8.7**: MSU-1 track selects are answered at once (the core reads the `.msp` pack index for tracks 0-255 when it starts), as on bsnes. MSU-1 patches that wait for the busy flag inside their NMI handler work now (Area 88 / U.N. Squadron: black screen with music before). All 8 bitstreams rebuilt.

**0.8.6** is a bug fix for 0.8.5: in-game saves (`.sav`) on `snes_main.rev` (plain carts, S-DD1, BS-X) are kept again. 0.8.5 lost them after the core was closed and started again. Only `snes_main.rev` changed.

- **Save states** for plain carts and for **SA-1, Super FX, CX4, DSP-n and S-DD1** carts (NTSC and PAL). **SPC7110** save states are experimental (a state saved while the game unpacks graphics can show broken graphics after a load). BS-X and OBC1 carts have no save states. Save with the Analogue button + Up; load from the Memories menu.
- **MSU-1 position in save states:** the music track, play position (about 0.4 s steps), volume and repeat flag are saved; after a load the track continues where it was. Voice clips are not saved.
- **MSU-1 music + voice packs** (FF6) play together on the NTSC main bitstream; save state loads work while music and voice stream.
- **8 bitstreams** (the APF maximum) in one core folder, chosen automatically by the loader from the ROM header:

| Bitstream | Games |
|---|---|
| `snes_main.rev` | NTSC plain carts, S-DD1, BS-X (FF6 voice packs, light gun) |
| `snes_spc.rev` | SPC7110 |
| `snes_pal.rev` | PAL plain carts, PAL CX4 / DSP-n |
| `snes_cx4dsp.rev` | NTSC CX4 / DSP-n (Mega Man X2/X3, Super Mario Kart, Pilotwings, …) |
| `snes_sa1.rev` / `snes_sa1p.rev` | SA-1 NTSC / PAL |
| `snes_gsu.rev` / `snes_gsup.rev` | Super FX NTSC / PAL |

- The coprocessor bitstreams have no voice stream, no MSU-1 data track and no light gun (room for the save state logic). The PAL bitstream is one of them, so PAL Super Scope games have no light gun.
- **Testing status:** the FF6 music + voice and save state path was tested on hardware during development (R1SS test builds). The coprocessor and SPC7110 save states are new in 0.8.5 and less tested; please report problems as issues.
- **Use MSUPackMaker to pack your MSU-1 audio** into `.msp` / `.ms1` files (Windows: `tools/MSUPackMaker.exe`, macOS: `tools/MSUPackMaker_macOS`, [`docs/MSUPackMaker.md`](docs/MSUPackMaker.md)).
- Unofficial; not made or supported by the upstream authors. Developed with heavy help from an AI assistant (Claude, Anthropic) and directed/tested by the owner.
- **No ROMs, BIOS, DSP firmware dumps or MSU-1 audio are included; supply your own game files.**
- GPLv3, see `LICENSE` and `CREDITS.md`. Build: Quartus Prime 25.1 Lite, `quartus_sh -t generate.tcl <variant>` in the repository root (variants in [`docs/0.8.5.md`](docs/0.8.5.md)), then bit-reverse the `.rbf` to `.rev`. Package files: `pkg/pocket/Cores/Moongom.SNES_MSU_SS/`.

---

# Previous: SNES MSU-1 + Save States 0.8

**Version 0.8** was a line based on the experimental save-state SNES core (drizzt/openfpga-snes, `agg23.SNES_experimental`) with MSU-1 BGM and voice packs added. Source: [`snes_msu_ss/`](snes_msu_ss/). Bitstreams are in [Releases](https://github.com/moongommoongom/Moongom/releases) only. The older 0.5 text further below describes the R1 line that 0.8.5 is built on (`src/` now holds the 0.8.5 source).

- **Save states:** save with the Analogue button + Up; load from the Memories menu. MSU-1 music state (track, position, volume, repeat) is stored in the save state.
- **Not included in 0.8:** Super Scope / Justifier (light gun), BSX, SPC7110, Analogizer, beeper.
- **Use MSUPackMaker to pack your MSU-1 audio** into `.msp` / `.ms1` files before copying them to the SD card.
- **MSUPackMaker:** `tools/MSUPackMaker.exe` (source in `tools/msupack/`) packs thousands of `.pcm` tracks into one `.msp` (music) and `.ms1` (voice) pack. No 4 GiB limit; music and voice play in parallel. Usage: [`docs/MSUPackMaker.md`](docs/MSUPackMaker.md) ([한국어](docs/MSUPackMaker.ko.md)).
- 7 bitstreams in one core folder (NTSC/PAL × main, S-DD1, SA-1, Cx4) chosen automatically by the loader from the ROM header.
- Unofficial; not made or supported by the upstream authors. Developed with heavy help from an AI assistant (Claude, Anthropic) and directed/tested by the owner. Hardware-tested mainly on the NTSC build; the others are less tested.
- **No ROMs, BIOS, DSP firmware dumps or MSU-1 audio are included; supply your own game files.** (`.mif` chip data under `rtl/upstream/chip/` is carried over unchanged from upstream.)
- GPLv3, see `LICENSE` and `CREDITS.md`. Build: Quartus Prime 25.1 Lite, `quartus_sh -t generate.tcl <variant>` inside `snes_msu_ss/`, then bit-reverse the `.rbf` to `.rev`.

---

# SNES (MSU-1) for Analogue Pocket — unofficial modified build

An **unofficial, experimental, personal fork** of agg23's openFPGA SNES core (openfpga-snes 0.4.4).
**Current version: Moongom 0.5** (the former build 19 line).
It is **not** made, endorsed or supported by agg23, srg320 or the MiSTer project, and it is **not** a
pull request or proposal to upstream. Please do **not** report problems with this build to them;
open an issue here instead.

## AI disclosure
This fork was developed with heavy help from an AI assistant (Claude, by Anthropic), directed and
tested by the repository owner. Expect rough edges. It has not been reviewed by the upstream authors.

## What this fork changes (vs upstream 0.4.4)
Upstream already contains the MSU-1 HDL (`MSU.sv`, `msu_audio.v`, `msu_data_store.sv`, `msu_fifo.v`,
ported from MiSTer) but ships it disabled (`USE_MSU=0`) and without Pocket data/audio streaming.
This fork:
- enables MSU-1 and connects it to the Pocket (APF data slots / bridge: `msu_bridge.v`, `core_bridge_cmd.v`, `core_top.sv`),
- modifies the MSU audio/data path (buffering, aligned reads, retries) to stream tracks from the SD card,
- adds a CPU Turbo setting (Off / On),
- removes debug beeps,
- provides different chip combinations per bitstream to fit the FPGA, all selected automatically from ONE core folder (the chip32 loader reads the ROM header),
- adds an optional MSU-1 pack format (`.msp` / `.ms1`…) and the MSUPackMaker tool (see `docs/MSUPackMaker.md`).
See `patches/` for the exact diff against upstream 0.4.4 (about +3,600 lines).

## What's included
One core folder, `Cores/Moongom.SNES_MSU`, holds several bitstreams. At load time the loader reads the ROM header and
picks one (all chips do not fit the FPGA together, ~96% ALM full):

| Bitstream | Chips | Selected for |
|---|---|---|
| `snes_main.rev` / `snes_pal.rev` | SA-1, Super FX (GSU), S-DD1, MSU-1 | most games, SA-1 / GSU / S-DD1 games |
| `snes_spc.rev` | SPC7110, BSX, S-DD1, MSU-1 | SPC7110, BSX |
| `snes_cx4dsp.rev` / `snes_cx4dsp_pal.rev` | CX4, DSP-n (1–4), ST010, Super FX, MSU-1 | Mega Man X2/X3, Super Mario Kart, Pilotwings, … |

NTSC and PAL variants are chosen from the ROM region. The automatic selection (`loader.bin`) is not yet verified on all games.

## Download / Install
Download `Moongom_SNES_MSU1_core_r1.zip` from the [Releases](https://github.com/moongommoongom/Moongom/releases) page (the repository holds source only, no `.rev` bitstreams). Copy the `Cores/Moongom.SNES_MSU` folder (and remove any older `Moongom.SNES_MSU*` folders) to the root of your Pocket SD card. You may remove the
original `agg23.SNES` core or keep it side by side.

See also: [한국어 README](README.ko.md).

## Using MSU-1
You must supply your own game files. Put them next to the ROM, with matching names:

    game.sfc   game.msu (may be empty)   game-1.pcm   game-2.pcm ...

and, packed with MSUPackMaker:  `game.sfc   game.msp   game.ms1 ...`

### Pack files
For games with thousands of `.pcm` files use [MSUPackMaker](docs/MSUPackMaker.md) to build `game.msp` (music) and `game.ms1`… (voice). No 4 GiB limit; music and voice play in parallel.

PCM format: header `MSU1`, 32-bit loop point, then 16-bit little-endian stereo at 44.1 kHz.
**No ROMs, PCM audio or other copyrighted game data are included or may be distributed with this core.**

## CPU Turbo
Off / On (6 master clocks, FastROM speed). The old "Max" level was removed. Turbo is disabled automatically
for SA-1 and S-DD1 games. Some games may freeze with turbo enabled; leave it Off if so.

## Known issues / status
- Experimental. Tested mainly on Tales of Phantasia and Final Fantasy VI MSU-1 packs; not every game is tested.
- The CPU Turbo freezing issue has not been fully root-caused.
- SA-1 + GSU + S-DD1 and CX4 + DSP-n cannot share one bitstream (they do not fit the FPGA together), so they are separate bitstreams in the same core folder.
- Timing is not fully clean in the latest builds: main-clock setup slack is slightly negative in NTSC main (−0.14 ns), CX4/DSP NTSC (−0.81), CX4/DSP PAL (−0.27) and SPC (−0.69); PAL main meets timing (+0.17). Hold is met everywhere. Not all variants are verified on hardware.
- In some folders with thousands of files MSU-1 did not start while the same files worked elsewhere (cause not found). Packs (`.msp`) or a separate folder helped.

## License and source
This work is a modification of GPLv3 software and is distributed under the **GNU GPL v3** (see `LICENSE`).
**Exception:** the PC-FX core in [`pcfx/`](pcfx/) is a modification of GPLv2 software (PC-FX_MiSTer by Kitrinx) and is
distributed under the **GNU GPL v2** (see [`pcfx/LICENSE`](pcfx/LICENSE)); the GPLv3 above does not apply to it.
Other folders with their own license notice (e.g. [`genesis_mdplus/`](genesis_mdplus/)) follow that notice.
The complete corresponding source is this repository:
- `src/` — modified Quartus project (HDL, chip32 loader `src/support/loader.asm`)
- `patches/msu1-vs-openfpga-snes-0.4.4.patch` — all changes against upstream openfpga-snes 0.4.4
- `tools/` — `rbf_to_rev.py` (bitstream converter), `MSUPackMaker.exe` (Windows) / `MSUPackMaker_macOS` (macOS) + source `tools/msupack/` (usage: `docs/MSUPackMaker.md`)
- `docs/` — notes and dev log (`DEVLOG.md`, Korean)

Build: Quartus Prime 25.1 Lite, `quartus_sh -t generate.tcl <variant>` (variants: `ntsc`, `pal` = CX4/DSP-n; `ntsc_sa1gsu`, `pal_sa1gsu` = SA-1/GSU/S-DD1; `ntsc_spc` = SPC7110/BSX), then `python3 tools/rbf_to_rev.py ap_core.rbf out.rev`.
The loader is assembled with bass + bass-chip32 (`src/support/loader.asm`).

See `CREDITS.md` for attribution.

## Repository
https://github.com/moongommoongom/Moongom (upstream: https://github.com/agg23/openfpga-snes)

## Contributing / upstream
This is a separate fork. Do not send this work to upstream repositories unless the maintainers ask for it.
