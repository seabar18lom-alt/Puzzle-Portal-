# CHANGELOG v1.4.0 — 포탈 크기 퍼즐 (Portal Size Puzzle)

**스튜디오(창작) 모드 — 기믹 라이브러리 · 프리셋 · 압력판 무게/고정 포탈 배치 수정**

사용자(김하연)의 2027-12-28 새벽 제보·요청 반영 릴리스입니다. v1.2.3 기능(비스듬한 시선 포탈 평면 클리핑 포함)은 전부 유지됩니다.

> "스튜디오 모드도. 도구들을 최대한 다양하게 모든 기믹들 다. 따로 정리해 두고. 프리셋에다 넣어 가지고. 쓸 수 있게끔 하고."
> "압력판 같은 경우도 무게 설정이 안 되게 돼 있더라고."
> "고정문(고정 포탈)을 설치하니까 바닥으로 누워 있는데?"

## 1. 압력판 무게 설정 버그 — 근본 원인과 수정

**증상**: 스튜디오 속성 패널에서 압력판을 선택하고 `요구/기본 무게(kg)` 칸에 숫자를 쳐도, `속성 적용`을 눌러도 무게가 바뀌지 않고 칸이 예전 값(8)으로 되돌아갔다.

**원인 (헤드리스 재현으로 확정)**:
- `scripts/ui/editor_ui.gd`의 `_bar_btn()`이 모든 버튼을 `focus_mode = FOCUS_NONE`으로 만든다. 그래서 `속성 적용` 버튼을 눌러도 키보드 포커스가 `SpinBox`의 `LineEdit`에서 빠지지 않는다.
- Godot `SpinBox`는 `Enter`(`text_submitted`) 또는 포커스 이탈 때만 입력칸 텍스트를 `value`에 반영한다. `_emit_property_apply()`는 커밋되지 않은 `value`(예: 8.0)를 읽어 그대로 적용했고, 이어지는 재바인딩이 입력칸을 8로 되돌렸다.
- 재현: LineEdit에 `"30"` 입력 → `SpinBox.value`는 8.0 그대로 → 적용 결과 `required_mass = 8.0`. `SpinBox.apply()`를 호출하면 30.0으로 커밋됨을 확인.
- 부수 원인: 좌표·크기 `SpinBox`의 `step = 0.5` 때문에 어떤 속성이든 적용하면 압력판 `pos.y 0.05 → 0.0`, `size.y 0.2 → 0.1`로 깎였다.
- 부수 누락: `latched`(한 번 켜지면 유지되는 래치) 속성이 직렬화(`make_item`·`normalize_doc`·`to_chamber_stage_data`) 경로에 아예 없어 스튜디오에서 만들 수 없었다.

**수정**:
- `_emit_property_apply()` 맨 앞에서 `_commit_all_spins()`가 바뀐 입력칸을 `SpinBox.apply()`로 커밋한다. 바인딩 직후 지연 텍스트 갱신으로 값이 되돌아가지 않도록, 바인딩 시점에 입력칸 텍스트를 현재 값으로 즉시 동기화하고 기록해 둔다.
- `SpinBox` 스텝 0.05 + `custom_arrow_step` 분리(0.25/0.5/1/90), `select_all_on_focus = true`(탭하면 전체 선택 → 바로 덮어쓰기), 적용 후 포커스 해제(모바일 키보드 닫힘).
- 기믹별 속성 행: 압력판 `요구 무게·래치·ID·크기 X/Z`, 큐브 `기본 무게·형태(cube/sphere)·출처(일반/중량/회수 가능)·스케일`, 개폐문 `연결 압력판 ID`, 고정 포탈 `색·배율`, 출구 `최소/최대 배율`, 구조 블록 `포탈 가능·종류(wall/floor/ceiling/platform/glass)`.
- 출구 최소 배율이 최대 배율보다 크면 검증 오류, 유리(glass) 블록을 포탈 가능으로 두면 검증 오류, 큐브 형태/출처·블록 종류 값 검증 추가.

