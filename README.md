# 🌀 포탈 크기 퍼즐 (Portal Size Puzzle) v1.1.0 — 1인칭 3D + 창작모드

**파란 문과 주황 문의 크기 비율(`0.5x ~ 2.0x`)**에 따라 통과한 플레이어·큐브의 **스케일·질량·이동속도·점프력**이 물리적으로 변환되는 **진짜 1인칭 3D 퍼즐 게임**입니다.

- 엔진: **Godot 4.7.2** (GDScript · 3D `CharacterBody3D` + `Camera3D` + `SubViewport` 포탈 투과 · GL Compatibility)
- 버전: **v1.1.0** — 1인용 본편 **12개 3D 테스트룸** + **마인크레프트식 1인칭 3D 창작모드**(JSON v1 저장·공유·즉시 테스트 플레이·`res://levels/custom/` 자동 편입)
- 플랫폼: **Windows 64비트 EXE** · **Android APK (디버그 서명)** — GitHub Actions 자동 검증·빌드·릴리스
- 기존 2D/2.5D 사이드뷰 버전(`v0.1.0 ~ v0.3.0`)은 Git 태그 `v0.3.0` 및 [`docs/legacy-2d/`](docs/legacy-2d/README.md)에 보존되어 있습니다.

---

## 핵심 메커니즘

1. **진짜 1인칭 3D 시점 (`CharacterBody3D` + `Camera3D`)**
   - 벽·바닥·천장의 흰색 포탈 가능 패널에 파란 문 / 주황 문을 자유롭게 설치합니다.
   - 크로스헤어 색상 피드백으로 설치 가능(청록) · 큐브 집기(민트) · 설치 불가(빨강)를 즉시 확인할 수 있습니다.
2. **포탈 크기 비율 변환 (`0.5x ~ 2.0x`)**
   - 입구 포탈 크기 $s_{\text{in}}$과 출구 포탈 크기 $s_{\text{out}}$의 비율 $r = s_{\text{out}} / s_{\text{in}}$만큼 엔티티 스케일이 변환됩니다.
   - **스케일 연동 물리**:
     - 키·충돌 캡슐·카메라 눈높이 $\propto s$
     - 질량 $\propto s^3$ (예: `1.0x` 큐브 `10kg` → `2.0x` 확대 시 `80kg`, 중량 발판 `45kg` 활성화!)
     - 이동속도 $\propto s^{0.45}$, 점프 속도 $\propto s^{0.50}$ (도약 높이 $\propto s$)
   - **운동량 보존 + 롤/중력 보정**: 바닥 포탈로 떨어지며 얻은 낙하 속도가 벽 포탈에서 수평 플링(Fling)으로 변환되며, 벽↔바닥·천장 전환 직후 카메라 롤과 중력 방향이 부드럽게 안정화됩니다.
   - **포탈 투과 렌더**: `SubViewport` 기반 1차 시야 투과를 지원하며, 저사양/헤드리스 환경 또는 설정 해제 시 발광 폴백 셰이더로 자동 전환됩니다.

---

## 조작 방법

### PC (키보드 + 마우스 Pointer Lock)
| 입력 | 동작 |
|---|---|
| `W / A / S / D` | 1인칭 이동 |
| `Space` | 점프 |
| 마우스 이동 | 1인칭 시점 회전 (Pointer Lock) |
| 마우스 좌클릭 / 우클릭 | 파란 포탈 / 주황 포탈 발사 |
| `Q` / `Z` 또는 마우스 휠 | 발사 포탈 크기 조절 (`0.5x`, `0.75x`, `1.0x`, `1.5x`, `2.0x`) |
| `E` | 3D 물리 큐브 집기 / 놓기 |
| `X` | 설치된 포탈 회수 |
| `R` | 현재 테스트룸 리셋 |
| `H` | 현재 테스트룸 힌트 표시/숨김 |
| `Esc` | 일시정지 / 메뉴 |

