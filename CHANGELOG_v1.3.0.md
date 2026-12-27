# CHANGELOG v1.3.0 — 포탈 크기 퍼즐 (Portal Size Puzzle) 비주얼 패스

사용자(김하연)가 2026-12-28 새벽 음성 통화에서 "포탈 게임 같은 경우도 모델링 같은 것도 한번 만들어 봐", "포탈 자체·이펙트·스킬·UI들", "포탈 열 때 애니메이션도", "기물 모델링 — 문도 그렇고 상자랑 구형도, 무거운 거 가벼운 거 다"라고 지시한 비주얼 패스 릴리스. **손/팔(뷰모델) 애니메이션은 다음 작업**으로 남긴다.
v1.2.3(비스듬한 시선 포탈 화면 검은 잘림 수정) 위에 얹었으며, **기능·물리·수치 계약은 그대로** 시각 자산만 올렸다.

## 1. 포탈 자체 — 프로시저럴 3D 프레임 + 확장 셰이더 + 열기/닫기 연출

- **3D 프레임 모델** (`scripts/portal/portal_frame_builder.gd`, `PortalFrameBuilder`): 외부 모델 파일 없이 `SurfaceTool`/`ArrayMesh`로 생성.
  - 둘레(둥근 사각)를 따라 단면 프로파일을 회전시킨 **베벨 메탈 링**(정점 약 3천), **모서리 장치 하우징 4개**(45° 회전 블록 + 캡 + 볼트), **상단 이미터 포드**(핀·크레스트), **하단 앵커**(러그·벤트 슬롯), **좌우 클램프**, **리벳**.
  - **발광 트림**(내부 립·내부 벽 라인·외곽 회로 스트립 4개·측면 인디케이터·이미터 코어 노치·앵커 라인), **뒷판 하우징**.
  - **링 스위프** 리본(둘레를 따라 빛의 꼬리가 도는 발광 셰이더).
  - 재질: `metalplates006` 알베도·노멀·러프니스 PBR(금속), 어두운 건메탈, 시안 발광(`_frame_mat` 색 통일 유지), 밝은 코어.
  - 모든 포탈 시각 부품은 **레이어 2**(포탈 SubViewport 카메라 `cull_mask 1`에 비치지 않음).
- **표면 셰이더 확장** (`PORTAL_SURFACE_SHADER_CODE`): 기존 `SCREEN_UV` 실사 샘플링 유지 + **스월 왜곡(가장자리 잔물결·회전 굴절)**, **심도 있는 프로시저럴 볼텍스**(3-arm 스월·수축 링·FBM 에너지 노이즈·코어 글로우), **RIM 발광**, **프레넬(시선 각도) 반사**, **원형 열림 마스크(`discard`)+경계 화염 링**, **통과 파동 링(`transit_flash`)**, **배율 변조 파동(`scale_wave`)**. 실사 화면 모드에서는 밝은 방이 하얗게 타지 않도록 발광을 1/3로 줄인다.
  - 유니폼 10종: `portal_tex, tex_weight, pulse, accent_color, open_progress, linked, swirl_strength, transit_flash, scale_wave, energy_amount`.
  - 폴백(SubViewport 없는 헤드리스·저사양)도 같은 확장 셰이더를 쓴다(`tex_weight=0` → 볼텍스). `_surface_mat` 는 `ShaderMaterial` 로 바뀌었고 `_surface_mesh.material_override == _surface_mat` 계약은 유지.
- **열기/닫기 애니메이션** (`PortalNode`): `anim_state = hidden | opening | open | closing`.
  - `place()` → 0.30초 **opening**: 개구부가 원형 웨이브로 펼쳐지고 프레임이 `ease-out-back` 으로 0.64→1.0 전개, 링 스위프 회전, **GPUParticles3D 버스트**.
  - `clear_portal()`/회수(Q) → `is_placed=false` 즉시(물리 계약 유지) + 0.20초 **closing**(수렴) 후 `visible=false`.
  - 닫히는 도중 재설치하면 opening 으로 정상 전환.
