# CHANGELOG v1.2.2 — 포탈 크기 퍼즐 (Portal Size Puzzle)

사용자(김하연)의 통화 지시(2026-12-28 03:02, 스크린샷 동봉) 반영 릴리스. (v1.1.2·v1.2.0·v1.2.1 사양 전부 유지)

사용자 원문:
- "유물들, 이거 포탈이랑 기물들에 관한 사이즈랑 무게 정보, 이거 잘못됐어."
- "탭을 눌러야만 보여야 해."
- "설치 다 했는 것도 문제고, 탭을 눌러야만 떠야 되고, 블록이 굴러가니까 글자도 같이 굴러가."
- "포탈 너머에 보면 카메라 삼각대 같은 게 보인다… 다 해결해 줘."

## 1. 월드 상시 라벨 제거 — 정보는 Tab(꾹 누르기) 조준 패널에서만

- **기물 라벨 제거**: `scripts/objects/grabbable_cube.gd`의 `CubeInfoLabel`(Label3D, `이름 · 배율 · 무게`)을 완전히 제거했습니다. 이 노드는 `RigidBody3D`의 자식이라 블록이 구르면 글자도 같이 굴러갔던 것이 근본 원인입니다. 이제 기물에는 붙는 글자가 없습니다.
- **포탈 배지 제거**: `scripts/portal/portal_node.gd`의 `ScaleBadge`(Label3D, `1.25x`)를 완전히 제거했습니다. 포탈 위에 배율이 상시 떠 있지 않습니다.
- **압력 발판**: 상시 라벨은 게임 상태(`활성` / `감지 중` / `대기`)만 표시합니다. 무게 숫자(`N / N kg`)는 상시 표시하지 않고 Tab 조준 정보에서 보여 줍니다. (기존 `%.0f` 반올림은 0.25kg 블록이 올라가도 `0 / 8 kg`로 보이는 표기 오류였습니다.)
- **출구 안내**: 기존 `출구 (조건)` 안내 라벨은 게임 상태 피드백이므로 유지했습니다.

## 2. Tab(꾹 누르기) 조준 정보 통합 — 기물·포탈·압력 발판·출구

- `scripts/ui/hud.gd`의 `show_inspect_info`를 확장해 조준 대상 종류별로 다른 정보를 정확히 보여 줍니다.
  - **기물(object)**: 이름·형태, 현재 배율(원래 배율), 무게 kg(크기 변해도 불변), 한 변/지름 m, 캐릭터 키 대비 %, 회수 가능 여부. 이 경우에만 실루엣 비율 막대를 표시합니다.
  - **포탈(portal)**: 종류(푸른/주황), 배율(기본 1.00x = 1.45m × 2.25m), 실제 크기 가로×세로 m, 상태(연결됨 · 짝 포탈 배율 / 짝 포탈 없음), 짝 대비 통과 배율(현재 몸집 → 통과 후 몸집). 실루엣 막대는 숨깁니다.
  - **압력 발판(plate)**: 요구 무게, 현재 무게(0.25 kg처럼 1kg 미만 소수 유지), 상태(활성/대기), 래치 여부. 실루엣 막대 숨김.
  - **출구(exit)**: 잠금 상태, 필요 몸집 범위(예: `0.72x 이하`), 현재 몸집의 통과 가능 여부. 실루엣 막대 숨김.
- `scripts/game.gd`의 `_get_aimed_inspect_info`가 기물(레이어 4 레이캐스트)뿐 아니라 **포탈 개구부 평면 교차**, **발판 베이스(PlateBase) 부모 판별**, **출구 판정 박스 교차**로 조준 대상을 찾습니다. 유리는 통과해 그 뒤 표면을 봅니다.
- Tab을 떼면 기존처럼 패널이 바로 닫힙니다. Tab을 누르지 않으면 패널은 뜨지 않습니다.
- `scripts/ui/hud.gd` 무게 표기 헬퍼 `format_mass_kg`(정수는 `8 kg`, 소수는 `0.25 kg`)와 몸집 범위 문구 `scale_range_text` 추가.

