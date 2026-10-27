--!strict
--[[
	업그레이드 3축 (예시 데이터). 엔진 축 이름을 C 의미로 쓴다.
	  power    채굴 레이저 +0.2 / 단계 (노드 단단함 이상이어야 깰 수 있고, 높을수록 초록 칸이 넓어짐)
	  capacity 화물칸 +6 / 단계
	  radius   조각 수거 범위 +1.5 / 단계
	단계 상한 = min(축 maxLevel, 지금 배 upgradeCap) → 더 큰 배가 있어야 더 올릴 수 있다.
	업그레이드는 로벅스로 팔지 않는다.
]]

local Types = require(script.Parent.Parent.Parent.Engine.Types)

local list: { Types.UpgradeAxis } = {
	{ id = "power", nameKey = "upgrade.power", maxLevel = 25, baseCost = 70, growth = 1.33, perLevel = 0.2 },
	{
		id = "capacity",
		nameKey = "upgrade.capacity",
		maxLevel = 25,
		baseCost = 55,
		growth = 1.3,
		perLevel = 6,
	},
	{
		id = "radius",
		nameKey = "upgrade.radius",
		maxLevel = 25,
		baseCost = 40,
		growth = 1.27,
		perLevel = 1.5,
	},
}

local byId: { [string]: Types.UpgradeAxis } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
})
