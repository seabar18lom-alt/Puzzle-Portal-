# CHANGELOG v1.2.3 — 포탈 크기 퍼즐 (Portal Size Puzzle)

사용자(김하연)가 v1.2.2를 Windows PC에서 플레이하다 3-3 「베일의 시험장」 스크린샷(2026-12-28, 포탈 배율 1.00x)과 함께 "같은데"라고 보낸 제보 반영 릴리스. (v1.1.2·v1.2.0·v1.2.1·v1.2.2 사양 전부 유지)

## 1. 포탈 화면 검은 삼각형/사각형 잘림 — 근본 원인과 수정

**증상**: 포탈을 비스듬히 볼 때 포탈 화면(SubViewport) 안의 방 바닥·벽 일부가 직선 대각선으로 잘려 나가고 그 자리에 배경색(`PORTAL_BG_COLOR` = `Color(0.03, 0.05, 0.09)`) 검은 영역이 드러났다. 왼쪽 포탈은 왼쪽 아래, 오른쪽 포탈은 아래쪽에 새까만 쐐기/삼각형이 보였다.

**원인 (수치로 재현)**:
- `scripts/portal/portal_math.gd`의 v1.2.1 `compute_portal_camera_params()`가 가상 카메라의 `near_clip`을 **출구 포탈 사각형의 가장 먼 모서리 거리 + 0.05m**(`t_max + PORTAL_NEAR_PLANE_MARGIN`)로 잡았다. 이 near 평면은 카메라 전방에 수직이므로, 출구 포탈을 비스듬히(카메라 전방과 출구 평면 법선이 어긋난 각도로) 볼 때 **출구 포탈 평면과 평행하지 않다**.
- 테스트와 같은 40° 사선 구성(입구 벽 법선 +Z `(0,2,-5)`, 출구 벽 법선 -X `(6.975,2,0)`, 카메라 `(2.5,2.6,-3.2)` 40° 회전, 1.0x→1.0x):
  - 출구 포탈 모서리들의 시선방향 거리: `t_min = 2.520m`, `t_max = 3.452m` → 옛 `near_clip = 3.502m`.
  - 출구 평면 바로 앞 0.3m의 방 바닥점(포탈 왼쪽 아래 모서리 쪽)의 거리 `t = 2.830m < 3.502m` → **near 평면에 잘려 배경색(검은색)으로 그려짐**. 정중앙 아래 점도 `t = 3.216m < 3.502m`로 잘렸다. 반대쪽 모서리 점만 `t = 3.601m > 3.502m`로 살아남아 대각선 경계의 검은 삼각형이 생겼다.
  - 즉 호스트 벽을 자르려고 near를 멀리 밀수록 가까운 모서리 쪽 **방 안쪽 지오메트리**가 함께 잘리는 것이 원인이었다. near 평면(카메라 전방 수직)만으로는 어떤 각도에서도 포탈 평면과 일치시킬 수 없다.

**수정 (평면 클리핑을 프래그먼트 셰이더로 분리)**:
- **near를 다시 작게**: `compute_portal_camera_params()`의 `near_clip = clamp(min_clearance * 0.5, 0.01, 0.25)`이고, 항상 `near ≤ camera_to_exit_plane(min_clearance 이상)` 및 가장 가까운 모서리 거리 이하임을 보장한다. 카메라가 출구 평면 뒤에 있는 한, 출구 평면 앞(방 안쪽)의 어떤 점도 near보다 멀리 있으므로 **비스듬한 각도에서도 방의 바닥·벽·모서리가 near로 잘리지 않는다**(기하 증명: 광선이 평면을 지나는 거리 `h / (d·n) ≥ h ≥ near`).
- **호스트 벽·블록은 출구 포탈 평면 기준 프래그먼트 클리핑**: `scripts/levels/chamber_builder.gd`의 포탈 가능 타일 셰이더(`PORTALABLE_TILE_SHADER`)와 카본 셰이더(`BLOCKED_CARBON_SHADER`)에 `portal_clip_discard(wpos, cam_pos)`를 추가했다.
  - 유니폼: `portal_clip_count`(0/1/2), `portal_clip_plane0/1`(vec4, `n.x, n.y, n.z, -n·origin`), `portal_clip_cam_eps = 0.001`, `portal_clip_frag_eps = 0.005`.
  - 판정: **포탈 SubViewport 카메라(`CAMERA_VISIBLE_LAYERS`에 레이어 2가 없음, cull_mask 1)이고**, **그 포탈 평면 뒤에 있으며**(`dot(cam_pos, n)+d < -0.001`), **프래그먼트가 평면보다 뒤에 있을 때**(`dot(wpos, n)+d < -0.005`)만 `discard`. 카메라 위치는 `INV_VIEW_MATRIX * vec4(0,0,0,1)`로 계산한다.
  - 포탈 가상 카메라는 항상 출구 평면 뒤(≥ 최소 이격 0.02m)에 있으므로 호스트 벽(평면 뒤 0.025m~)과 인접 벽 블록의 뒤쪽 부분이 정확히 잘린다. **메인·에디터 카메라(cull_mask `1|2`, 셰이더 `CAMERA_VISIBLE_LAYERS`에 레이어 2 포함)는 포탈 평면 앞은 물론 얇은 플랫폼 면 포탈의 반대편에 서서 평면 뒤에 있어도 클리핑이 전혀 일어나지 않는다.**
  - Godot 4.7.2 헤드리스 셰이더 컴파일러에서 타일·카본 셰이더 `SHADER ERROR 0` 확인(`CAMERA_VISIBLE_LAYERS`는 uint라 `2u` 마스크 사용).