## 2. 고정 포탈이 바닥에 눕는 버그 — 근본 원인과 수정

**원인**: `creative_editor._update_ghost_and_aim()`이 레이캐스트 표면 법선(바닥이면 +Y)을 `_last_ghost_normal`에 그대로 저장 → `place_item()`의 fixed_portal 분기가 `portal_normal`로 전달 → `to_chamber_stage_data()`는 `nrm.y`가 1일 때 재계산하지 않고 통과 → `PortalMathRef.build_portal_basis()`·`_create_fixed_portal_editor_preview()`가 그 법선으로 포탈을 눕혀 그림. `chamber_builder` 미리보기와 고스트(yaw만 회전)도 서로 달랐다.

**수정**: `StageSerializer.resolve_fixed_portal_normal(raw_normal, rot_y)` 단일 규칙.
- 벽 표면 법선(`|y| ≤ 0.85`)은 그대로(기존 규칙).
- 바닥·천장 법선(`|y| > 0.85`)은 누운 포탈이 되지 않도록 `rot_y` 기준의 수직 벽 방향으로 스냅(`Basis(UP, rot_y) * (0,0,1)`).
- 직렬화(`to_chamber_stage_data`) · 배치(`place_item`) · 고스트(`_update_ghost_and_aim` — 고정 포탈 고스트도 해석 법선 방향으로 회전) · 미리보기(`ChamberBuilder`)가 이 규칙을 공유한다. 옛 저장 문서의 누운 `portal_normal`(+Y)도 로드 시 `rot_y` 방향 세로로 바로 선다. `portal_normal` 유지 규칙(벽 법선·배율·색)은 깨지지 않는다.

## 3. 기믹 라이브러리 — 팔레트 10종 → 17종, 카테고리 정리

각 팔레트 항목에 `role`(block·spawn·exit·cube·plate·gate·portal)과 `defaults`를 두어, 같은 role을 쓰는 변형 도구가 추가돼도 검증·변환·배치가 role 하나만 보도록 정리했다.

| 카테고리 | 도구 (type) |
|---|---|
| 구조 (6) | 일반 블록 `wall_block` · 포탈 가능 패널 `portal_panel` · 포탈 금지 패널 `no_portal_panel` · 유리벽 `decor_wall` · **바닥 슬래브 `floor_slab`** · **단차 플랫폼 `platform_block`** |
| 핵심 (2) | 스폰 포인트 `spawn_point` · 출구 게이트 `exit_gate` |
| 기믹 (8) | 일반 큐브 10kg `physics_cube` · **경량 구 0.25kg `light_ball`** · **중량 큐브 50kg `heavy_cube`** · **중량 구 50kg `heavy_ball`** · 압력판 8kg `pressure_plate` · **중량 압력판 45kg `heavy_plate`** · **유지형 압력판 8kg `latch_plate`** · 연동 개폐문 `door_gate` |
| 포탈 (1) | 고정 포탈(색·배율) `fixed_portal` |

- 핫바에 카테고리 탭(구조 · 핵심 · 기믹 · 포탈)을 두고, 숫자키 `1~9, 0`은 현재 카테고리 슬롯(최대 10칸)과 1:1 대응한다. 휠 순환은 17종 전체를 돈다.
- 창작·사용자 스테이지는 `skill_tree.creative_unlock_all = true`라 전체 스킬(포탈 설치·회수·염력·배율 변조)이 이미 해금 상태다.
- PC 개발자 패널(F1) 기믹 탭도 `PALETTE`를 동적으로 읽어 17종을 스폰한다(큐브 role은 무게·형태·출처 그대로).

## 4. 프리셋 (B) — 기믹 세트 12종 · 내 세트 · 스테이지 템플릿 4종

`scripts/editor/preset_library.gd` (신규 `PresetLibrary`) · `CreativeEditor.stamp_preset()` · `EditorUI` 프리셋 모달.

