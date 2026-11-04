--!strict
--[[
	첫 5분 튜토리얼 3단계 (시각·보상은 예시 데이터, 컨셉 문서 9-2 절).
	  1단계 "빨아들이기": 출발 버튼 → 별가루 5개 흡입                       → 보상 20 크레딧
	  2단계 "팔고 강화하기": 탱크 가득 → 정거장에서 판매 → 흡입 힘 업그레이드(무료) → 보상 40 크레딧
	  3단계 "탐험하기": 큰 물체(2단계) 흡입 → 성계 지도 열기                → 보상 60 크레딧 + "탐험가" 꼬리 빛(꾸미기)
	목표 시각(설계): 0:30 첫 흡입, 2:00 탱크 가득, 2:45 첫 판매, 3:00 첫 업그레이드, 3:30 큰 물체, 5:00 이내 끝
	단계 순서는 저장 데이터의 tutorial.step 번호와 묶여 있다(바꾸면 ProfileMigrations 에 이전 단계를 추가).
	건너뛰기로 끝낸 묶음은 보상이 없다(직접 해 본 단계만 보상).
]]

local StepFlow = require(script.Parent.Parent.Parent.Engine.Tutorial.StepFlow)
local Progression = require(script.Parent.Progression)

local steps: { StepFlow.StepDef } = {
	{ id = "launch", event = "launch", count = 1, textKey = "tut.launch", clientEvent = true, stage = 1 },
	{ id = "first_suck", event = "collect", count = 5, textKey = "tut.first_suck", stage = 1 },
	{ id = "fill_tank", event = "tank_full", count = 1, textKey = "tut.fill_tank", stage = 2 },
	{ id = "sell", event = "sell", count = 1, textKey = "tut.sell", stage = 2 },
	{ id = "upgrade", event = "upgrade_power", count = 1, textKey = "tut.upgrade", stage = 2 },
	{ id = "big_item", event = "collect_tier2", count = 1, textKey = "tut.big_item", stage = 3 },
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
	{ credits = Progression.TUTORIAL_STAGE_REWARDS[3], trail = "explorer" },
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
	-- 튜토리얼 동안 첫 업그레이드 1회 무료
	FREE_UPGRADE_STEP = "upgrade",
})