- **평면 동기화**: `scripts/portal/portal_manager.gd`의 `_sync_portal_clip_planes()`가 포탈 쌍이 활성일 때 두 포탈의 평면(vec4)을 `portal_clip_blocks` 그룹의 모든 블록 셰이더(타일·카본)에 전달한다. 포탈 설치·회수·clear_all·매 프레임 `update_portal_cameras()`에서 동기화하며, 포탈이 없으면 `count = 0`으로 클리핑이 꺼진다.
- **새 계산값**: `compute_portal_camera_params()`가 `clip_plane`, `clip_plane_epsilon`, `portal_corner_near_min`, `portal_corner_spread`를 추가로 반환. `PortalNode.portal_clip_plane()`·`last_clip_plane` 추가, `last_near_clip` 기본값 0.08 → 0.03. 기존 반환 키(`transform`, `near_clip`, `min_clearance`, `viewport_size`, `ratio`, `aspect`, `viewport_aspect`, `camera_to_exit_plane`, `portal_corner_near`, `exit_normal`, `recursion_depth`)는 유지했다.
- 기존 `PORTAL_NEAR_PLANE_MARGIN` 상수는 폐기(버그 메커니즘 자체가 제거됨).

## 2. 테스트 (v1.2.2 565건 → v1.2.3 593건, +28)

- **기존 v1.2.1 near 테스트 갱신**: 18절 near 단언 1건을 "near ≤ 카메라-출구 평면 거리 + clip_plane=출구 포탈 평면"으로 교체(+1). 23-5의 "far 모서리+여유 near로 호스트 벽 잘림" 단언 4건을 v1.2.3 사양("출구 평면 클리핑으로 호스트 벽 잘림", "비스듬한 각도에서 방 안쪽 보존", "near ≤ 평면 거리 ≤ 가까운 모서리", "방 안쪽 보존 + 40° 재현")으로 교체(+1).
- **25절(v1.2.3) 신규 26건**:
  - **25-1 수학 (7건)**: 벽/바닥 출구 × 배율 0.5/1.0/2.0 × 5개 시선(정면, 40°, -65°, 75°+상하 -25°, -78°+상하 +30°) = 90 케이스에서 `near > 0 · near ≤ 카메라-출구 평면 거리`; 포탈 개구부 격자점 × 깊이 0.05/0.5/2.0m의 방 안쪽 점 전부가 near·평면 클리핑에 잘리지 않음; 평면 뒤 0.025/0.25/0.5m 호스트 벽 전부 클리핑; 메인(뷰어) 카메라 평면 앞에서는 클리핑 0; 평면식 부호 거리; 40° 사선 옛 near 재현(옛 near 3.502m > 바닥점 2.830m > 새 near).
  - **25-2 배선 (16건)**: 타일·카본 셰이더 유니폼 5개 파싱, `portal_clip_discard(wpos, cam_pos)` + `discard;` + `INV_VIEW_MATRIX * vec4(0,0,0,1)` 카메라 위치, 2평면 처리, 모든 블록 `portal_clip_blocks` 그룹, 포탈 없음 count 0, 설치 후 타일·카본 count 2 및 평면 vec4 일치, eps 상수, `update_portal_camera()`의 near·clip_plane(출구=orange), 회수/재설치/clear_all 동기화.
  - **25-3 3-3 실제 구성 (5건)**: 3-3 좌우 방 벽에 1.0x 포탈 2개, 비스듬한 시야에서 방 안쪽 격자점(≥50개) 보존, 호스트 벽 뒤 0.2m 클리핑, 메인 카메라 무영향, 타일 셰이더 count 2.
- 헤드리스: `593 passed, 0 failed`, `SCRIPT ERROR:`/`Parse Error:` 0건, `--selftest` ALL OK(12개 본편 + 번들 창작).
- **한계**: 헤드리스 환경은 GPU 렌더가 없어 SubViewport 최종 픽셀을 캡처할 수 없다. 셰이더 파싱(유니폼 목록)·평면 판정식(GDScript 동일 판정)·유니폼 동기화·기하 증명을 자동 테스트로 고정했고, 실제 화면 확인은 사용자 기기에서 이뤄진다.

## 변경 파일
- `scripts/portal/portal_math.gd` — near를 작게 재계산, 클리핑 평면 vec4·판정 헬퍼(`portal_clip_plane_vec4`, `plane_signed_distance`, `should_clip_fragment`, `fragment_clipped_by_planes`) 추가, `compute_portal_camera_params` 반환 확장
- `scripts/portal/portal_node.gd` — `portal_clip_plane()`, `last_clip_plane`, `last_near_clip` 기본 0.03
- `scripts/levels/chamber_builder.gd` — 타일·카본 셰이더에 `portal_clip_discard`/uniform 및 초기값, 모든 블록 `portal_clip_blocks` 그룹 등록
- `scripts/portal/portal_manager.gd` — `_sync_portal_clip_planes()` 및 설치·회수·clear_all·매 프레임 동기화
- `scripts/game.gd` — 헤더·`app_version` 1.2.3
- 버전: `project.godot` 1.2.3, `export_presets.cfg` 1.2.3.0(Android version/code 17), `scripts/core/crash_reporter.gd` APP_VERSION, `scripts/ui/crash_dialog.gd`, `scripts/ui/menu.gd`, `README.md`
- `tests/test_runner.gd` — v1.2.3 25절 26건 + 기존 near 단언 5건 교체(순증 +28) = **593 checks**
- `CHANGELOG_v1.2.3.md`, `docs/release-notes-v1.2.3.md`
