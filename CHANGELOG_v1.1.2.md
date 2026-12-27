# CHANGELOG v1.1.2 — 포탈 크기 퍼즐 (Portal Size Puzzle)

PC 플레이 피드백 5종 수정 릴리스. (v1.1.1 기능 전부 유지)

1. **기본 포탈 가능 표면** — 일반 벽·바닥·천장·플랫폼 모두 `portalable = true`. 유리(스테이지 2·10)와 보안 게이트(문)만 차단. 유리는 투과 조준 가능.
2. **큐브 밑 바닥 포탈** — 큐브 조준 시 그 바로 아래 지지 표면으로 스냅 설치. 포탈이 큐브 밑에 새로 놓여도 매 물리 프레임 겹침을 재확인해 큐브가 바로 빠져나감.
3. **바닥 포탈 진입** — 발밑(바닥)·머리끝(천장) 기준 판정으로 변경. 바닥 출구 위에 올려 배치 + 출구 재진입 잠금으로 바닥↔바닥 왕복 방지.
4. **색 통일 & 조작 정리** — 모든 포탈·고스트·크로스헤어·HUD·터치 버튼을 시안색 `#3ec8ff` 하나로 통일. 좌클릭/우클릭/E/터치 [포탈] 모두 통합 설치(빈 슬롯 우선 → 둘 다 차면 오래된 슬롯 교체). HUD 활성 포탈 수 `0/2 · 1/2 · 2/2` 표시.
5. **조준 Q 회수** — 바라보는 포탈 1개만 삭제. 안 보고 누르면 아무것도 지우지 않고 "해제할 포탈을 바라보고 Q를 누르세요" 안내. 최근 설치 fallback 제거.

## 변경 파일
- `scripts/portal/portal_node.gd` — 통일 색, 발/머리 기준 진입 판정, 출구 잠금, 겹침 재확인
- `scripts/portal/portal_manager.gd` — 통일 색 고스트, 통합 설치 슬롯, 조준 포탈 탐색/회수, Fallback 제거
- `scripts/portal/portal_math.gd` — 통과 결과에 출구 평면점·이격 거리 추가
- `scripts/player/player_controller.gd` — 큐브 밑 스냅 조준, 유리 투과 조준, 바닥/천장 출구 배치, 몸 높이 전달
- `scripts/objects/grabbable_cube.gd` — 몸 높이 전달, 바닥/천장 출구 배치
- `scripts/levels/level_catalog.gd` — portalable 기본값 전환, 색 표현 힌트 정리
- `scripts/levels/chamber_builder.gd` — 포탈 가능 바닥 재질
- `scripts/game.gd`, `scripts/ui/hud.gd`, `scripts/ui/touch_controls.gd`, `scripts/ui/dev_panel.gd` — 통합 설치·조준 Q·HUD 카운트·터치 버튼·문구
- `scripts/core/story_dialogue.gd`, `scripts/core/skill_tree.gd` — 색 통일 문구
- 버전: `project.godot` 1.1.2(Android version/code 13), `export_presets.cfg` 1.1.2.0, `crash_reporter.gd` APP_VERSION, `crash_dialog.gd`, `menu.gd`, `README.md`
- `tests/test_runner.gd` — 기존 288 + 신규 56 = 344 checks

## 검증
- `344 passed, 0 failed`, `SCRIPT ERROR:`/`Parse Error:` 0건, `--selftest` ALL OK
- GitHub Actions 빌드로 Windows EXE + Android APK Release 자산 게시