- **품질 프리셋 연동**: `set_visual_quality(low|medium|high)` — 파티클 14/32/56(저품질은 숨김), 스월 0.35/0.6/0.75. `game._apply_settings_to_scene()` 가 `settings.quality` 를 포탈·스킬 FX에 전달.
- **고스트 프리뷰**: `GHOST_SHADER_CODE` 홀로그램(프레임·모서리 브래킷·스캔라인·하단부터 차오르는 충전 게이지·`charge` 유니폼). `_ghost_mat.albedo_color` 색 통일 계약 유지.

## 2. 스킬 6종 이펙트

| 스킬 | 월드/3D | HUD/화면 | 연결 지점 |
|---|---|---|---|
| `portal_transit` 위상 통과 | 포탈 표면 링 파동 + 파티클, 확산 링 버스트 | 전면 리플 링·틴트 | `PortalNode.teleport_body_now` → `play_transit_effect`, `game._on_entity_teleported` |
| `portal_place` 포탈 설치 | 홀로그램 고스트 충전 게이지·스캔 | 크로스헤어 0.3초 원형 충전 링 + 준비 문구 + 설치 패널(아이콘·배율·눈금) + 레일 하이라이트 | `game._update_portal_skill_preview` → `portal_mgr.set_ghost_charge`, `hud.update_placement_hud` |
| `object_manip` 염력 집기·투척 | 조준 대상 회전 에너지 필드 링(가능 민트/중량 거부 붉음), 집은 물체 링 + 홀드 포인트→물체 테더, 투척/놓기 확산 링 버스트 | 크로스헤어 펄스, 레일 하이라이트 | `SkillFx.update_aim_field/update_held/play_burst`, `game._update_crosshair_feedback/_update_skill_fx` |
| `portal_recall` 포탈 회수 | 카메라→포탈 회수 빔(흐르는 대시 셰이더) + 수렴 링 | HUD 수렴 화살표 피드백, 실패 시 붉은 거부 피드백 | `game.trigger_portal_recall` → `skill_fx.play_recall_beam`, `hud.play_recall_fx/play_denied_fx` |
| `scale_shift` 배율 변조 | 설치된 포탈 가장자리 `scale_wave` 물결 | 크로스헤어 펄스 + 중앙 배율 팝업(`1.25x`) + 스크린 링 + 발사 배율 라벨 | `PortalManager.set_selected_scale/cycle_selected_scale` → `pulse_scale_wave`, `hud.pulse_scale_change` |
| `momentum_mastery` 청출어람 위상 제어 | 통과 시 카메라 FOV 가속 킥 + 부드러운 롤(`PlayerController.apply_phase_kick`, `phase_kick/base_fov`) | 골드 스트릭 + 통과 리플 강조, 레일 골드 하이라이트 (미해금 스테이지에서는 미적용) | `game._on_entity_teleported` |

- **스킬 해금 연출**: 스테이지 진입으로 새 스킬이 열리면 아이콘·이름·단축키·조건이 담긴 **해금 배너**(슬라이드 인/아웃 + 골드 버스트) + 레일 2.2초 하이라이트. 기존 토스트는 추가 해금이 있을 때만 표시.
- **SkillFx** (`scripts/fx/skill_fx.gd`, `SkillFx`): 물리·충돌에 전혀 관여하지 않는 additive 시각 노드(조준 링·집기 링·테더·회수 빔·수렴 링·확산 링 버스트 풀). 품질 low에서 링/테더 알파·버스트 강도 완화.

## 3. UI · 스킬 아이콘