**내장 기믹 세트(프리팹) 12종** — 고스트 위치에 통째로 배치(한 번의 `Ctrl+Z`로 전체 취소):
- 포탈 조합: `포탈 기본 세트 (좌우 패널)` · `배율 퍼즐 2포탈 (파랑 1.0x → 주황 2.0x)` · `축소 2포탈 (파랑 1.0x → 주황 0.5x)` · `출구 게이트 (1.5x 이상만 통과)` · `출구 게이트 (0.72x 이하만 통과)`
- 압력판·개폐문: `압력판 + 개폐문 + 큐브 (8kg)` · `중량 퍼즐 (45kg 판 + 50kg 큐브 + 문)` · `유지형 압력판 + 개폐문 (래치)` · `이중 잠금 (8kg + 45kg → 문 하나)`
- 구조·이동: `낮은 틈 격벽 (0.5x만 통과)` · `계단 3단 (단차 오르기)` · `심연 피트 (4×4 · 깊이 3m)`
- 배치 시 프리셋 안의 `object_id`(p1/g1/c1…)는 문서에 이미 있는 ID와 겹치지 않게 새로 발급되고, 개폐문의 `linked_plates`도 그 세트의 새 압력판 ID로 재매핑된다. 스폰·출구 프리셋은 기존 항목을 교체한다.
- `현재 배치를 내 세트로 저장`: 스폰·출구·기본 스캐폴드(기본 바닥·기본 패널)를 제외한 현재 배치를 `user://custom_presets/<id>.json`으로 저장 → 목록·배치·삭제.

**스테이지 템플릿 4종** (`res://levels/custom/`, 스키마 검증·ChamberBuilder 무결성 통과, 메뉴 [사용자 스테이지] 탭과 프리셋 모달에서 불러오기·Undo 가능):
- `template_01_portal_basics.json` — 템플릿 · 포탈 기초 (유리 벽 너머 포탈 연결)
- `template_02_telekinesis.json` — 템플릿 · 염력 퍼즐 (10kg 큐브 · 8kg 압력판 · 개폐문)
- `template_03_scale_shift.json` — 템플릿 · 배율 변조 (파랑 1.0x → 주황 0.5x 고정 포탈 · 낮은 틈 · 출구 0.72x 이하)
- `template_04_grand_puzzle.json` — 템플릿 · 종합 퍼즐 (50kg 중량 블록 · 45kg 중량 압력판 · 1.0x→2.0x 고정 포탈 · 출구 1.5x 이상)

## 5. 테스트 (v1.2.3 593건 → v1.4.0 단독 673건 → v1.3.0 위로 rebase 후 master 772건)

