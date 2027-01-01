# CHANGELOG v1.6.0 — 포탈 크기 퍼즐 (Portal Size Puzzle)

**모바일 터치 조작감(screen_relative 시점 · DYNAMIC+FOLLOWING 스틱) · 포탈 출구 평면 기물 클립 · 포탈 카메라 레이어 일반화**

2026-12-30 Godot 4 선행 사례 분석(`피클→제미나이 Godot4-포탈 렌더링·모바일-조작감-분석`)에서 나온 3개 개선안을 사용자가 2027-01-02 "셋다해"로 승인해 반영한 릴리스입니다. v1.5.0(창작 빈 블록 초원·1m 블록 쌓기·충전 투척·앉아서 작은 포탈 통과)과 v1.4.0 스튜디오, v1.3.0 비주얼 패스, v1.2.x 기능은 전부 유지됩니다. PC의 WASD+마우스 조작과 스테이지 동작은 바뀌지 않았습니다.

## 1. 모바일 시점 회전 — `InputEventScreenDrag.screen_relative` + 화면 폭 비례 감도

**문제**: 터치 드래그가 `drag.relative`(콘텐츠 스케일이 자동 적용된 좌표)를 그대로 써서, `canvas_items/expand` 스트레치(기준 1280×720)에서 0.35 감도는 *콘텐츠 픽셀 1px당 0.17°* 였다. 20:9 휴대폰과 태블릿처럼 화면 폭·밀도가 다른 기기에서 같은 손가락 이동 거리(cm)가 다른 각도를 돌았고, Godot 문서도 터치 조준에는 `screen_relative`를 쓰라고 명시한다.

**수정**:
- `scripts/ui/touch_controls.gd`·`scripts/ui/editor_ui.gd`: 우측 시점 드래그가 `drag.screen_relative`(화면 픽셀)를 전달한다. `drag.relative` 사용처 0건.
- `scripts/core/input_look_math.gd`(신규): 플레이어·창작 에디터가 함께 쓰는 공통 헬퍼.
  - `touch_radians_per_screen_pixel(touch_sensitivity, screen_width_px)` = `270° × (touch_sensitivity / 0.35) / 화면 폭(px)` → 기본 0.35에서 **화면 가로 전체 스와이프 = 정확히 270°**. 감도 슬라이더는 기존처럼 비례 배율(2배 = 2배).
  - `resolve_touch_screen_width(viewport_width_px)`: `DisplayServer.screen_get_size().x` → 헤드리스·미지원(≤1)이면 뷰포트 폭 → 1280px 순 폴백.
