# 🌀 포탈 크기 퍼즐 (Portal Size Puzzle) v1.2.0 — 1인칭 3D + 창작모드

**색 통일 포탈의 크기 비율(`0.5x ~ 2.0x`)**에 따라 통과한 플레이어·사물의 **크기·이동속도·점프력**이 물리적으로 변환되는 **진짜 1인칭 3D 퍼즐 게임**입니다. (무게 `kg`는 포탈 통과 시 불변)

- 엔진: **Godot 4.7.2** (GDScript · 3D `CharacterBody3D` + `Camera3D` + 거리 LOD `SubViewport` 포탈 투과 · GL Compatibility)
- 버전: **v1.2.0** — **진짜 뚫림(호스트 문턱 충돌 예외) · 텔레포트 물리 충실화(속도/각속도 보존·큐브 들고 통과·자연 시선) · Portal 2식 다단계 Bump 배치 보정** + v1.1.2 기능 전체 유지
- 플랫폼: **Windows 64비트 EXE** · **Android APK (디버그 서명)** — GitHub Actions 자동 검증·빌드·릴리스
- 기존 2D/2.5D 사이드뷰 버전(`v0.1.0 ~ v0.3.0`)은 Git 태그 `v0.3.0` 및 [`docs/legacy-2d/`](docs/legacy-2d/README.md)에 보존되어 있습니다.

---

## 핵심 메커니즘

