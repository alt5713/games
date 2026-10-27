--!strict
--[[
	업그레이드 3축 (예시 데이터).
	  radius   흡입 반경 +1 / 레벨
	  capacity 탱크 용량 +6 / 레벨
	  power    흡입 힘 +0.2 / 레벨 (5레벨마다 한 단계 큰 물체를 빨아들일 수 있음)
	레벨 상한 = min(축 maxLevel, 현재 배 upgradeCap).
]]

local Types = require(script.Parent.Parent.Parent.Engine.Types)

local list: { Types.UpgradeAxis } = {
	{ id = "radius", nameKey = "upgrade.radius", maxLevel = 25, baseCost = 50, growth = 1.28, perLevel = 1 },
	{
		id = "capacity",
		nameKey = "upgrade.capacity",
		maxLevel = 25,
		baseCost = 60,
		growth = 1.3,
		perLevel = 6,
	},
	{ id = "power", nameKey = "upgrade.power", maxLevel = 25, baseCost = 80, growth = 1.32, perLevel = 0.2 },
}

local byId: { [string]: Types.UpgradeAxis } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
})