- **스킬 아이콘 6종** (`assets/icons/skills/<id>.png` 128px + `<id>@256.png`): PIL 슈퍼샘플(1024→128) 프로그래머틱 생성기 `tools/gen_skill_icons.py`. 어두운 유리 타일·대각 그라데이션·격자·글로우·모서리 브래킷 + 스킬별 모티프(포탈 2개·조준 브래킷/플러스·염력 큐브/아크·회수 나선/Q 캡·배율 링/화살표/막대·상승 궤적/롤 아크). `UiTheme.skill_icon(id)` 캐시 로더.
- **HUD 전면 리디자인** (`scripts/ui/hud.gd`, `UiTheme.glass_stylebox`):
  - 상단 유리 정보 바: 상태 칩(스테이지/몸집/포탈/발사/비율/렌더/타이머) + 시안 액센트 라인, 상태 색에 따라 칩 테두리 갱신.
  - 크로스헤어: 발광 밑판·4방향 눈금·**포탈 2슬롯 아크**(위/아래)·조준 브래킷(portalable 4아크/grabbable 틱/invalid X)·**E 설치 0.3초 충전 링**·발사 플래시·배율 펄스.
  - 좌측 **스킬 레일**: 6개 아이콘·단축키 캡·잠금 흐림·발동 하이라이트.
  - E 설치 패널: 아이콘·큰 배율 라벨·슬라이더(0.5x~2.0x 눈금)·상태 문구.
  - X 스킬 트리: 아이콘 카드 2열 그리드(해금 민트/잠금 흐림·호버 강조)·아이콘 툴팁. 열면 해금 배너·토스트가 패널 위로 겹치지 않게 숨김.
  - Tab 조준 정보·자막(액센트 바)·힌트·토스트 알약(페이드)·퀵슬롯(색 스와치 아이콘·선택 글로우).
  - 전면 `ScreenFxDraw`: 위상 통과 리플/청출어람 스트릭·배율 펄스·회수 화살표·해금 버스트·거부 비네트.
- UiTheme: `GOLD` 추가, 버튼·패널 유리 스타일/글로우 개선. 기존 라벨·패널·함수 시그니처는 그대로 유지.

## 4. 기물 3D 모델 (문·출구·발판·상자/구형)

`scripts/fx/prop_model_builder.gd` (`PropModelBuilder`) — 베벨(chamfer) 박스·원기둥·회전체 링 생성 + 전용 셰이더.

- **보안 게이트** (`door_gate.gd`): 베벨 금속 문틀(기둥·빔·코너 블록·볼트) + 문짝 2장 + X 브레이스 + 중앙 잠금 코어 디스크 + **에너지 필드 패널**(테크 격자·스캔·셰브런 경고 띠·코어 링, 잠김 = 붉음 / 열림 = 민트·`open_glow`) + 발광 트림(경고 띠·중앙 심·파이프 라이트) + 상태 OmniLight. 충돌 박스 `gate_size`, 상승 개폐 로직 그대로.
- **출구 아치** (`exit_trigger.gd`): **회전체 메탈 링** + 4방향 브래킷·크레스트·앵커 + 발광 트림 + **에너지 막 소용돌이 셰이더**(잠김 시 약화) + 베벨 플랫폼·발광 링 + 광원. 판정 박스 `EXIT_BOX_SIZE`·신호 로직 그대로.
- **압력 발판** (`pressure_plate.gd`): 베벨 받침·모서리 범퍼·볼트 + 베벨 패드 + **테크 패드 발광 오버레이**(격자·브래킷·다이아몬드·동심 펄스, 대기 붉음/감지 주황/활성 민트) + 상태 광원. 충돌 박스·질량 판정·`PlateLabel` 그대로.
- **상자·구형 기물** (`grabbable_cube.gd`) — **무게 등급 3종**:
  - `light` (inventory_item, <1kg): 밝은 속 빈 플라스틱 베벨 크레이트 / 광택 오브 + 밝은 발광 라인·리브. 금속 0.05·클리어코트·림 라이트.
  - `medium` (10kg 실험 큐브): 밝은 강철 산업용 크레이트 + 모서리 포스트·상/하단 테두리 레일 + 포인트 라인.
  - `heavy` (heavy_prop 또는 ≥25kg): 두꺼운 모서리 아머 + `metalplates006` 금속판 + 전면 벨트·볼트 + 붉은 코어 밴드·3단 무게 바. 금속 0.90. (기존 `origin_kind == heavy_prop`면 그대로 heavy)
  - 구형: `SphereMesh` 본체 + 오브 벨트/자오선/캡 트림 + 발광 링.
  - **계약 유지**: 충돌 shape·`mass`(무게 불변)·`cube_scale`·Tab 수치·`can_grab` 불변. 시각 메시는 0.85m 기준 1회 빌드, `_visual_root.scale = cube_scale` 로만 확대/축소(배율 변경 시 메시 재생성 없음). 상시 Label3D 없음 유지.