### 모바일 (터치 환경 자동 감지)
- **좌측 하단 가상 스틱**: 이동
- **우측 영역 드래그**: 시점 회전
- **우측 버튼 클러스터**: 파랑 포탈 · 주황 포탈 · 크기 전환(`0.5x~2.0x`) · 점프 · 집기/놓기 · 리셋 · 메뉴
- 설정 메뉴에서 터치 조작 표시를 `자동 감지 / 항상 표시 / 끄기`로 변경할 수 있습니다.

---

## 1인용 본편 — 12개 3D 테스트룸 & 세계관

> **세계관**: 학계에서 추방된 前 수석 관리자 **베일**이 버려진 연구 시설에 초능력자 **실험체 07**을 가두고 자신의 크기 비율 이론을 시험합니다. 실험체 07은 12개의 시험실을 돌파해 스승의 공식을 뛰어넘는 **청출어람(靑出於藍)** 엔딩에 도달합니다.

| 막 | 테스트룸 | 이름 | 핵심 기믹 |
|---|---|---|---|
| 1막 · 각성 | `1-1` (01) | 각성실 | 1인칭 이동 · 점프 · 시점 조작 |
| 1막 · 각성 | `1-2` (02) | 첫 번째 문 | 유리 격벽 너머 1:1 포탈 이동 |
| 1막 · 각성 | `1-3` (03) | 실험체 큐브 | 큐브 집기(`E`) · 8kg 압력 발판 · 보안 게이트 |
| 1막 · 각성 | `1-4` (04) | 축소의 통로 | `1.0x → 0.5x` 축소로 1.18m 낮은 틈 통과 |
| 2막 · 비율의 지배 | `2-1` (05) | 거인의 도약 | `1.0x → 2.0x` 확대로 2.45m 고단차 도약 |
| 2막 · 비율의 지배 | `2-2` (06) | 중량 저울 | 큐브 `2.0x`(80kg) 확대로 45kg 중량 발판 가압 |
| 2막 · 비율의 지배 | `2-3` (07) | 운동량 도약 | 바닥→벽 낙하 운동량 보존 플링(Fling) |
| 2막 · 비율의 지배 | `2-4` (08) | 천장의 낙하 | 천장·바닥 연속 가속 및 롤/중력 안정화 |
| 3막 · 청출어람 | `3-1` (09) | 이중 배율 | `0.5x` 축소 통과 후 `2.0x` 재확대 |
| 3막 · 청출어람 | `3-2` (10) | 작은 틈, 무거운 문 | 보관실 큐브 추출 후 2.0x(80kg) 확대 가압 |
| 3막 · 청출어람 | `3-3` (11) | 베일의 시험장 | 큐브 확대(80kg) + 바닥→벽 운동량 도약 복합 |
| 3막 · 청출어람 | `3-4` (12) | 중앙 통제실 · 청출어람 | 최종 이중 중량 잠금 해제 · 엔딩 코어 |

---

## 마인크레프트식 1인칭 창작모드 (v1.1.0)

- **진입**: 메인 메뉴 → **[창작모드 (1인칭 3D 블록 에디터)]**
- **자유 비행 & 편집 (PC)**: `WASD` 이동 · `Space` 상승 · `Shift`/`Ctrl` 하강 · 좌클릭 설치 · 우클릭 삭제 · `1~9, 0`/휠 팔레트 10종 선택 · `G` 그리드 스냅(`1.0m`/`0.5m`) · `R` 90° 회전 · `E` 속성 편집 · `Ctrl+Z`/`Ctrl+Y` Undo/Redo · `P` 즉시 테스트 플레이 (`Tab`/`Esc`로 에디터 복귀) · `Alt` 커서 토글
- **모바일 터치 에디터**: 좌측 이동 스틱 · 우측 드래그 시점 · `▲ 상승`/`▼ 하강` · 설치 · 삭제 · 속성 · 테스트 버튼 자동 표시
- **JSON 직렬화 (`schema_version: 1`)**: `user://custom_stages/*.json` 저장·복제·삭제·클립보드 내보내기/가져오기, `res://levels/custom/*.json` 자동 확장 로드, 메인 메뉴 **[스테이지 선택 → 사용자 스테이지]** 탭에서 바로 플레이 가능