- 11절 갱신: 팔레트 10종 → 17종(전체 17종 설치 루프, role 기준 Y 배치).
- **신규 27절 (v1.4.0) 73건** — 정상 2 · 예외 3 이상:
  - **정상 1** 압력판 무게 end-to-end: 타이핑만(`45`, Enter 없음) → `속성 적용` → doc 45kg · `PressurePlate.required_mass` 45kg · 패널 재바인딩 45 · 저장→재로드 45 · pos.y 0.05/size.y 0.2 보존 · 래치 토글 → doc·노드 `latched`.
  - **정상 2** 기믹 라이브러리 17종·카테고리 6/2/8/1·핫바 카테고리 전환·슬롯 1~8 라벨·새 도구 6종 role 변환(heavy_cube 50kg 들기 불가, light_ball 0.25kg 구, heavy_plate 45kg, latch_plate true, floor_slab/platform_block kind·portalable).
  - **정상 3** 프리셋: 12종 정의, 같은 프리셋 2회 배치 시 object_id 중복 0·개폐문 1:1 재연결·진단 통과, 배치 1회 Undo 1스텝, 12종 전부 배치+검증, 90° 회전 시 고정 포탈 법선 회전.
  - **정상 4** 내 세트 저장(스폰·출구·스캐폴드 제외 3개)→목록→배치→삭제, 템플릿 4종 검증·무결성·구성·에디터 로드+Undo, 프리셋 모달(기믹 세트 12행·템플릿 5+·닫기).
  - **정상 5 (고정 포탈 재현)** 바닥을 내려다보고 레이캐스트(법선 +Y) → 고스트 해석 법선 수평(+Z) → 배치 `portal_normal.y ≈ 0` → ChamberBuilder·PortalManager 법선 수평 → `build_portal_basis` 윗변 +Y 정렬(세로) → 90° 회전 시 +X → 벽 조준 시 벽 법선 유지 → 옛 누운 문서(+Y, rot 180°) 로드 시 -Z 세로·배율 1.5x 유지 → 미리보기 basis 세로.
  - **예외 1** 숫자 아닌 무게 텍스트 → 이전 45kg 유지·검증 통과. **예외 2** 범위 밖 무게 99999 → 2000kg 상한 클램프. **예외 3** 출구 최소 2.0x > 최대 1.0x → 검증 거부, 정상값 복원 시 재통과. **예외 4** 유리 블록 portalable → 검증 거부. **예외 5** 없는 프리셋 ID(문서 무변경) · 저장할 기믹 없는 스테이지 저장 거부 · 빈 이름 저장 거부.
- 헤드리스: v1.4.0 단독 673 passed → **v1.3.0 위로 rebase 후 772 passed, 0 failed** (v1.2.3 593 + v1.3.0 99 + v1.4.0 80), `SCRIPT ERROR`/`Parse Error` 0건, `--selftest` ALL OK(12개 본편 + 번들 창작).
- **한계**: 헤드리스 환경에는 GPU 렌더·실제 터치 입력이 없어, SpinBox 입력→커밋 경로는 `LineEdit` 포커스·텍스트 조작으로 재현하고 레이아웃은 Rect·모달 상태로 검증했다. 실제 기기 터치 확인은 사용자 기기에서 이뤄진다.

## 변경 파일
- `scripts/editor/stage_serializer.gd` — PALETTE 17종(role/defaults/desc), 카테고리 헬퍼, `resolve_fixed_portal_normal`·`yaw_for_portal_normal`, `latched`·출구 배율·블록 종류·큐브 형태/출처 검증, role 기반 `to_chamber_stage_data`
- `scripts/editor/preset_library.gd` (신규) — 내장 프리팹 12종, 사용자 프리팹 저장/목록/삭제
- `scripts/editor/creative_editor.gd` — role 기반 배치, 고정 포탈 세로 스냅·고스트 회전, `stamp_preset()`, `load_doc(..., keep_undo)`
- `scripts/ui/editor_ui.gd` — SpinBox 커밋 수정·스텝 조정·`select_all_on_focus`, 기믹별 속성 행(래치·형태·출처·출구 배율·블록 종류·포탈 가능), 카테고리 핫바, 프리셋 모달·신호
- `scripts/game.gd` — 스튜디오 배선(프리셋 배치·내 세트 저장·템플릿 로드·삭제), 숫자키 카테고리 슬롯, `B` 프리셋, dev 패널 cube role 스폰, `app_version 1.4.0`
- `scripts/ui/menu.gd`, `scripts/core/crash_reporter.gd`, `scripts/ui/crash_dialog.gd` — 버전 표기
- `levels/custom/template_01_portal_basics.json`, `template_02_telekinesis.json`, `template_03_scale_shift.json`, `template_04_grand_puzzle.json` (신규)
- `project.godot` 1.4.0, `export_presets.cfg` 1.4.0.0(Android version/code 19), `README.md`
- `tests/test_runner.gd` — 11절 갱신 + 27절(v1.4.0) 73건 (v1.3.0의 27절은 그대로 보존) = master 772 checks
- `CHANGELOG_v1.4.0.md`, `docs/release-notes-v1.4.0.md`
