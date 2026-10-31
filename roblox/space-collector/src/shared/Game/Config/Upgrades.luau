--!strict
--[[
	업그레이드 3축 (예시 데이터).
	  radius   흡입 반경 +1 / 레벨
	  capacity 탱크 용량 +6 / 레벨
	  power    흡입 힘 +0.2 / 레벨 (5레벨마다 한 단계 큰 물체를 빨아들일 수 있음)
	레벨 상한 = min(축 maxLevel, 현재 배 upgradeCap).
	비용 = baseCost × 1.45^레벨. 성장률은 Phase 3 시뮬레이션(scripts/simulate.luau)으로 정했다:
	1.28~1.32 였을 때 참새호 업그레이드 15개를 5분 만에 다 사고 토끼호까지 5분 넘게 살 게 없었다.
]]

local Types = require(script.Parent.Parent.Parent.Engine.Types)
local Progression = require(script.Parent.Progression)

-- 숫자는 Config/Progression(진행 곡선 한곳 모음)에서 읽는다
local function axis(id: Types.UpgradeAxisId, nameKey: string): Types.UpgradeAxis
	return {
		id = id,
		nameKey = nameKey,
		maxLevel = Progression.UPGRADE_MAX_LEVEL,
		baseCost = (Progression.UPGRADE_BASE :: any)[id],
		growth = Progression.UPGRADE_GROWTH,
		perLevel = (Progression.UPGRADE_PER_LEVEL :: any)[id],
	}
end

local list: { Types.UpgradeAxis } = {
	axis("radius", "upgrade.radius"),
	axis("capacity", "upgrade.capacity"),
	axis("power", "upgrade.power"),
}

local byId: { [string]: Types.UpgradeAxis } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
})
