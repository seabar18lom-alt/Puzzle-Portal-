class_name DialogueData
extends RefCounted
## 관리자(빌런) 스피커 대사 — 1막의 단계별 기록자 말투.
## 실험은 처음부터 공개하고, 취지·목적은 숨긴다. S3에서 첫 허락("괜찮네, 허락하지").
##
## 대사 키: start(스테이지 시작) · unlock(새 비율을 처음 세웠을 때) · clear(클리어)
## 1막 뒤로 갈수록 "기록자 → 허락하는 상전 → 쓸모를 재는 자"로 조금씩 바뀐다.

const SPEAKER := "관리자"

const LINES := {
	1: {
		"start": "실험 시작. 너의 능력을 확인한다.",
		"unlock": "…문을 세웠군. 기록한다.",
		"clear": "기록 완료. 다음.",
	},
	2: {
		"start": "…기록 중.",
		"unlock": "…기록 중.",
		"clear": "통과. 특이점 없음.",
	},
	3: {
		"start": "두 번째 시험. 이번에는 다른 문을 준다.",
		"unlock": "괜찮네. 그 비율 하나는 허락하지.",
		"clear": "…예상보다 빠르군.",
	},
	4: {
		"start": "커졌다고 다 좋은 줄 아나 보군.",
		"unlock": "그 크기로도 되는군. 기록한다.",
		"clear": "계산대로다.",
	},
	5: {
		"start": "부피만 줄고 질량은 그대로… 네 능력, 쓸모가 있군.",
		"unlock": "벽에 세우다니.… 흥.",
		"clear": "1차 확인. 나쁘지 않군.",
	},
	6: {
		"start": "1차 확인 끝. …나쁘지 않군.",
		"unlock": "이번에도 통했다고? 기록한다.",
		"clear": "다음은 조금 더 내 능력을 쓰게 해 주지.",
	},
}


static func line(level_id: int, event: String) -> String:
	if not LINES.has(level_id):
		return ""
	var entry: Dictionary = LINES[level_id]
	return str(entry.get(event, ""))


static func has_line(level_id: int, event: String) -> bool:
	return line(level_id, event) != ""