- `scripts/player/player_controller.gd`·`scripts/editor/creative_editor.gd` `apply_look_delta(..., is_touch=true)`: 위 화면 폭 비례 공식을 사용. `invert_y`, `look_smoothing`, pitch 클램프(플레이어 ±89° · 에디터 ±86°)는 그대로.
- PC 마우스 경로는 기존 그대로(`0.009 × mouse_sensitivity`, 콘텐츠 픽셀 기준)이고, 에디터 기본 터치 감도 0.32는 0.35 대비 0.32/0.35 배율을 유지한다.
- Android 논리 DPI 문제(Godot 이슈 #122732) 때문에 `screen_get_dpi()` 기반 cm 보정은 넣지 않았다. 자이로 조준도 이번 범위 밖.

## 2. 모바일 이동 스틱 — DYNAMIC + FOLLOWING + 데드존 0.12

**문제**: 고정 원점(`_stick_center`) 기준으로 손가락 절대 위치를 계산해 ① 원 밖을 누르면 그 방향으로 즉시 최대 속도로 "튀고", ② 데드존이 0이라 1px 흔들림에도 이동하며, ③ 원 밖으로 밀면 원점이 안 따라와 방향 미세 조정이 뭉툭했다.

**수정** (`scripts/ui/touch_controls.gd`, 4.7 내장 `VirtualJoystick`으로 갈아타지 않고 같은 동작을 구현 — 내장 노드는 마우스를 무시하고 InputEvent를 보내지 않아 PC 터치 테스트 부작용이 있음):
- **DYNAMIC**: 왼쪽 45% 화면을 누른 자리가 스틱 원점(`_stick_origin`)이 된다. 누른 순간 이동 벡터는 `Vector2.ZERO` — "튀는" 입력 제거. 손을 떼면 기본 홈 위치 `(max(120, vp.x×0.12), vp.y-165)`로 복귀하고 그림도 그 자리에 그린다.
- **데드존 0.12**: 길이 < 0.12 → 0, 이상은 `(len - 0.12) / (1 - 0.12)` 로 0~1 선형 재매핑(`TouchControls.remap_stick_deadzone`, `simulate_stick`에도 동일 적용). 반지름 68px 유지.
- **FOLLOWING**: 손가락이 현재 원점 + 반지름을 벗어나면 `_stick_origin = finger - dir × radius`로 원점이 따라가 knob이 항상 테두리에 붙고, 방향·길이 1은 유지된다.
- 공개 API·신호(`simulate_stick`, `simulate_look_drag`, `simulate_button`, `stick_vector`, `move_changed`)는 그대로.
- 창작 에디터의 터치 스틱(`editor_ui.gd`)은 배치 드래그 제스처와 얽혀 있어 이번에는 시점(screen_relative)만 바꾸고 스틱 동작은 유지했다.

## 3. 포탈 출구 평면 기물 클립 + 포탈 카메라 레이어 일반화

**문제**: v1.2.3의 출구 평면 클리핑은 타일·카본 **블록 셰이더에만** 적용돼 있었다. 큐브·구·중량 기물은 `StandardMaterial3D`라 클립 대상이 아니어서, 포탈을 통과하는 기물이 출구 평면 뒤(벽 속)에 걸쳐 있는 동안 포탈 뷰에 그 부분이 그대로 그려질 수 있었다. 또 포탈 가상 카메라의 `cull_mask`가 레이어 1 하드코딩이라 레이어 3+에 올린 물체·이펙트가 포탈 너머에서 사라졌다.

**수정**:
- `scripts/objects/prop_clip_material.gd`(신규): 기물 시각 재질 2종(조명 lit · 발광 unshaded)을 `ShaderMaterial`로 만드는 팩토리. 블록 셰이더와 **같은 규칙의** `portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)` — `(cam_layers & 2u) == 0u && portal_clip_count > 0`이고 카메라가 그 평면 뒤(`< -cam_eps`)이며 조각이 평면 뒤(`< -frag_eps`)일 때만 `discard`. 출구 평면 2개(blue·orange).
  - lit 셰이더는 StandardMaterial3D 외형(알베도·금속·거칠기·specular·발광·림·림틴트·클리어코트·알베도 텍스처·노멀맵·uv1 스케일)을 유니폼으로 그대로 옮겼고, glow 셰이더는 `render_mode unshaded`로 `ALBEDO = albedo_color + emission_color × emission_energy`.
  - 클리핑 유니폼 기본값은 꺼짐(count 0, 먼 평면)이고 여유값은 `PortalMath.PORTAL_CLIP_CAMERA_EPSILON(0.001)`·`PORTAL_CLIP_PLANE_EPSILON(0.005)`.
- `scripts/objects/grabbable_cube.gd`: `_mat`·`_trim_mat`·`_glow_mat`을 모두 `ShaderMaterial`로 교체하고 같은 외형 값(무게 등급별 metallic/roughness/emission/rim/clearcoat, 중량 기물의 금속 알베도·노멀 텍스처)을 셰이더 파라미터로 설정. 중량 기물의 발광 맥동(`1.8 ± 0.45 × sin`)도 `emission_energy` 파라미터로 갱신. 기물은 `portal_clip_objects` 그룹에 등록하고 `get_portal_clip_materials()`로 재질 3종을 넘긴다.
- `scripts/portal/portal_manager.gd`: `_sync_portal_clip_planes()`가 블록 그룹뿐 아니라 `portal_clip_objects` 그룹의 기물 재질에도 같은 평면을 동기화한다. 평면 시그니처 캐시(WeakRef)로 평면이 그대로면 이미 채운 재질은 건너뛰고 새로 생긴 기물 재질만 채운다.
- `scripts/portal/portal_node.gd`: `_portal_cam.cull_mask = PORTAL_CAM_CULL_MASK`(`0xFFFFD` = 레이어 2 포탈 비주얼만 제외한 전 레이어). 레이어 2가 빠져 있으므로 블록·기물 셰이더의 클립 조건은 그대로 성립하고, 레이어 3+ 물체·이펙트도 포탈 너머에 보인다. 메인 플레이어·에디터 카메라는 `1 | 2`라 레이어 2를 보므로 클리핑이 절대 켜지지 않는다.
- 선행 플러그인의 oblique near-plane 밀기·`UPDATE_WHEN_VISIBLE`·`scale.z = near` 방식은 채택하지 않았다(우리 near+평면 discard 구조가 더 낫고, 7m LOD·저FPS 폴백이 이미 있음).

## 4. 검증

- 헤드리스 자동 테스트: **943 passed, 0 failed** (v1.5.0 866 + v1.6.0 29절 신규 77), `SCRIPT ERROR`/`Parse Error` 0건.
- `--selftest`: `[SELFTEST] 12개 본편 + 번들 창작 + 크래시 로거/개발자모드/LOD/무게불변 ALL OK`.
- **신규 29절 77건** (정상 + 예외):
  - **29-1 감도 공식**: 0.35·2400px 전체 = 270°, 240px = 27°, 1200px 480px = 108°, 폭 반비례, 감도 2배/절반, 화면 폭 0 → 1280 폴백, 헤드리스 → 뷰포트 폭 폴백, `drag.relative` 0건 소스 검사.
  - **29-2 플레이어·에디터**: 터치 40px = -(40k) rad·위 10px = +10k rad, `invert_y`, pitch 상·하한 클램프(±89°·±86°), PC 마우스 공식 유지, `simulate_look_drag(40,-10)` 경로, 에디터 0.32 배율.
  - **29-3 스틱 재매핑**: 0.05→0, 경계 0.12→0, 0.56→0.5, 길이 1 유지, 2.0→1 클램프, 대각선 방향 유지, 영벡터.
  - **29-4 실제 터치 이벤트**: 누른 자리가 원점(홈 아님)·누른 순간 0, 4px 흔들림 데드존 0, 38.08px→0.5, 68px→1, 240px FOLLOWING 원점 이동·길이 1·knob 테두리, 대각선 FOLLOWING, 손 뗌 홈 복귀, 우측 드래그가 `screen_relative(40,-10)`만 사용하고 `relative(100,-30)`는 무시하는지.
  - **29-5 기물 클립·cull_mask**: 재질 3종 ShaderMaterial·그룹·메시 override, 클리핑 유니폼 5개 파싱·코드 규칙, 무게 등급 외형 값·텍스처·노멀·발광 맥동 보존, 포탈 없을 때 count 0, 메인/에디터 카메라 레이어 2 포함, 포탈 쌍 활성 시 기물 재질 3종 count 2·평면 2개·여유값, 다른 기물·늦게 생긴 기물 동기화, 포탈 카메라 `0xFFFFD`·레이어 1/3/4/5 보임·레이어 2 제외, 포탈 회수/재설치/clear_all 시 count 전환.
- **Xvfb + Godot GL Compatibility(llvmpipe) 실제 렌더 검증** (`tools/verify_v160_render.gd`): 기물 셰이더 컴파일 오류 0건. 4번 스테이지 ±X 벽 1.0x 포탈 쌍 + 출구 평면에 걸친 큐브로 포탈 SubViewport 뷰를 캡처 → 클립 ON에서는 큐브가 평면에서 잘려 나오고, 클립 OFF(v1.5.0 동작)에서는 벽 속 검은 프레임 부분이 포탈 밖으로 튀어나와 보이는 차이를 스크린샷으로 확인.
- 기존 27절(v1.3.0 기물 재질 검사 2건)은 재질이 ShaderMaterial로 바뀐 것에 맞춰 셰이더 파라미터를 읽도록 갱신(기대값 동일).

## 5. 알려진 한계 / 실기기 확인 필요

- 헤드리스에는 GPU·실제 터치가 없어 터치 감각(손맛)과 기기별 `screen_get_size()` 실값은 사용자 기기에서 확인해야 한다.
- 기물 클립은 블록과 같은 단순 프래그먼트 discard라, 평면에서 잘린 단면을 채우는 stencil/cap 처리는 없다. 잘린 면을 정면에서 들여다보는 각도에서는 속이 빈 듯 보일 수 있다.
- lit 셰이더의 림·클리어코트는 GL Compatibility에서 엔진이 StandardMaterial3D와 동일하게 처리한다(렌더러가 지원하지 않으면 무시됨).

## 6. 변경 파일

- `scripts/core/input_look_math.gd` (신규) — 터치 시점 화면 폭 비례 감도 공통 헬퍼
- `scripts/ui/touch_controls.gd` — `screen_relative` · DYNAMIC+FOLLOWING 스틱 · 데드존 0.12 (`STICK_DEADZONE`, `remap_stick_deadzone`, `_stick_origin`)
- `scripts/ui/editor_ui.gd` — 터치 시점 `screen_relative`
- `scripts/player/player_controller.gd`, `scripts/editor/creative_editor.gd` — `apply_look_delta` 터치 경로 화면 폭 비례
- `scripts/objects/prop_clip_material.gd` (신규) — 기물 lit/unshaded ShaderMaterial + `portal_clip_discard`
- `scripts/objects/grabbable_cube.gd` — 시각 재질 ShaderMaterial 전환·그룹 등록·`get_portal_clip_materials()`·발광 맥동 파라미터
- `scripts/portal/portal_manager.gd` — 기물 재질 클립 동기화·시그니처 캐시
- `scripts/portal/portal_node.gd` — `PORTAL_CAM_CULL_MASK = 0xFFFFD`
- `scripts/portal/portal_math.gd` — 주석 갱신
- `scripts/game.gd`, `scripts/ui/menu.gd`, `scripts/core/crash_reporter.gd`, `scripts/ui/crash_dialog.gd`, `project.godot` 1.6.0, `export_presets.cfg` 1.6.0.0(Android code 21)
- `tests/test_runner.gd` — 27절 재질 검사 2건 갱신 + 29절(v1.6.0) 77건 = 943 checks
- `tools/verify_v160_render.gd` (신규) — Xvfb llvmpipe 렌더·클립 ON/OFF 스크린샷 검증 스크립트
- `README.md`, `CHANGELOG_v1.6.0.md`, `docs/release-notes-v1.6.0.md`