## 5. v1.2.3 포함 사항 (이 릴리스에 합쳐짐)

- 포탈 화면 검은 잘림(비스듬한 시선) 근본 수정: near 축소 + 출구 평면 프래그먼트 클리핑(타일·카본 셰이더). 자세한 내용은 `CHANGELOG_v1.2.3.md`.

## 6. 테스트

- 헤드리스: **692 passed, 0 failed** (v1.2.3 593 + v1.3.0 신규 99), `SCRIPT ERROR:`/`Parse Error:` 0건, `--selftest` ALL OK.
- 신규 26절(v1.3.0) 99건: `26-1` 셰이더 유니폼·프레임 모델·품질 프리셋, `26-2` 열기/닫기·통과/배율 파동·설정 품질 연동, `26-3` 스킬 6종 이펙트·해금 배너, `26-4` HUD·아이콘, `26-5` 기물 모델·물리 계약 불변.
- **실제 렌더 확인**: Xvfb(:99) + Godot OpenGL(llvmpipe)로 `tools/run_capture.sh` 실행 → 스크린샷 20장(메인 메뉴, 포탈 열림/클로즈업, E 설치 게이지, 게이트, 발판, 중형/경량/중량 기물, 출구 아치, 염력 조준/테더/투척, 회수 빔, 위상 통과, 스킬 트리, 해금 배너, HUD)을 `/workspace/tmp/v130_shots/`에 저장해 육안 검증.
- **한계**: 헤드리스 테스트는 GPU 픽셀을 검증하지 않는다. 셰이더 파싱(유니폼 목록)·노드/메시 구성·상태 전이·유니폼 동기화를 자동 고정했고, 최종 픽셀 확인은 Xvfb 스크린샷과 사용자 기기에서 이뤄진다. Xvfb 스크린샷은 llvmpipe 소프트웨어 렌더라 실기기(PC GPU/Android)의 글로우·성능과 동일하지 않다.

## 7. 변경 파일

- 신규: `scripts/portal/portal_frame_builder.gd`, `scripts/fx/skill_fx.gd`, `scripts/fx/prop_model_builder.gd`, `assets/icons/skills/*.png`(12개+import), `tools/gen_skill_icons.py`, `tools/capture_v130.gd`, `tools/run_capture.sh`, `CHANGELOG_v1.3.0.md`, `docs/release-notes-v1.3.0.md`
- 수정: `scripts/portal/portal_node.gd`, `scripts/portal/portal_manager.gd`, `scripts/player/player_controller.gd`, `scripts/objects/door_gate.gd`, `scripts/objects/exit_trigger.gd`, `scripts/objects/grabbable_cube.gd`, `scripts/objects/pressure_plate.gd`, `scripts/ui/hud.gd`, `scripts/ui/ui_theme.gd`, `scripts/game.gd`, `tests/test_runner.gd`, `project.godot`, `export_presets.cfg`, `scripts/core/crash_reporter.gd`, `scripts/ui/crash_dialog.gd`, `scripts/ui/menu.gd`, `README.md`
