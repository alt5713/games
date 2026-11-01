--!strict
--[[
	채굴 노드(소행성 바위) 8종 (예시 데이터).
	hardness: 필요한 레이저 힘. pressureWindow: 압력 게이지 초록 칸(0..1). 단단할수록 칸이 좁다.
	yields: 깨면 나오는 조각. 희귀 광석은 희귀 노드에서만 나온다(장소별 등장 가중치는 Config/Sites).
	정의는 엔진 MiningNode.validate 로 검사한다(Content 테스트).
]]

local GameTypes = require(script.Parent.Parent.GameTypes)
local Progression = require(script.Parent.Progression)

type NodeDef = GameTypes.NodeDef

local list: { NodeDef } = {
	{
		id = "rock_iron",
		nameKey = "node.rock_iron",
		rarity = "common",
		hardness = Progression.NODE_HARDNESS.common,
		pressureWindow = { 0.5, 0.9 },
		yields = { { itemId = "iron_ore", min = 3, max = 5 } },
		respawnSeconds = 18,
		color = { 120, 120, 130 },
		size = 7,
	},
	{
		id = "rock_blue",
		nameKey = "node.rock_blue",
		rarity = "common",
		hardness = Progression.NODE_HARDNESS.common,
		pressureWindow = { 0.55, 0.9 },
		yields = { { itemId = "blue_crystal", min = 2, max = 4 }, { itemId = "iron_ore", min = 0, max = 1 } },
		respawnSeconds = 20,
		color = { 70, 110, 170 },
		size = 7,
	},
	{
		id = "rock_copper",
		nameKey = "node.rock_copper",
		rarity = "uncommon",
		hardness = Progression.NODE_HARDNESS.uncommon,
		pressureWindow = { 0.6, 0.85 },
		yields = { { itemId = "sunset_copper", min = 2, max = 3 } },
		respawnSeconds = 28,
		color = { 170, 100, 70 },
		size = 8,
	},
	{
		id = "rock_ice",
		nameKey = "node.rock_ice",
		rarity = "uncommon",
		hardness = Progression.NODE_HARDNESS.uncommon,
		pressureWindow = { 0.6, 0.85 },
		yields = { { itemId = "frost_ice", min = 3, max = 4 } },
		respawnSeconds = 28,
		color = { 170, 210, 235 },
		size = 8,
	},
	{
		id = "rock_amber",
		nameKey = "node.rock_amber",
		rarity = "rare",
		hardness = Progression.NODE_HARDNESS.rare,
		pressureWindow = { 0.65, 0.84 },
		yields = { { itemId = "star_amber", min = 1, max = 3 } },
		respawnSeconds = 45,
		color = { 200, 150, 60 },
		size = 8,
	},
	{
		id = "rock_opal",
		nameKey = "node.rock_opal",
		rarity = "rare",
		hardness = Progression.NODE_HARDNESS.rare,
		pressureWindow = { 0.66, 0.84 },
		yields = {
			{ itemId = "rainbow_opal", min = 1, max = 2 },
			{ itemId = "blue_crystal", min = 0, max = 2 },
		},
		respawnSeconds = 45,
		color = { 170, 130, 210 },
		size = 7,
	},
	{
		id = "rock_gold",
		nameKey = "node.rock_gold",
		rarity = "epic",
		hardness = Progression.NODE_HARDNESS.epic,
		pressureWindow = { 0.7, 0.84 },
		yields = { { itemId = "meteor_gold", min = 1, max = 2 } },
		respawnSeconds = 70,
		color = { 210, 175, 70 },
		size = 9,
	},
	{
		id = "rock_pearl",
		nameKey = "node.rock_pearl",
		rarity = "legendary",
		hardness = Progression.NODE_HARDNESS.legendary,
		pressureWindow = { 0.72, 0.84 },
		yields = { { itemId = "void_pearl", min = 1, max = 1 }, { itemId = "star_amber", min = 0, max = 1 } },
		respawnSeconds = 120,
		color = { 90, 60, 150 },
		size = 9,
	},
}

local byId: { [string]: NodeDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, "duplicate node " .. def.id)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
})