---

## 프로젝트 구조

```text
project.godot / main.tscn / export_presets.cfg
levels/custom/                    번들 확장 JSON 스테이지 (LevelCatalog 자동 로드)
scripts/
  game.gd                         메인 상태 기계(MENU/PLAYING/PAUSED/CLEARED/ENDING/EDITOR), 입력·기록
  audio.gd                        프로시저럴 효과음(SFX) + 앰비언트 배경음 루프(BGM)
  core/
    game_settings.gd              감도·볼륨·화질·SubViewport·터치 자동감지·키바인딩 설정
    story_dialogue.gd             12개 테스트룸 한국어 대사 및 청출어람 엔딩 에필로그
  editor/
    stage_serializer.gd           JSON v1 스키마 직렬화·엄격 검증·ChamberBuilder 변환
    custom_stage_store.gd         user://custom_stages/ 및 res://levels/custom/ CRUD·내보내기/가져오기
    creative_editor.gd            1인칭 Noclip 비행 에디터·그리드 스냅 고스트·Undo/Redo
  portal/
    portal_math.gd                3D 포탈 기저·표면 적합·비율 변환·운동량·롤/중력·가상 카메라 수학
    portal_node.gd                3D 포탈 노드(SubViewport 투과 + 폴백, Area3D 텔레포트)
    portal_manager.gd             파랑/주황 포탈 쌍 관리·레이캐스트 배치 판정·겹침 차단
  player/
    player_controller.gd          1인칭 3D CharacterBody3D + Camera3D + 잡기/놓기 + 스케일 물리
  objects/
    grabbable_cube.gd             3D 물리 큐브(RigidBody3D, 스케일 연동 질량 s^3)
    pressure_plate.gd             질량 감지형 압력 발판
    door_gate.gd                  발판 연동 보안 게이트
    exit_trigger.gd               출구 트리거(잠금·크기 조건·엔딩 코어)
  levels/
    level_catalog.gd              본편 12 테스트룸 + 커스텀 JSON 스테이지 통합 카탈로그
    chamber_builder.gd            3D PBR 테스트룸 빌더 + 에디터 프리뷰 + 무결성 검증
  ui/
    ui_theme.gd                   다크 테마 + NanumGothic 한글 폰트
    hud.gd                        동적 크로스헤어·배율/비율 HUD·자막·힌트
    menu.gd                       메인 메뉴·본편/사용자 스테이지 선택·설정·일시정지·클리어·엔딩 화면
    touch_controls.gd             모바일 플레이 가상 스틱·우측 드래그 시점·액션 버튼
    editor_ui.gd                  창작모드 툴바·10칸 핫바·속성 인스펙터·파일/공유 모달·터치 에디터
tests/
  test_runner.gd                  Godot --headless 단위/통합 자동 테스트 (218 checks)
docs/
  legacy-2d/                      v0.1.0~v0.3.0 2D 버전 기록
  release-notes-v1.0.0.md         v1.0.0 릴리스 노트
  release-notes-v1.1.0.md         v1.1.0 릴리스 노트
```

---

## 헤드리스 자동 테스트 및 빌드

```bash
# 리소스 임포트
godot --headless --path . --import

# 단위·통합 자동 테스트 (1건이라도 실패 시 종료 코드 1)
godot --headless --path . -s res://tests/test_runner.gd

# 내장 자체 점검
godot --headless --path . -- --selftest

# Windows EXE / Android Debug APK 익스포트
godot --headless --path . --export-release "Windows Desktop" build/PortalPuzzle.exe
godot --headless --path . --export-debug "Android" build/PortalPuzzle-debug.apk
```

---

## 다운로드 · 라이선스

- [GitHub Releases](https://github.com/seabar18lom-alt/Puzzle-Portal-/releases/latest)에서 `PortalPuzzle-v1.1.0-win64.exe` 또는 `PortalPuzzle-v1.1.0-android-debug.apk`를 다운로드해 바로 실행할 수 있습니다.
- 외부 CC0/OFL 에셋 출처는 [`CREDITS.md`](CREDITS.md)를 참고하세요.
