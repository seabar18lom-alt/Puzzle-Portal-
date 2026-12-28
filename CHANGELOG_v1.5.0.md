# CHANGELOG v1.5.0 — 포탈 크기 퍼즐 (Portal Size Puzzle)

**창작 빈 블록 초원 · 1m 블록 쌓기/드래그 · 홀드 충전 투척 · 앉아서 작은 포탈 통과 · 큐브 위 이동 수정**

사용자(김하연)의 2026-12-28 저녁 음성 통화 피드백을 반영한 릴리스입니다. v1.4.0 스튜디오 모드(기믹 18종 팔레트·프리셋·템플릿), v1.3.0 비주얼 패스, v1.2.x 기능은 전부 유지됩니다.

> "창작 모드에서 포탈 벽이 왜 있는 거야? 그냥 블록에다가 다 해 줘, 그냥."
> "테스트 이거. 화면을 왜 출구랑 뭐랑 먼저 나와 있는 거야? 이거 좀 없애 봐." / "이거 뭐 지우지도 못하고 씨." / "스폰 포인트는 왜 마음대로 여기 있는데?"
> "일단은 물건을 잡고 던질 때 클릭 눌러서 던지는 거를 한 번에 팍 날아가는 거 말고도, 길게 누르면 더 멀리 날아가게끔."
> "포탈 작은 거 들어갈 때 C로 앉으면 들어갈 수 있어야 되는 것도 해야 될 것 같아."
> "기물 들고, 기물을 바닥에다가 해 갖고 올라타고 이제 움직이니까 지금 타고 날아다니거든."

## 1. 창작 기본 스타터 = 빈 블록 초원 (포탈 패널·스폰·출구 기본 배치 제거)

**증상/불만**: 창작(스튜디오) 모드를 열면 기본 포탈 패널 2장(`item_panel_l`·`item_panel_r`)이 좌우에 떠 있고, 기본 출구(`item_exit`)·스폰(`item_spawn`)이 시작 시야 정면에 보이며, 단일 인스턴스 규칙 때문에 지우기도 막혀 있었다.

**수정**:
- `StageSerializer.make_default_stage()`는 이제 **포탈 가능한 1m 타일 블록 초원 바닥 1개**(`item_floor_base`, 24×1×24, `kind=floor`, `portalable=true`)만 만든다. 포탈 패널·스폰·출구는 기본 배치하지 않는다.
- 창작 모드를 열면 **빈 블록 초원만** 보인다(기본 선택 도구는 1m 포탈 가능 블록).
- **출구·스폰·바닥 모두 자유롭게 추가·삭제·이동** 가능하다. 팔레트 `[핵심]`에서 스폰 포인트·출구 게이트를 배치하면 되고, 삭제해도 막히지 않는다.
- 스폰·출구 미배치는 오류가 아니라 **경고(안내)**다(`validate_stage_dict`의 `warnings`):
  - 에디터 상단: `⚠ 출구 미배치 — 클리어 판정 없음 · 스폰 미배치 — 기본 시작 위치 사용 (팔레트 [핵심])`
  - 출구가 없으면 `to_chamber_stage_data()`의 `has_exit=false` → `ChamberBuilder`가 **ExitTrigger를 만들지 않아 클리어 판정이 없다**. 테스트 플레이·저장은 막지 않고 토스트로 `출구 미배치 — 클리어 판정 없음 · 팔레트 [핵심]에서 출구를 추가하세요`만 보여 준다.
  - 스폰이 없으면 기본 시작 위치 `(0, 0.05, 5.0)`에서 시작하고 `스폰 미배치 — 기본 시작 위치 사용` 안내를 보여 준다. 스폰 미리보기 캡슐도 실제 배치했을 때만 표시한다.
- **하위 호환**: 옛 사용자 틀 JSON이 삭제된 기본 패널 `item_panel_l`/`item_panel_r`(type `portal_panel`)이나 옛 `wall_block`(portalable=false)을 참조해도 그대로 불러오기·검증·플레이가 된다. `PresetLibrary.SCAFFOLD_UIDS`도 옛 스캐폴드 uid를 계속 제외한다.

## 2. 마인크래프트식 1m 블록 쌓기 · 드래그 채우기/지우기

- **팔레트 정리 (17종 → 18종, 구조 6 → 7)**:
  - `wall_block` → **포탈 가능 블록 (1m 타일)** — `portalable=true`, 1×1×1, 기본 선택 도구.
  - `carbon_block`(신규) → **검은 카본 블록 (1m · 포탈 불가)** — `portalable=false`.
