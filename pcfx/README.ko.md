# Analogue Pocket용 PC-FX (비공식 포팅) - 0.8

**Kitrinx(Jamie Blanks)가 만든 MiSTer PC-FX 코어**를 Analogue Pocket으로 옮긴 비공식 포팅입니다.
원본: https://github.com/MiSTer-devel/PC-FX_MiSTer

원작자의 허락을 받고 공개합니다. Kitrinx나 MiSTer 프로젝트의 공식 릴리즈는 아니므로, 이 포팅의
문제는 원작자가 아니라 이 저장소의 Issues로 알려주세요.

English: [README.md](README.md). 비트스트림은 [Releases](https://github.com/moongommoongom/Moongom/releases)에만
있습니다(`PCFX_Pocket_0.8.zip`, 같은 소스는 `PCFX_Pocket_0.8_source.zip`으로도 올려 두었습니다).

---

## 현재 상태

아직 완성은 아니지만 게임은 충분히 플레이할 수 있습니다. 에뮬레이션 자체는 Kitrinx의 코어이며,
CD 드라이브 파일을 뺀 나머지는 MiSTer-devel 커밋 e81cc46(2026-12-09)과 같습니다(아래 "알려진 제한" 참고).

| | |
|---|---|
| CD 게임 | `.bin` + `.cue` (단일 bin 덤프), 데이터 트랙과 CD 음악 트랙 |
| PREGAP이 있는 cue | 그대로 동작 (예: Der Langrisser FX, Zeroigar) |
| 백업 RAM (본체 내장 32 KB 저장 메모리) | SD 카드에 저장 |
| 영상 | 가로 256 / 512 모드, VDC 2개, KING 배경, Rainbow(동영상) |
| 컨트롤러 | 1P·2P PC-FX 패드 (2P는 Dock에서) |
| 세이브스테이트 (Memories) | 지원 안 함 |

## 0.8 변경점

- **최신 MiSTer-devel 코드의 실기 수준 타이밍 반영** (2026-12-09):
  - 화면 칩(HuC6270) VRAM 쓰기를 실기처럼 바로 다음 CPU 순번에 처리합니다.
  - I/O 쓰기 버퍼: 화면·사운드 칩에 쓰는 값을 버퍼에 담아 두고 CPU는 바로 다음 일을 합니다(실기와 같음).
  - 메인 RAM 리프레시를 화면 한 줄마다 몰아서 해서, CPU가 멈추는 시점이 실기와 같아졌습니다.
  - CPU 캐시 저장·복원(CHCW) 시간을 실기 측정값에 맞췄습니다.
  - KING / Rainbow(동영상 디코더)와 I/O 주소 판정 수정.
- **수정: 빈 글자 줄의 점.** 검은색이어야 할 줄에 빨간 점이 찍히던 문제입니다(드래곤 나이트 4 게임오버·
  이어하기 화면, 이벤트 자막 등). 이전 원본 코드에 있던 문제로, 원작자가 2026-12-09에 고쳤습니다.
- **`.bin`만 고르면 됩니다.** 같은 폴더의 같은 이름 `.cue`를 코어가 직접 엽니다.
- **Overscan crop** 설정 (위아래 4줄씩(MiSTer와 같음), 8, 12, 16줄, 끄기).
- 진단용 메뉴 항목 삭제.
- Pocket 쪽 타이밍 개선(CPU 연산자 검사, 명령 캐시 태그 쓰기를 미리 레지스터에 담음).

## BIOS (필수)

코어를 쓰려면 PC-FX BIOS가 필요합니다. 포함되어 있지 않으니 본인 기기에서 덤프한 파일을 쓰세요.

- **파일 이름:** `pcfx.rom` (정확히 이 이름, 소문자)
- **위치:** SD 카드의 `/Assets/pcfx/common/pcfx.rom` (하위 폴더가 아니라 `common` 바로 안)
- **크기:** 정확히 1,048,576바이트 (1 MB)
- **버전:** PC-FX BIOS v1.00 (CRC32 `76FFB97A`)
- 덤프 파일 이름이 다르면(예: `pcfx_v100.bin`, `pcfxbios.bin`, MiSTer `PCFX` 폴더의 `boot.rom`)
  이름만 `pcfx.rom`으로 바꾸면 됩니다.
- zip 안의 `/Assets/pcfx/common/PUT_pcfx.rom_HERE.txt`가 넣을 폴더를 표시합니다.

BIOS가 없거나 이름·크기가 다르면 검은 화면만 나옵니다.

## 설치

1. `PCFX_Pocket_0.8.zip`을 SD 카드 루트에 풉니다.
2. BIOS와 게임을 넣습니다.

```
/Assets/pcfx/common/
    pcfx.rom          PC-FX BIOS v1.00, 1 MB (포함되어 있지 않음)
    Game.bin          디스크 이미지 (단일 bin 덤프)
    Game.cue          cue 시트, 수정 없이, .bin과 같은 이름
/Saves/pcfx/common/
    pcfx.sav          백업 RAM (코어가 만듦)
```

3. 코어를 실행하고 `.bin`을 고릅니다.

`/Assets/pcfx/common/` 아래 하위 폴더를 써도 됩니다. `.cue`는 `.bin` 옆에 두세요.
트랙마다 `.bin`이 따로 있는 덤프는 먼저 하나로 합치세요(예: [binmerge](https://github.com/putnam/binmerge)).
cue 시트는 고치지 않고 그대로 씁니다.

## 조작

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

## 코어 설정

- **Overscan crop** - 화면 위아래 가장자리에서 숨길 줄 수: 4(기본, MiSTer와 같음), 8, 12, 16, 끄기.

## 세이브

PC-FX는 게임 세이브를 본체 내장 32 KB 백업 RAM에 저장합니다. 실기처럼 모든 게임이 같이 쓰며,
`/Saves/pcfx/common/pcfx.sav`에 저장됩니다. 코어를 메뉴에서 종료(Quit)하거나 슬립·전원을 끌 때
Pocket이 파일을 씁니다. 처음 쓸 때 BIOS나 게임이 백업 RAM 초기화를 물으면 첫 번째(初期化する)를 고르세요.

## 알려진 제한

- **CD 드라이브 타이밍** - 2026-12-09 원본 업데이트의 CD 드라이브 개선(읽기 버퍼, 탐색 시간 모델)은
  Pocket FPGA에 공간이 부족해 아직 넣지 못했습니다. CD 드라이브 파일은 그 이전 버전(2026-12-08)입니다.
- 세이브스테이트(Memories) 없음.
- 단일 bin 덤프만 지원(여러 bin은 먼저 합치기).
- 1P·2P만 지원, PC-FX 마우스와 멀티탭은 없음.
- FPGA가 거의 가득 찼습니다(논리 블록 98% 이상 사용). 새 기능은 공간을 먼저 확보해야 합니다.
- 가장 느린 조건의 타이밍 분석이 1ns 미만 차이로 완전히 통과하지는 않습니다. 플레이에서 문제는 보이지 않았습니다.

## 문제 해결

- **디스크가 안 잡힘 / BIOS 화면에서 멈춤** - `.cue`가 `.bin`과 이름이 똑같고 같은 폴더에 있는지 확인하세요.
- **Pocket이 cue를 따로 물어봄** - 예전 버전 코어가 남아 있는 경우입니다. 기존 `Cores/PCFXPort.PCFX` 폴더를
  지우고 0.8을 다시 푸세요.
- **시작하면 검은 화면** - `/Assets/pcfx/common/`에 `pcfx.rom`(BIOS v1.00, 정확히 1 MB)이 있는지 확인하세요.
- **세이브가 사라짐** - Pocket이 `pcfx.sav`를 쓰도록 메뉴에서 코어를 종료(또는 슬립·전원 끄기)하세요.

## 기술 메모

PC-FX 메모리를 Pocket에 배치한 방식:

| PC-FX | Pocket |
|---|---|
| 메인 RAM 2 MB, BIOS ROM 1 MB, FX-BMP | SDRAM (128.9 MHz, 시스템 클럭의 3배) |
| KING KRAM A / B (512 KB × 2) | 셀룰러 RAM(PSRAM) 2개 |
| VDC A VRAM (64 KB) | FPGA 블록 RAM |
| VDC B VRAM (64 KB) | 55 ns SRAM |
| 백업 RAM 32 KB | FPGA 블록 RAM, APF 브리지로 저장 |

- 시스템 클럭 42.954545 MHz. MiSTer 빌드와 같은 VCO를 쓰는 Pocket PLL에서 만듭니다.
- CD: APF 로더가 `.cue`를 읽어 드라이브의 목차(TRACK / INDEX / PREGAP)를 만들고, `.bin`에서 2352바이트
  섹터를 필요할 때 읽습니다. PREGAP 구간은 `.bin`에 없으므로, 그 뒤 위치를 모두 그 길이만큼 밀고 구간 안은 0으로 채웁니다.
- `.cue`는 APF 명령 0x0190(고른 `.bin`의 경로)과 0x0192(확장자를 `.cue`로 바꾼 파일 열기)로 찾습니다.
- `PCFX_EXT_VRAM`, `PCFX_KRAM_PSRAM` 정의로 외부 VRAM과 KRAM 경로를 고릅니다.

## 버전 기록

- **0.8** (2026-12-13) - MiSTer-devel 2026-12-09 반영(위 타이밍 수정), 빈 줄 점 수정, `.bin`만 선택,
  Overscan crop 설정, 진단 메뉴 삭제.
- **0.5.9** - 이전 공개 빌드: `.bin` + `.cue` CD 게임, PREGAP cue, SD 카드 백업 RAM 저장, 소리 수정,
  시작 시 이전 화면이 남던 문제 수정.

## 감사

- **Kitrinx (Jamie Blanks)** - MiSTer PC-FX 코어 제작자. NEC V810 CPU, HuC6270 VDC, HuC6261, HuC6272 KING,
  HuC6271 Rainbow, HuC6230 사운드, CD 드라이브, 글루 로직, 메인보드까지 PC-FX 에뮬레이션은 모두 Kitrinx의 작업입니다.
- MiSTer 프로젝트(Sorgelig 외) - 원본 코어가 만들어진 프레임워크.
- Analogue - openFPGA 코어 템플릿과 `src/fpga/apf/`의 APF 파일.
- Pocket 포팅 - Pocket 쪽 연결부(BIOS / `.bin` / `.cue` / 백업 RAM 로더, SDRAM·PSRAM·SRAM 메모리 배치,
  영상 출력, 메뉴)와 CHANGES.md에 적은 수정. AI 도구(Claude)의 도움을 많이 받았고, 저장소 주인이 방향을 정하고 테스트했습니다.

## 라이선스

Copyright (C) Jamie Blanks (Kitrinx) and the PC-FX_MiSTer contributors (PC-FX 코어).
Pocket 포팅 수정분 Copyright (C) 2026 moongommoongom.

원본과 같은 GNU GPL 버전 2입니다(`LICENSE`). 이 폴더가 0.8 릴리즈의 전체 소스이며 빌드 스크립트도
포함합니다. 원본에서 바꾼 파일은 맨 위에 "MODIFIED", 새 파일은 "New file for the port" 표기가 있고,
변경 내용 전체는 [CHANGES.md](CHANGES.md)에 있습니다(영문).

`src/fpga/apf/`와 `src/fpga/core/core_bridge_cmd.v`는 Analogue openFPGA 템플릿 파일로 Analogue의 안내문을
그대로 두었습니다. 그 안내문에 GPL이 적용되는 부분은 GPL이 우선한다고 적혀 있습니다.

BIOS, 게임 등 저작권이 있는 데이터는 포함되어 있지 않습니다.

## 빌드

1. Intel Quartus Prime Lite 25.1 (Cyclone V 5CEBA4F23C8). `src/fpga/ap_core.qpf`를 컴파일하거나, 이 폴더에서
   `python sweep.py <태그> 10`(0.8은 fitter seed 10).
2. `python make_package.py <태그>`로 `src/fpga/output_files/ap_core.rbf`를 비트 반전해
   `pkg/Cores/PCFXPort.PCFX/bitstream.rbf_r`로 만들고, `pkg/`를 `output/PCFX_Pocket_<태그>.zip`으로 묶습니다
   (`output` 폴더를 먼저 만드세요).

정의(`ap_core.qsf`): `PCFX_EXT_VRAM=1`, `PCFX_KRAM_PSRAM=1`, `SYNTHESIS=1`.
