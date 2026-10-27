--!strict
--[[
	첫 5분 튜토리얼 (시각은 예시 데이터, 컨셉 문서 9-2 절).
	0:00 출발 버튼 → 0:30 첫 흡입 → 1:30 새 발견 → 2:00 탱크 가득 → 2:45 첫 판매
	→ 3:00 첫 업그레이드 무료 → 3:30 큰 물체 흡입 → 4:30 성계 지도·오늘의 의뢰
]]

local StepFlow = require(script.Parent.Parent.Parent.Engine.Tutorial.StepFlow)

local steps: { StepFlow.StepDef } = {
	{ id = "launch", event = "launch", count = 1, textKey = "tut.launch", clientEvent = true },
	{ id = "first_suck", event = "collect", count = 5, textKey = "tut.first_suck" },
	{ id = "fill_tank", event = "tank_full", count = 1, textKey = "tut.fill_tank" },
	{ id = "sell", event = "sell", count = 1, textKey = "tut.sell" },
	{ id = "upgrade", event = "upgrade_power", count = 1, textKey = "tut.upgrade" },
	{ id = "big_item", event = "collect_tier2", count = 1, textKey = "tut.big_item" },
	{ id = "starmap", event = "open_starmap", count = 1, textKey = "tut.starmap", clientEvent = true },
}

return table.freeze({
	steps = table.freeze(steps),
	-- 튜토리얼 동안 첫 업그레이드 1회 무료
	FREE_UPGRADE_STEP = "upgrade",
})