- **면 맞춤 격자 배치**: 1m 블록 도구는 조준한 면에 딱 붙는 1m 칸(칸 경계 정수, 중심 0.5·1.5·…)에 고스트가 붙는다(`grid_cell_center_for_face`). 바닥을 조준하면 y=0.5, 옆면을 조준하면 옆 칸(x±1), 윗면을 조준하면 위 칸(y+1)에 쌓인다.
- **중복 설치 금지**: 이미 블록/구조물이 겹치는 칸은 고스트가 빨갛게 표시되고 설치를 거절한다(`is_grid_cell_occupied`).
- **드래그 채우기/지우기**: 좌클릭을 누른 채 조준을 옮기면 1m 블록이 지나간 칸마다 이어 쌓이고, 우클릭을 누른 채 옮기면 조준한 블록이 연달아 지워진다. 한 드래그 스트로크 전체가 **Undo 1스텝**으로 묶인다. 우클릭 한 번에는 뒤쪽 블록이 연쇄 삭제되지 않는다(실제로 조준이 움직였을 때만 다음 칸 삭제). 모바일 터치의 `설치`/`삭제` 버튼도 누르고 조준을 옮기면 같은 드래그 동작이 된다.

## 3. 홀드 충전식 투척 (1.0x → 1.8x)

- 물체를 잡(F)고 **좌클릭(PC) 또는 `던짐` 버튼(터치)을 누르고 있으면** 충전이 쌓이고(0~100%, **0.9초** 상한), 떼는 순간 충전한 만큼 세게 날아간다.
  - 짧게 클릭: 기존과 동일한 기본 투척 **1.0x** (12.5 m/s + 위로 2.2 m/s).
  - 가득 충전: 초기 속도 **1.8x** (같은 방향·각도로 더 멀리). 0.45초 = 50% → 1.4x.
- **시각 표시(과하지 않게)**: 충전 중에만 크로스헤어 오른쪽 아래 90° 작은 호와 `던지기 충전 65% · 속도 ×1.52` 문구. 손을 떼면 꺼진다.
- 충전 중 놓기(F)·기물 상실·화면 잠금/일시정지 시 충전 상태가 안전하게 해제된다. 충전하지 않은 빈손 입력과 기존 포탈 설치·집기 동작에는 영향이 없다.

## 4. C 앉기로 작은 포탈 통과 — 진입 허용 = 포탈 높이 ≥ 지금 자세의 키

- **규칙 하나**: `can_entity_fit_portal(entity_scale, portal_scale, tolerance, stance_height_mult)`
  - 현재 자세 높이 배율: 선 자세 `1.0`(1.0x 플레이어 키 1.8m), 앉은 자세 `0.58`(앉은 키 1.044m).
  - `entity_scale × stance_height_mult ≤ portal_scale × 1.22` — 즉 **포탈 높이 ≥ 지금 자세의 키**일 때만 문턱이 열리고 텔레포트한다.
- 그래서:
  - 1.0x 플레이어 + 0.5x 포탈(높이 1.125m): **선 자세 거절**, **C로 앉으면(1.044m) 통과**.
  - 0.25x 포탈(0.563m)처럼 **앉은 키보다도 작은 포탈은 앉아 있어도 거절**.
  - 1.0x 포탈은 선 자세로 그대로 통과, 0.5x로 작아진 플레이어가 0.5x 포탈을 서서 통과하는 것도 그대로 허용("무조건 앉기" 제한 없음).
- **HUD 안내**: 선 자세로 작은 포탈에 막히면 토스트 `포탈이 작아 못 들어감 — 앉아서 들어가기: C`와 조준 문구 `포탈이 작음 — 앉아서 들어가기: C`. 앉아도 못 들어가는 포탈은 `포탈이 너무 작아 통과 불가 (앉아도 못 들어감)`.
- `get_portal_state()`가 `stance_height_mult`·`crouching`을 보고하고, 문턱 열림(`_should_open_aperture`)·진입(`_check_and_teleport`)·텔레포트(`teleport_body_now`)가 모두 같은 자세 기준을 쓴다. C 앉기 시 콜리전 캡슐 높이·눈높이·현재 키가 함께 줄어든다.

## 5. 든 기물을 발밑에 깔고 올라서면 자동 내려놓기 (타고 날아다니는 버그 수정)

**원인**: 물체를 든 채(F) 시선을 아래로 내려 기물을 발밑에 두고 그 위에 올라서면, 든 기물은 `hold_point`를 따라가는 속도(`diff × 12`)로 계속 끌려다녀 플레이어를 태우고 들어 올렸다.

**수정**:
- `_update_held_cube()`·`_update_throw_charge()`에서 **플레이어 발이 든 기물 윗면 근처 + 수평 거리 안**이면(=`is_standing_on_cube`) 자동으로 `drop_held_cube()` — 잡기가 풀려 바닥에 놓인 기물이 된다.
- **올라서 있는 동안 잡기/던지기/회수 입력이 그 기물로 향하지 않는다**: `toggle_grab()`·`begin_throw_charge()`·`throw_held_cube()`·`try_recover_aimed_or_held()`가 발밑 기물을 거절하고 안내(`발밑에 깔고 선 기물은 잡을 수 없습니다 — 내려서서 잡으세요`).
- 이동해도 큐브는 바닥에 그대로 있고 플레이어만 그 위를 걷거나 내려온다(고도 상승 없음).

## 6. 테스트 (v1.4.0 772건 → v1.5.0 866건)

