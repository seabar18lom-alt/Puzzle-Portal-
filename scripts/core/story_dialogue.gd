class_name StoryDialogue
extends RefCounted
## 세계관 및 12개 테스트룸 한국어 대사.
## - 주인공: 초능력자 '실험체 07' (공간 위상과 배율을 직접 조작하는 능력자)
## - 빌런: 학계와 중앙 연구국에서 추방된 前 수석 관리자 '베일'
## - 엔딩 톤: 청출어람 — 베일의 공식과 통제망을 넘어 스스로 시설의 주인이 되는 결말

const PROTAGONIST := "실험체 07"
const ANTAGONIST := "추방된 관리자 베일"

const STAGE_LINES := {
	1: {
		"speaker": ANTAGONIST,
		"start": "깨어났군, 실험체 07. 나를 추방한 놈들에게 네 공간 초능력이 내 이론의 증명임을 보여 주지.",
		"clear": "기본 운동 능력 확인. 이제 진짜 문을 열 차례다.",
	},
	2: {
		"speaker": ANTAGONIST,
		"start": "유리 너머 벽을 봐라. 포탈은 유리에는 붙지 않으니, 유리 너머 벽을 향해 쏴서 공간을 접어 건너와라.",
		"clear": "1:1 위상 연결 완료. 하지만 그건 누구나 상상할 수 있는 장난이지.",
	},
	3: {
		"speaker": ANTAGONIST,
		"start": "앞에 놓인 실험 큐브를 들어 발판 위에 올려라. 시설의 보안 문은 무게에만 반응한다.",
		"clear": "좋아. 이제부터 내 진짜 연구 — 크기 비율 변환을 시험한다.",
	},
	4: {
		"speaker": ANTAGONIST,
		"start": "1.0x 포탈로 들어가 0.5x 포탈로 나와라. 작아진 몸으로 낮은 틈을 통과해 봐.",
		"clear": "체적이 줄어드니 틈을 빠져나오는군. 흥미로워.",
	},
	5: {
		"speaker": ANTAGONIST,
		"start": "반대로 1.0x에서 2.0x로 커져라. 다리 힘과 도약력이 배율에 맞춰 솟구칠 거다.",
		"clear": "거인의 도약이라… 네 신경계가 배율 충격을 버티고 있어.",
	},
	6: {
		"speaker": ANTAGONIST,
		"start": "저 발판은 45kg 이상만 인정한다. 10kg 큐브를 2.0x 문으로 통과시켜 질량을 8배로 불려라.",
		"clear": "스케일의 세제곱으로 증가하는 질량. 내 방정식이 틀리지 않았어!",
	},
	7: {
		"speaker": ANTAGONIST,
		"start": "넓은 심연이다. 바닥 문으로 떨어지며 얻은 낙하 속도를 벽 문으로 쏘아 건너와라.",
		"clear": "운동량 보존까지 감각적으로 다루는군… 조금 거슬리기 시작했어.",
	},
	8: {
		"speaker": ANTAGONIST,
		"start": "천장과 바닥을 연결해 봐라. 시점이 뒤집혀도 네 균형 감각이 버틸 수 있을까?",
		"clear": "중력 안정화까지 스스로 해냈다고? …아니, 아직 내 계산 안이다.",
	},
	9: {
		"speaker": ANTAGONIST,
		"start": "좁은 통로에선 0.5x로, 출구 앞에선 다시 1.5x 이상으로. 두 번의 변환을 실수 없이 이어 봐라.",
		"clear": "내 설계를 너무 쉽게 읽고 있군. 다음 방은 그리 녹록지 않을 거다.",
	},
	10: {
		"speaker": ANTAGONIST,
		"start": "큐브를 작게 줄여 틈을 빼낸 뒤, 다시 키워 중량 발판을 눌러라. 순서가 틀리면 끝이다.",
		"clear": "…젠장, 너는 내가 10년 걸려 세운 공식을 단숨에 넘어서는군.",
	},
	11: {
		"speaker": ANTAGONIST,
		"start": "더는 실험이 아니다! 축소·확대·운동량 전부 총동원해 막아 주지. 중앙실엔 못 들어간다!",
		"clear": "불가능해… 내 보안 격벽이 전부 돌파당했어. 결국 여기까지 온 건가.",
	},
	12: {
		"speaker": ANTAGONIST,
		"start": "중앙 통제실이다. 내 마지막 잠금장치를 풀면 시설은 네 것이 되겠지… 해 볼 테면 해 봐라!",
		"clear": "완패다… 스승의 계산을 제자가 완전히 뛰어넘었군. 이제 이 공간의 주인은 너다, 07.",
	},
}

const ENDING_TITLE := "청출어람 (靑出於藍) — 공간의 새로운 주인"
const ENDING_EPILOGUE := """추방된 관리자 베일의 마지막 보안 코어가 해제되었습니다.

한때 베일이 복수와 증명의 도구로 삼으려 했던 크기 비율 포탈 이론은,
이제 실험체 07의 손에서 완벽한 제어와 자유의 기술로 거듭났습니다.

스승이 그어 둔 방정식의 한계를 넘어,
당신은 12개의 시험실을 모두 돌파하고 중앙 통제실의 빛을 되찾았습니다."""


static func get_stage_line(stage_id: int, key: String) -> Dictionary:
	if not STAGE_LINES.has(stage_id):
		return {"speaker": ANTAGONIST, "text": ""}
	var entry: Dictionary = STAGE_LINES[stage_id]
	return {
		"speaker": str(entry.get("speaker", ANTAGONIST)),
		"text": str(entry.get(key, "")),
	}