## 3. 정보 숫자 정합 — 공식과 표시를 테스트로 고정

- **기물 크기** = `BASE_CUBE_SIZE(0.85m) × cube_scale`. 예: 0.35x → 0.2975m → 표시 `0.30m`, 2.0x → 1.70m. 구(공)은 `한 변` 대신 `지름`으로 표기합니다.
- **기물 무게** = `base_mass` (무게 불변 규칙). 0.35x든 2.0x든 0.25kg. 표시와 실제 `mass`가 같음을 테스트로 고정.
- **포탈 크기** = `BASE_PORTAL_WIDTH(1.45m) × scale` × `BASE_PORTAL_HEIGHT(2.25m) × scale`. 1.25x → 1.8125m × 2.8125m(표시 `1.81m × 2.81m`), 0.5x → 0.725m × 1.125m. 포탈 표면 쿼드 크기와 정보 크기가 일치함을 검증.
- **짝 대비 통과 배율** = `짝 포탈 배율 / 이 포탈 배율` (기존 상단 비율 `A→B`와 같은 공식). 1.25x → 0.5x 통과는 ×0.40, 0.5x → 1.25x 통과는 ×2.50.
- **회수 문구 정정**: 일반 기물(world_prop)을 "원래 큰 기물"로 잘못 안내하던 문구를 구분했습니다 — `heavy_prop`은 "무거운 대형 기물 — 들기·밀기 불가", 그 외는 "일반 기물 — 인벤토리 아이템 아님".
- **발판 무게 표기 정밀화**: 1kg 미만은 소수 둘째 자리까지 표시해 0.25kg가 0으로 반올림되지 않습니다.

## 4. HDRI 배경 노출(카메라 삼각대) 수정 — 배경은 항상 단색

- **원인**: `scripts/game.gd`의 `_build_environment()`가 PC에서 `res://assets/env/studio_small_08_1k.hdr`(Poly Haven 스튜디오 실내 HDRI — 카메라 삼각대·조명 장비가 찍힌 사진)을 불러 `env.background_mode = Environment.BG_SKY`로 **배경 하늘로 그대로 노출**했습니다. 방 틈·포탈 너머로 이 HDRI 배경이 보여 삼각대로 보였습니다. `portal_node.gd`의 `_build_portal_environment()`는 세계 환경을 복제하므로 같은 문제를 물려받았습니다.
- **수정**:
  - `game.gd`에 `_make_environment(is_mobile, allow_hdri)` 분리. HDRI는 **환경광·반사에만** 사용합니다: `ambient_light_source = AMBIENT_SOURCE_SKY`, `ambient_light_sky_contribution = 0.6`, `reflected_light_source = REFLECTION_SOURCE_SKY`, `sky.radiance_size = RADIANCE_SIZE_256`.
  - `background_mode`는 항상 `Environment.BG_COLOR`, `background_color`는 `Color(0.03, 0.05, 0.09)` 유지 — HDRI를 불러온 뒤에도 BG_SKY로 바꾸지 않습니다.
  - 모바일·헤드리스·HDRI 미사용 분기도 같은 배경색·경로를 사용합니다(PC·모바일·기본 환경 배경색 동일 테스트).
  - `portal_node.gd`의 `_build_portal_environment()`는 복제한 뒤 `BG_COLOR` + 동일 배경색을 명시적으로 강제합니다. `apply_portal_environment_to_camera()`로 분리해 SubViewport 포탈 카메라(`_portal_cam`) 환경 적용 경로를 검증 가능하게 했습니다.

## 5. 테스트 (v1.2.1 505건 → v1.2.2 565건, +60)