- 헤드리스: **866 passed, 0 failed**, `SCRIPT ERROR`/`Parse Error` 0건, `--selftest` ALL OK(12개 본편 + 번들 창작).
- **신규 28절 93건** — 정상 6 · 예외/회귀 다수:
  - **정상 1** 기본 스타터: 1개(포탈 가능 24×1×24 바닥뿐)·패널/스폰/출구 없음·검증 경고 2건·`has_exit/has_spawn=false`·에디터 빈 초원·ExitTrigger 없음·테스트 플레이 안내·출구 자리 서 있어도 클리어 없음·기본 시작 위치.
  - **예외 1** 출구/스폰/기본 바닥 추가·삭제·Undo 자유, 출구 추가 시에만 ExitTrigger 생성.
  - **정상 2** 1m 블록 쌓기: 공중 격자 스냅·바닥(y=0.5)·옆면(x+1)·윗면(y+1) 면 맞춤·중복 칸 거절·카본 블록 포탈 불가(표면 미추가).
  - **정상 3 / 예외 2** 드래그 채우기(2칸)·드래그 지우기(3칸, aim 미이동 시 연쇄 없음)·Undo 1스텝 복원·범위 밖 블록 검증 거부.
  - **정상 4 / 예외 3** 충전 투척: 짧게 1.0x·0.45초 1.4x·상한 1.8x(5초 눌러도 1.0 유지)·HUD 호/문구·터치 탭/홀드·빈손 false·충전 중 놓기 시 해제.
  - **정상 5 / 회귀** 앉은 자세 포탈 통과: 선 거절(토스트·조준 문구 `앉아서 들어가기: C`) → 앉아서 0.5x 포탈 문턱 열림·텔레포트·배율 유지, 앉은 키보다 작은 0.25x 포탈 거절, 1.0x 포탈 선 통과, 0.5x 플레이어 선 통과.
  - **정상 6 / 예외** 큐브 위 이동: 올라선 큐브 잡기 거절, 든 채 올라서면 자동 내려놓기, 이동 후 큐브 y·수평 변화 없음·플레이어 고도 상승 없음, 올라선 채 던지기 시도 거절.
- 기존 11·13·27절은 v1.5.0 사양(팔레트 18종·경고 검증·기본 출구 없음)에 맞게 갱신해 전원 통과.
- **한계**: 헤드리스 환경에는 GPU 렌더·실제 터치가 없어 드래그/충전 입력은 에디터·플레이어 API와 신호로 재현 검증했다. 실제 기기 터치 감각은 사용자 기기에서 확인된다.

## 변경 파일
- `scripts/editor/stage_serializer.gd` — 팔레트 18종(`wall_block` 1m 포탈 가능 타일 · `carbon_block` 신규), `grid_block`·`grid_cell_center_for_face/point`·`is_grid_cell_occupied`, `make_default_stage` 빈 초원(바닥 1개), `validate_stage_dict` warnings, `to_chamber_stage_data` `has_spawn/has_exit`
- `scripts/editor/creative_editor.gd` — 1m 블록 면 맞춤 고스트/겹침 빨간 고스트/중복 거절, 드래그 스트로크(`begin_drag_stroke`·`drag_step`·`end_drag_stroke`, Undo 1스텝)
- `scripts/levels/chamber_builder.gd` — `has_exit=false`면 ExitTrigger 미생성, `has_spawn=false`면 스폰 미리보기 미생성, `validate_integrity` 조정
- `scripts/ui/editor_ui.gd` — 상단 경고 안내(출구·스폰 미배치), 조작 힌트, 터치 설치/삭제 홀드 드래그 신호
- `scripts/player/player_controller.gd` — 홀드 충전 투척(`begin_throw_charge`·`release_throw_charge`·`throw_charge_ratio`·`throw_speed_multiplier`), `is_standing_on_cube` 자동 내려놓기·잡기/던지기/회수 거절, `get_portal_state` 자세 높이
- `scripts/portal/portal_math.gd` — `PORTAL_FIT_TOLERANCE`, `can_entity_fit_portal(..., stance_height_mult)`
- `scripts/portal/portal_node.gd` — 문턱·진입·텔레포트 판정에 현재 자세 높이 적용
- `scripts/game.gd` — 에디터 드래그 입력, 테스트 플레이 출구/스폰 미배치 안내, 던지기 충전 입력·HUD 갱신, `_on_entity_blocked` 앉아서 들어가기 C 안내, 버전 1.5.0
- `scripts/ui/hud.gd` — 크로스헤어 던지기 충전 호 + 문구, 조작 힌트
- `scripts/ui/touch_controls.gd` — `던짐` 버튼 홀드 충전 신호
- `scripts/ui/menu.gd`, `scripts/core/crash_reporter.gd`, `scripts/ui/crash_dialog.gd` — 버전 표기
- `scripts/editor/preset_library.gd` — 스캐폴드 주석(옛 panel uid 하위 호환 유지)
- `project.godot` 1.5.0, `export_presets.cfg` 1.5.0.0(Android code 20), `README.md`
- `tests/test_runner.gd` — 11·13·27절 갱신 + 28절(v1.5.0) 93건 = 866 checks
- `CHANGELOG_v1.5.0.md`, `docs/release-notes-v1.5.0.md`
