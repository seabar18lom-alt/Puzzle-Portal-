# CHANGELOG v1.2.0 — 포탈 크기 퍼즐 (Portal Size Puzzle)

`work/portal-game-systems-benchmark-2026-12-27.md` 핵심 우선순위(① 진짜 뚫림 → ③ 텔레포트 충실화 → ② 다단계 Bump) 반영 릴리스. (v1.1.2 사양 전부 유지)

1. **호스트 콜라이더 "진짜 뚫림"(Collision Exception Aperture)** — 연결된 두 포탈이 활성일 때, 문턱(aperture) 안으로 들어온 플레이어·큐브에 포탈이 붙은 호스트 벽/바닥 `StaticBody3D`와의 충돌 예외를 겁니다. 문턱 사각형(포탈 폭 0.55/높이 0.58 반경)·몸집 적합(1.22배 여유)·깊이 한도 안에서만 열리며, 벽 포탈은 몸 중심이 평면 안쪽 6cm(`CROSS_PLANE_DEPTH`) 들어간 뒤, 바닥 포탈은 큐브가 실제로 아래로 낙하한 뒤 텔레포트합니다.
   - `PortalNode.host_blocks`(설치 ray collider + 같은 평면 이웃을 `portal_host_blocks` 그룹에서 검색)
   - 예외 복구: `Q` 회수(`safe_withdraw`)·포탈 교체(`place`)·연결 비활성·`clear_all`/스테이지 리셋·문턱 바깥 이탈·텔레포트 직후 즉시 100% 복구(+호스트 앞쪽 배출). 출구 잠금 중인 출구 포탈은 예외를 열지 않아 바닥 출구 추락을 막습니다.
   - 안전 복구: 예외가 열린 바디가 맵 아래(`APERTURE_FALL_RECOVERY_Y = -10`)로 이탈하면 문턱 진입 전 마지막 안전 위치로 되돌리고 예외를 해제합니다.

2. **텔레포트 물리 충실화** — `PortalMath.transform_through_portals`
   - 출구 최소 속도 `2.4 m/s` 강제 가산 제거 → 정지→정지, 0.1→0.1 m/s, 낙하 `√(2gh)=16 m/s`→벽 수평 16 m/s 크기 보존.
   - `angular_velocity`를 포탈 회전 행렬(`exit_basis * FLIP_Y * entry_basis^T`)로 변환해 유지. `GrabbableCube.apply_portal_teleport`가 적용하고 `sleeping = false` 처리.
   - `stabilize_camera_and_gravity`: 수직 시선을 수평으로 꺾던 보정 삭제, 롤 임펄스 ±40° → 0, 짐벌 한도 ±89°. `PlayerController` 시선 클램프도 ±89°.
   - **큐브 들고 포탈 통과**: `held=true` 큐브도 문턱 충돌 예외로 벽에 막히지 않고 함께 들어가며, 플레이어 통과 시 같은 비율로 크기를 바꿔 출구 `hold_point`로 이동합니다(무게 불변 유지).

3. **Portal 2식 다단계 Bump 배치 보정** — `PortalMath.search_surface_fit`
   - 모서리 여유(4cm) 경계 클램프 + 같은 평면의 다른 포탈과 겹치면 포탈 폭/높이+0.06m만큼 밀어내기를 **최대 6회 반복**. 최대 변위 `√((w²+h²)/2)×0.9` 초과 또는 공간 없음은 정상 거부.
   - `PortalManager.evaluate_hit`가 즉시 실패 대신 Bump 탐색, `update_ghost_preview`/HUD/크로스헤어에 "밀려 붙음" 표시.
   - `build_portal_basis`: 벽(`|n.y| < 0.5`)은 세계 UP, 바닥/천장은 조준 수평 방향 기준 유지.

4. **기존 v1.1.2 사양 유지** — 대부분 벽/바닥/플랫폼 `portalable`, 유리·보안 게이트 차단/유리 투과 조준, 무거운 큐브 밑 바닥 스냅, 통일 시안색 `#3ec8ff`, HUD `포탈 0/2 · 1/2 · 2/2`, 조준 `Q` 1개 회수, `F1` 개발자 패널, `Tab` 기물 정보, `X` 스킬 트리, 크래시 로거, 7m LOD.

## 변경 파일
- `scripts/portal/portal_math.gd` — 최소 속도 제거·각속도 변환·±89°/롤 0·`search_surface_fit` Bump 6회·벽 세계 UP 기준
- `scripts/portal/portal_node.gd` — 호스트 블록 등록/문턱 충돌 예외·평면 통과 판정·예외 복구/배출/안전 복귀·출구 잠금 연동
- `scripts/portal/portal_manager.gd` — Bump 배치·`host_blocks` 전달·고스트 "밀려 붙음" 표시
- `scripts/player/player_controller.gd` — 시선 클램프 ±89°·들고 있는 큐브 동반 통과·상태에 radius 추가
- `scripts/objects/grabbable_cube.gd` — 각속도 변환 적용·`sleeping=false`·상태에 radius/angular_velocity 추가
- `scripts/levels/chamber_builder.gd` — portalable 블록 `portal_host_blocks` 그룹 등록
- `scripts/game.gd`, `scripts/ui/hud.gd` — "밀려 붙음" 표시·앱 버전 1.2.0
- 버전: `project.godot` 1.2.0, `export_presets.cfg` 1.2.0.0(Android version/code 14), `crash_reporter.gd` APP_VERSION, `crash_dialog.gd`, `menu.gd`, `README.md`
- `tests/test_runner.gd` — 기존 344 + v1.2.0 신규 80 = 424 checks (22절 6개 하위 섹션)
- `CHANGELOG_v1.2.0.md`, `docs/release-notes-v1.2.0.md`

## 검증
- 헤드리스: `424 passed, 0 failed`, `SCRIPT ERROR:`/`Parse Error:` 0건, `--selftest` ALL OK
- GitHub Actions 빌드로 Windows EXE + Android APK Release 자산 게시
