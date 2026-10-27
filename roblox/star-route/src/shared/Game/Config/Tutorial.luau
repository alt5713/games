--!strict
--[[
	첫 5분 튜토리얼 (시각은 예시 데이터, 컨셉 문서 4-4 절을 MVP 에 맞춤).
	0:00 출항하기 → 0:30 초록 소행성대 도착·레이저 압력 게이지로 첫 파쇄 → 1:20 조각 수거
	→ 2:20 정거장 귀환·판매 → 2:50 레이저 강화 1회 무료 → 3:30 첫 운송 계약 받기
	→ 4:20 성계 지도 열기(노을 성계의 해적 예고) → 수료
]]

local StepFlow = require(script.Parent.Parent.Parent.Engine.Tutorial.StepFlow)

local steps: { StepFlow.StepDef } = {
	{ id = "launch", event = "launch", count = 1, textKey = "tut.launch", clientEvent = true },
	{ id = "first_break", event = "break", count = 1, textKey = "tut.first_break" },
	{ id = "scoop", event = "collect", count = 4, textKey = "tut.scoop" },
	{ id = "sell", event = "sell", count = 1, textKey = "tut.sell" },
	{ id = "upgrade", event = "upgrade_power", count = 1, textKey = "tut.upgrade" },
	{ id = "contract", event = "contract_accept", count = 1, textKey = "tut.contract" },
	{ id = "starmap", event = "open_starmap", count = 1, textKey = "tut.starmap", clientEvent = true },
}

return table.freeze({
	steps = table.freeze(steps),
	FREE_UPGRADE_STEP = "upgrade",
	FREE_UPGRADE_AXIS = "power",
	-- 튜토리얼 중 처음 깨는 노드: 압력 게이지 초록 칸을 넓게(성공 경험 우선)
	TUTORIAL_WINDOW_BONUS = 0.15,
})