1. **진짜 1인칭 3D 시점 (뷰모델 제거 · 깔끔한 시야)**
   - 손·팔·발사기 3D 뷰모델 없이 중앙 크로스헤어(색상 피드백) + 발사 플래시/반동/사운드로 몰입감을 제공합니다.
   - **v1.1.2**: 포탈은 **하나의 통일된 시안색(#3ec8ff)**이며, 유리·보안 게이트를 제외한 **거의 모든 벽·바닥·천장·플랫폼**에 설치할 수 있습니다. 좌클릭(`E`) 한 번으로 빈 슬롯을 차례로 채우고, 둘 다 차 있으면 더 오래된 포탈이 교체됩니다.
2. **포탈 크기 비율 변환 (`0.5x ~ 2.0x`) & 무게 불변 규칙**
   - 입구 포탈 크기 $s_{\text{in}}$과 출구 포탈 크기 $s_{\text{out}}$의 비율 $r = s_{\text{out}} / s_{\text{in}}$만큼 엔티티 스케일이 변환됩니다.
   - **무게 불변**: 포탈 통과로 커지거나 작아져도 질량(`kg`)은 변하지 않습니다. 경량 색깔 아이템(`0.2~0.4kg`)은 키워도 가벼운 차단판·발판으로 활용할 수 있고, 바위·철제 같은 원래 큰 기물은 줄여도 들기·밀기·회수가 불가하지만 바닥/벽 포탈로 떨어뜨려 이동시킬 수 있습니다.
   - **원래 크기 회수 & 형태별 굴림**: 인벤토리 출처 아이템은 원래 크기로 축소할 때만 회수할 수 있습니다. 투척 시 포탈 통과 후 커진 채 운동 에너지를 유지해 날아가며, 상자(큐브)는 빠르게 정지하고 공(구)은 훨씬 멀리 굴러갑니다.
3. **포탈 GPU 보호 · 7m 거리 LOD · 배율 시야 보정**
   - 재귀 깊이 `1` 제한, `SubViewport` 해상도 기본 `0.5x`(`0.25x/0.5x/1.0x`), 저FPS 자동 폴백 지원.
   - 기본 `7.0m` 밖이거나 시야/벽 뒤일 때는 발광 볼텍스 + `UPDATE_DISABLED`로 GPU 부하를 0으로 줄이고, `7m` 진입 시 `0.4초` 열림 연출과 함께 `SubViewport`를 활성화합니다.
   - 큰 문→작은 문(`0.1x~0.5x`) 통과 시 출구 배율 기준 `near_clip`·최소 이격 거리 보정과 최소 `256px` 뷰포트 해상도를 보장합니다.

---

## 조작 방법

### PC (키보드 + 마우스 Pointer Lock · 설정에서 전체 리바인딩 가능)
| 입력 | 동작 |
|---|---|
| `W / A / S / D` | 1인칭 이동 |
| `Space` / `C` / `Shift` | 점프 / 앉기(천장 막힘 시 기립 보류) / 달리기(홀드·토글 선택) |
| 마우스 좌클릭 / 우클릭 | 통일 포탈 즉시 설치(빈 슬롯 우선, 둘 다 차면 오래된 슬롯 교체) — 큐브를 조준하면 그 바로 밑 바닥에 설치 |
| `E` | 포탈 설치 스킬 (`0.3초` 연출 → 배율 슬라이더 `0.5x~2.0x` + 고스트 프리뷰 → 좌클릭 확정 / 우클릭·`E`·`Esc` 취소) |
| `Q` | **바라보고 있는 포탈 1개만** 안전 회수 (안 보고 누르면 안내 토스트만 표시) |
| `F` | 물체 잡기 / 놓기 / 던지기 (원래 크기 인벤토리 아이템 회수) |
| `Tab` (꾹 누르기) | 조준 기물 정보 + 캐릭터 키 대비 비율 실루엣 막대 |
| `X` | 스킬 트리 열기/닫기 (호버 툴팁 · 단계적 해금) |
| `1 ~ 9` / 마우스 휠 | 인벤토리 퀵슬롯 선택 / 포탈 배율 조절 |
| `R` / `H` / `Esc` | 테스트룸 리셋 / 힌트 토글 / 일시정지 메뉴 |
| `F1` / `F3` / `F5` | PC 개발자 패널(기본 OFF) / 디버그 오버레이 / JSON 핫리로드 |

### 모바일 (터치 환경 자동 감지 · Android 기본 안전 모드)
- **좌측 가상 스틱** 이동 · **우측 영역 드래그** 시점 회전
- **우측 버튼**: 포탈(통일) · 배율 · `Q` 회수(바라보는 포탈만) · `F` 잡기/던지기 · `C` 앉기 토글 · 점프 · `Tab` 정보 · `X` 스킬 트리 · 리셋 · 메뉴
- Android 첫 실행은 안정성을 위해 **안전 모드(`SubViewport OFF`, `MSAA 0`)**로 시작하며 설정 메뉴에서 자유롭게 전환할 수 있습니다.

---

## v1.2.0 진짜 뚫림 · 물리 충실화 · Bump

- **호스트 콜라이더 "진짜 뚫림"(Collision Exception Aperture)**: 연결된 두 포탈이 활성일 때, 문턱(aperture) 안으로 들어온 플레이어·큐브에 그 포탈이 붙은 호스트 벽/바닥 `StaticBody3D`와의 충돌 예외를 겁니다. 벽 포탈은 몸 중심이 평면 안쪽 6cm 이상 들어간 뒤 텔레포트하고, 바닥 포탈 위 큐브는 실제로 아래로 낙하한 뒤 빠져나옵니다.
- **예외 안전 복구**: `Q` 회수 · 포탈 교체 · 연결 비활성 · `clear_all`/리셋 · 문턱 밖 이탈 · 텔레포트 직후에 충돌 예외를 100% 복구합니다. 예외가 열린 채 맵 밖(아래)으로 이탈하면 직전 안전 위치로 복구합니다.
- **텔레포트 물리 충실화**: 출구 최소 속도 `2.4 m/s` 강제 가산을 제거해 속도 크기를 그대로 보존(정지→정지, 0.1m/s→0.1m/s, 낙하 16m/s→벽 수평 16m/s). 큐브 `angular_velocity`도 포탈 회전 행렬로 변환합니다.
- **자연스러운 시선 복구**: 수직 시선을 수평으로 꺾던 보정과 ±40° 롤 임펄스를 제거하고 ±89° 짐벌 한도만 두어 벽↔바닥 통과 시 월드 UP으로 자연스럽게 Re-upright 됩니다.
- **큐브 들고 포탈 통과**: `held=true` 큐브도 문턱 충돌 예외를 받아 벽에 막히지 않고 함께 통과하며, 출구의 새 `hold_point`로 이동하고 비율만큼 크기가 변합니다(무게 불변 유지).
- **Portal 2식 다단계 Bump 배치**: 모서리·다른 포탈 인접 조준 시 경계 여유(4cm) 클램프 + 기존 포탈 밀어내기를 최대 6회 반복합니다. 최대 변위 `√((w²+h²)/2)×0.9`를 넘으면 정상 거부합니다. 고스트/HUD에 "밀려 붙음"을 표시합니다.
- **유지된 v1.1.2 사양**: 대부분의 벽·바닥·플랫폼 `portalable`, 유리·보안 게이트 차단/유리 투과 조준, 무거운 큐브 밑 바닥 스냅, 통일 시안색 `#3ec8ff`, HUD `포탈 0/2 · 1/2 · 2/2`, 조준 `Q` 1개 회수, `F1`/`Tab`/`X`, 크래시 로거, 7m LOD.

---

## v1.1.2 플레이 피드백 수정

- **기본 포탈 가능 표면**: 일반 벽·바닥·천장·플랫폼은 모두 `portalable = true`. 차단면은 유리(스테이지 2·10)와 보안 게이트(문)뿐이며, 유리는 투과해서 그 너머 벽을 조준할 수 있습니다.
- **무거운 큐브 밑 바닥 설치**: 큐브를 조준하면 레이가 그 아래 지지 표면으로 스냅되어 큐브 바로 밑 중앙에 포탈이 놓입니다. 포탈이 큐브 밑에 새로 생겨도 매 물리 프레임 겹침을 다시 확인하므로 놓인 큐브가 바로 빨려 들어갑니다.
- **바닥 포탈 진입**: 진입 판정을 몸 중심이 아닌 발밑(바닥 포탈)·머리끝(천장 포탈) 기준으로 바꿔, 바닥 포탈 위에 서 있거나 걸어 들어가면 바로 텔레포트됩니다. 출구가 바닥/천장일 때도 그 평면에 맞게 배치하고, 출구 포탈은 물체가 트리거 밖으로 빠져나갈 때까지 재진입을 잠급니다.
- **색 통일 & 통합 설치**: 파랑/주황 두 색을 없애고 모든 포탈·고스트·크로스헤어·UI를 시안색 하나로 통일했습니다. 내부 슬롯(A/B)은 연결 계산용으로만 사용하고, HUD 상단에 활성 포탈 수 `포탈 0/2 · 1/2 · 2/2`를 표시합니다.
- **조준 Q 회수**: `Q`는 시선이 닿은 포탈 1개만 삭제합니다. 아무 포탈도 보지 않고 누르면 아무것도 지우지 않고 "해제할 포탈을 바라보고 Q를 누르세요" 안내를 띄웁니다.

---

## 자동 크래시 로거 & 복구 팝업 (v1.1.1)

- `CrashReporter` Autoload가 매 실행 시 `user://crash_logs/running.lock`을 생성하고 주요 단계 브레드크럼을 `user://crash_logs/session.log`에 즉시 flush합니다.
- 정상 종료 시 `running.lock`이 삭제되며, 비정상 종료가 감지되면 다음 실행 시 `last_crash.txt`를 생성하고 **[로그 클립보드 복사]** · **[GitHub 이슈 작성 열기(토큰 불필요)]** · **[안전 모드로 시작]** 팝업을 자동으로 표시합니다.
- 일시정지 및 설정 메뉴에서도 언제든 **[오류 로그 보기·복사]**를 열 수 있습니다.

---

## 마인크레프트식 1인칭 창작모드 & 12개 본편 테스트룸

- **본편 12개 3D 테스트룸**: 1막 각성(`1-1 ~ 1-4`) → 2막 비율의 지배(`2-1 ~ 2-4`) → 3막 청출어람(`3-1 ~ 3-4`)
- **창작모드**: 메인 메뉴 → **[창작모드]** · `WASD` + `Space`/`Shift` 자유 비행 · `1.0m`/`0.5m` 그리드 스냅 · 전체 기믹 10종 팔레트 · `Ctrl+Z`/`Ctrl+Y` Undo/Redo · `P` 즉시 테스트 플레이 · `schema_version: 1` JSON(`inventory` 하위 호환) 저장/공유 · `res://levels/custom/` 자동 로드

---

## 프로젝트 구조

```text
project.godot / main.tscn / export_presets.cfg
levels/custom/                    번들 확장 JSON 스테이지 (LevelCatalog 자동 로드)
scripts/
  game.gd                         메인 상태 기계, 입력(E/Q/F/C/Shift/Tab/X · F1/F3/F5), 기록
  audio.gd                        프로시저럴 효과음(SFX) + 앰비언트 배경음(BGM)
  core/
    crash_reporter.gd             자동 크래시 로거 Autoload (running.lock · 브레드크럼 · 이슈 URL)
    game_settings.gd              확장 설정(FOV/감마/감도/그래픽 프리셋/리바인딩/Android 안전 기본값)
    skill_tree.gd                 단계적 해금 스킬 트리 데이터 및 툴팁
    player_inventory.gd           9칸 퀵슬롯 경량 아이템 인벤토리
    story_dialogue.gd             12개 테스트룸 한국어 대사 및 청출어람 엔딩
  editor/
    stage_serializer.gd           JSON v1 직렬화·엄격 검증·inventory 하위 호환
    custom_stage_store.gd         user://custom_stages/ 및 res://levels/custom/ CRUD
    creative_editor.gd            1인칭 Noclip 비행 에디터·그리드 스냅·Undo/Redo
  portal/
    portal_math.gd                3D 포탈 기저·무게 불변 스케일·재귀 1·배율 시야 near_clip·다단계 Bump 수학
    portal_node.gd                7m 거리 LOD SubViewport + 문턱 충돌 예외 + 발광 볼텍스 폴백 + 안전 회수
    portal_manager.gd             통일 포탈 관리·Bump 배치·조준 Q 회수·고스트 프리뷰·저FPS 자동 폴백
  player/
    player_controller.gd          1인칭 CharacterBody3D (뷰모델 제거·앉기/달리기·잡기/던지기·노클립/무적)
  objects/
    grabbable_cube.gd             무게 불변 물리 오브젝트(인벤토리 아이템/큰 기물 · 큐브 vs 구 굴림)
    pressure_plate.gd / door_gate.gd / exit_trigger.gd
  levels/
    level_catalog.gd / chamber_builder.gd
  ui/
    ui_theme.gd / hud.gd / menu.gd / touch_controls.gd / editor_ui.gd
    crash_dialog.gd / debug_overlay.gd / dev_panel.gd
tests/
  test_runner.gd                  Godot --headless 단위/통합 자동 테스트 (424 checks)
docs/
  legacy-2d/                      v0.1.0~v0.3.0 2D 버전 기록
  release-notes-v1.0.0.md / v1.1.0.md / v1.1.1.md / v1.1.2.md / v1.2.0.md
```

---

## 헤드리스 자동 테스트 및 빌드

```bash
godot --headless --path . --import
godot --headless --path . -s res://tests/test_runner.gd
godot --headless --path . -- --selftest
godot --headless --path . --export-release "Windows Desktop" build/PortalPuzzle.exe
godot --headless --path . --export-debug "Android" build/PortalPuzzle-debug.apk
```

---

## 다운로드 · 라이선스

- [GitHub Releases](https://github.com/seabar18lom-alt/Puzzle-Portal-/releases/latest)에서 `PortalPuzzle-v1.2.0-win64.exe` 또는 `PortalPuzzle-v1.2.0-android-debug.apk`를 다운로드해 바로 실행할 수 있습니다.
- 외부 CC0/OFL 에셋 출처는 [`CREDITS.md`](CREDITS.md)를 참고하세요.
