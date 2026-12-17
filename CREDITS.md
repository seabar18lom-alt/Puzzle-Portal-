# CREDITS — 외부 에셋과 라이선스

이 프로젝트의 코드(scripts/, tests/, 도구)는 이 저장소에 있으며, 아래 외부 에셋만 각 라이선스를 따릅니다.
플레이어·문·상자·발판·게이트·바닥 같은 게임 오브젝트는 **Godot 기본 메시(Box·Cylinder·Sphere)와
코드로 만든 절차적 재질**이라 외부 모델 파일이 없습니다. (크기 비교가 핵심 기믹이라 형태를 단순하게 유지)

## 1. 환경 조명 (HDRI)

- 파일: `assets/env/studio_small_08_1k.hdr`
- 출처: **Poly Haven** — Studio Small 08 (https://polyhaven.com/a/studio_small_08)
- 라이선스: **CC0 1.0 Universal** (퍼블릭 도메인, 출처 표기 의무 없음 — 여기에는 표기)
- 받은 날: 2026-12-17

## 2. 금속 판 PBR 텍스처

- 파일: `assets/textures/metalplates006_albedo.jpg`, `..._normal.jpg`, `..._roughness.jpg`
- 출처: **ambientCG** — MetalPlates006 (https://ambientcg.com/view?id=MetalPlates006)
- 라이선스: **CC0 1.0 Universal** (퍼블릭 도메인)
- 받은 날: 2026-12-17

## 3. 한글 폰트

- 파일: `assets/fonts/NanumGothic-Regular.ttf`, `assets/fonts/NanumGothic-Bold.ttf`
- 출처: **나눔고딕 (NanumGothic)** — Naver / 네이버 문화재단
  (https://hangeul.naver.com/font)
- 라이선스: **SIL Open Font License 1.1** (앱에 내장·재배포 허용, 폰트 자체 판매 금지)
- 용도: 게임 UI·HUD·3D 라벨의 한글 표시

## 4. 엔진

- **Godot Engine 4.7.2** (https://godotengine.org) — MIT License
- Windows 실행 파일은 Godot 4.7.2 공식 익스포트 템플릿으로 빌드했습니다.

## 5. 아이콘

- `icon.svg` — 이 프로젝트에서 직접 그림
- `assets/icons/portal_puzzle*.png`, `portal_puzzle.ico` — 위 SVG를 `tools/make_icon.gd`로 변환

## 6. 원본 기획

- 웹 미니앱 `포탈 크기 퍼즐 v2` (2026-12-12, 사용자 김하연의 아이디어)의 기믹·스테이지 3개를 이식했습니다.
  스테이지 좌표는 미니앱 소스의 `LEVELS`와 동일합니다.
