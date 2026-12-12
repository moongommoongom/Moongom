# Analogue Pocket용 PC-FX (비공식 포팅) - 0.8

**Kitrinx(Jamie Blanks)가 만든 MiSTer PC-FX 코어**를 Analogue Pocket으로 옮긴 비공식 포팅입니다.
원본: https://github.com/MiSTer-devel/PC-FX_MiSTer

원작자의 허락을 받고 공개합니다. Kitrinx나 MiSTer 프로젝트의 공식 릴리즈는 아니므로,
이 포팅의 문제는 원작자가 아니라 이 저장소의 이슈로 알려주세요.

## 감사

- **Kitrinx (Jamie Blanks)** - MiSTer PC-FX 코어 제작자. NEC V810 CPU, HuC6270 VDC, HuC6261,
  HuC6272 KING, HuC6271 Rainbow, HuC6230 사운드, CD 드라이브, 글루 로직, 메인보드까지
  PC-FX 에뮬레이션은 모두 Kitrinx의 작업입니다.
- MiSTer 프로젝트(Sorgelig 외) - 원본 코어가 만들어진 프레임워크.
- Analogue - openFPGA 코어 템플릿과 `src/fpga/apf/`의 APF 파일.
- Pocket 포팅 - Pocket 쪽 연결부(BIOS / .bin / .cue / 백업 RAM 로더, SDRAM·PSRAM·SRAM 메모리
  배치, 영상 출력, 메뉴)와 CHANGES.md에 적은 수정. AI 도구(Claude)의 도움을 많이 받아 만들었습니다.

## 0.8 변경점

- 최신 MiSTer-devel 코드(2026-12-09, 커밋 e81cc46)를 반영했습니다. 화면 칩 쓰기 타이밍, I/O 쓰기
  버퍼, DRAM 리프레시, CPU 캐시 타이밍, KING / Rainbow 수정이 들어갔습니다.
  빈 글자 줄에 점이 찍히던 문제(드래곤 나이트 4 게임오버·이어하기 화면, 이벤트 자막 등)가 고쳐졌습니다.
- .bin만 고르면 됩니다. 같은 폴더의 같은 이름 .cue를 코어가 직접 엽니다.
- 진단용 메뉴 항목을 지우고 Overscan crop만 남겼습니다.
- 아직 안 들어간 것: 같은 업데이트의 CD 드라이브 타이밍 개선(읽기 버퍼, 탐색 시간). FPGA 공간이
  부족해서 다음 버전으로 미뤘습니다. 완성은 아니지만 게임은 충분히 플레이할 수 있습니다.

## 사용법

비트스트림은 [Releases](https://github.com/moongommoongom/Moongom/releases)에만 있습니다.
`PCFX_Pocket_0.8.zip`을 SD 카드 루트에 풀고, `/Assets/pcfx/common/`에 넣으세요.
- `pcfx.rom` - PC-FX BIOS (1 MB, v1.00, 포함되어 있지 않음)
- `Game.bin` + `Game.cue` - 같은 이름의 단일 bin 덤프. .bin만 고르면 됩니다.
  PREGAP이 있는 cue도 그대로 됩니다. bin이 여러 개인 덤프는 먼저 합치세요(binmerge 등).

백업 RAM은 `/Saves/pcfx/common/pcfx.sav`에 저장됩니다(코어 종료, 슬립, 전원 끌 때 기록).

## 라이선스

원본과 같은 GNU GPL 버전 2입니다(`LICENSE`). 이 폴더가 0.8 릴리즈의 전체 소스이며, 빌드 스크립트도
포함합니다. 같은 소스를 릴리즈 페이지에 `PCFX_Pocket_0.8_source.zip`으로도 올렸습니다.
원본에서 바꾼 파일은 맨 위에 "MODIFIED", 새 파일은 "New file for the port" 표기가 있고,
변경 내용 전체는 CHANGES.md에 있습니다. `src/fpga/apf/`와 `core_bridge_cmd.v`는 Analogue 템플릿
파일로 Analogue의 안내문을 그대로 두었습니다(GPL이 적용되는 부분은 GPL이 우선한다고 적혀 있음).

BIOS, 게임 등 저작권이 있는 데이터는 포함되어 있지 않습니다.

## 빌드

Intel Quartus Prime Lite 25.1(Cyclone V). `src/fpga/ap_core.qpf`를 컴파일하거나 이 폴더에서
`python sweep.py <태그> 10`(0.8은 fitter seed 10). 그다음 `python make_package.py <태그>`로
`.rbf`를 비트 반전해 `pkg/`와 함께 zip으로 묶습니다(`output` 폴더를 먼저 만드세요).
