--!strict
--[[
	첫 세션 튜토리얼 3단계 (시각·보상은 예시 데이터, 컨셉 문서 4-4 절을 MVP 에 맞춤).
	  1단계 "첫 채굴":   출항하기 → 레이저 압력 게이지로 첫 파쇄 → 광석 조각 4개 수거        → 보상 50 크레딧
	  2단계 "첫 거래":   정거장 귀환·판매 → 레이저 강화 1회 무료                          → 보상 100 크레딧
	  3단계 "선장 되기": 첫 운송 계약 받기 → 성계 지도 열기(노을 성계의 해적 예고)          → 보상 150 크레딧 + "혜성" 꼬리 빛(꾸미기)
	목표 시각(설계): 0:10 출항, 0:45 이내 첫 파쇄, 3:00 이내 첫 판매, 3:30 이내 끝(밸런스 시뮬레이션: 약 1:00)
	단계 순서는 저장 데이터의 tutorial.step 번호와 묶여 있다(바꾸면 ProfileMigrations 에 이전 단계를 추가).
	건너뛰기로 끝낸 묶음은 보상이 없다(직접 해 본 단계만 보상).
]]

local StepFlow = require(script.Parent.Parent.Parent.Engine.Tutorial.StepFlow)
local Progression = require(script.Parent.Progression)

local steps: { StepFlow.StepDef } = {
	{ id = "launch", event = "launch", count = 1, textKey = "tut.launch", clientEvent = true, stage = 1 },
	{ id = "first_break", event = "break", count = 1, textKey = "tut.first_break", stage = 1 },
	{ id = "scoop", event = "collect", count = 4, textKey = "tut.scoop", stage = 1 },
	{ id = "sell", event = "sell", count = 1, textKey = "tut.sell", stage = 2 },
	{ id = "upgrade", event = "upgrade_power", count = 1, textKey = "tut.upgrade", stage = 2 },
	{ id = "contract", event = "contract_accept", count = 1, textKey = "tut.contract", stage = 3 },
	{
		id = "starmap",
		event = "open_starmap",
		count = 1,
		textKey = "tut.starmap",
		clientEvent = true,
		stage = 3,
	},
}

export type StageReward = { credits: number, trail: string? }

local stageRewards: { StageReward } = {
	{ credits = Progression.TUTORIAL_STAGE_REWARDS[1] },
	{ credits = Progression.TUTORIAL_STAGE_REWARDS[2] },
	{ credits = Progression.TUTORIAL_STAGE_REWARDS[3], trail = "comet" },
}

local stepIds: { string } = {}
for _, step in steps do
	table.insert(stepIds, step.id)
end

return table.freeze({
	steps = table.freeze(steps),
	stepIds = table.freeze(stepIds),
	stageRewards = table.freeze(stageRewards),
	stageNameKeys = table.freeze({ "tut.stage1", "tut.stage2", "tut.stage3" }),
	FREE_UPGRADE_STEP = "upgrade",
	FREE_UPGRADE_AXIS = "power",
	-- 튜토리얼 중 처음 깨는 노드: 압력 게이지 초록 칸을 넓게(성공 경험 우선)
	TUTORIAL_WINDOW_BONUS = 0.15,
})