- `tests/test_runner.gd` 24절(v1.2.2) 신설:
  - **24-1 월드 상시 라벨 제거**: 기물 `CubeInfoLabel` 없음·Label3D 0개, 포탈 `ScaleBadge` 없음, 발판 라벨 상태만(kg 없음), 0.25kg 블록 올렸을 때 `감지 중` 표시.
  - **24-2 Tab 조준 정보**: Tab 전 패널 숨김, 빈 벽 안내, 기물 조준 시 이름·0.35x·0.25 kg·0.30m·실루엣 바, 포탈 조준 시 푸른 포탈·1.25x·1.81m × 2.81m·×0.40·실루엣 숨김, 짝 없음 상태, 발판 조준(요구 8 kg·현재 0 kg), 출구 조준(0.72x 이하·미달/초과), Tab 떼면 닫힘.
  - **24-3 숫자 정합**: 포탈 6개 배율 치수 공식, 1.25x/0.5x 정보·통과 배율·쿼드 크기 일치, HUD 문구, 기물 0.2975m·0.25kg 불변·2.0x 1.70m·회수 불가, 무게 표기 정밀도, 발판 현재 무게 0.25kg, 출구 조건 문구.
  - **24-4 배경**: 월드 환경 BG_COLOR(≠BG_SKY), PC HDRI 환경의 sky·앰비언트·반사·radiance·BG_COLOR, 모바일·HDRI 미사용 분기, 포탈 `_portal_cam.environment` BG_COLOR, 세계 환경이 BG_SKY여도 포탈 환경은 BG_COLOR 강제.
- 기존 v1.2.1 라벨 참조 테스트 2건(색 통일·레이어 2)을 라벨 제거 후 사양(배지 없음·테두리/표면/뒷판 레이어 2)으로 조정.

## 변경 파일
- `scripts/objects/grabbable_cube.gd` — CubeInfoLabel 제거, `get_inspect_info`에 info_type·치수·base_mass·can_push 추가
- `scripts/portal/portal_node.gd` — ScaleBadge 제거, `get_inspect_info`·`ray_hit_distance`·`apply_portal_environment_to_camera` 추가, 포탈 환경 BG_COLOR 강제, 헤드리스 테스트 허용 플래그
- `scripts/objects/pressure_plate.gd` — 라벨 상태만(활성/감지 중/대기), `get_inspect_info` 추가
- `scripts/objects/exit_trigger.gd` — `ray_hit_distance`·`get_inspect_info` 추가
- `scripts/game.gd` — `_make_environment` 분리(HDRI는 빛·반사만, 배경 BG_COLOR), `_get_aimed_inspect_info` 확장, `show_inspect_info`에 플레이어 배율 전달, `app_version` 1.2.2
- `scripts/ui/hud.gd` — 조준 정보 패널 종류별 표시(포탈/발판/출구/기물), 실루엣 바 규칙, `format_mass_kg`·`scale_range_text`
- `scripts/core/game_settings.gd` — 조준 정보 키 설명 문구
- 버전: `project.godot` 1.2.2, `export_presets.cfg` 1.2.2.0(Android version/code 16), `scripts/core/crash_reporter.gd` APP_VERSION, `scripts/ui/crash_dialog.gd`, `scripts/ui/menu.gd`, `README.md`
- `tests/test_runner.gd` — v1.2.2 24절 신규 + 기존 라벨 테스트 2건 조정 = **565 checks**
- `CHANGELOG_v1.2.2.md`, `docs/release-notes-v1.2.2.md`

## 검증
- 헤드리스: `565 passed, 0 failed`, `SCRIPT ERROR:`/`Parse Error:`/`SHADER ERROR` 0건, `--selftest` ALL OK(12개 본편 + 번들 창작)
- GitHub Actions 빌드로 Windows EXE + Android APK Release 자산 게시 후 크기·SHA-256 검증
- 참고(한계): 헤드리스 환경은 실제 GPU 렌더가 없어 HDRI 배경이 사라진 최종 화면을 눈으로 확인할 수 없다. 환경 설정값·BG_COLOR 강제·포탈 카메라 환경 경로를 수치/구조 테스트로 검증했고, 실제 화면 확인은 사용자 기기에서 이뤄진다.
