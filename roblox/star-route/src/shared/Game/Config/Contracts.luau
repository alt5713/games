--!strict
--[[
	화물 운송 계약 13개 (보상·수량은 예시 데이터).
	  deliver: 출발 정거장 게시판에서 받아 계약 화물을 싣고 도착 정거장에 내린다.
	  supply : 납품처 정거장 게시판에서 받아, 캐거나 산 물건을 가져다 준다.
	실패 벌칙 없음. bonusWithin 초 안에 끝내면 +25%. 끝낸 계약은 cooldownSeconds 뒤 다시 받을 수 있다.
	requiresZones: 이 성계가 열려 있어야 게시판에 보인다.
]]

local ContractBook = require(script.Parent.Parent.Parent.Engine.Contracts.ContractBook)

type ContractDef = ContractBook.ContractDef

local list: { ContractDef } = {
	{
		id = "c01_iron",
		kind = "supply",
		itemId = "iron_ore",
		amount = 6,
		to = "anchor_station",
		reward = 150,
		cooldownSeconds = 600,
	},
	{
		id = "c02_crystal",
		kind = "supply",
		itemId = "blue_crystal",
		amount = 10,
		to = "anchor_station",
		reward = 180,
		cooldownSeconds = 900,
	},
	{
		id = "c03_letters",
		kind = "deliver",
		itemId = "crate_letter",
		amount = 4,
		from = "anchor_station",
		to = "sunset_station",
		reward = 320,
		cooldownSeconds = 900,
		requiresZones = { "sunset" },
		bonusWithin = 240,
	},
	{
		id = "c04_medicine",
		kind = "deliver",
		itemId = "crate_medicine",
		amount = 5,
		from = "anchor_station",
		to = "sunset_station",
		reward = 480,
		cooldownSeconds = 1200,
		requiresZones = { "sunset" },
		bonusWithin = 300,
	},
	{
		id = "c05_copper",
		kind = "supply",
		itemId = "sunset_copper",
		amount = 12,
		to = "anchor_station",
		reward = 420,
		cooldownSeconds = 1200,
	},
	{
		id = "c06_ice",
		kind = "supply",
		itemId = "frost_ice",
		amount = 15,
		to = "sunset_station",
		reward = 380,
		cooldownSeconds = 1200,
		requiresZones = { "sunset" },
	},
	{
		id = "c07_seeds",
		kind = "deliver",
		itemId = "crate_seed",
		amount = 6,
		from = "sunset_station",
		to = "abyss_station",
		reward = 900,
		cooldownSeconds = 1500,
		requiresZones = { "abyss" },
		bonusWithin = 300,
	},
	{
		id = "c08_amber",
		kind = "supply",
		itemId = "star_amber",
		amount = 6,
		to = "sunset_station",
		reward = 700,
		cooldownSeconds = 1500,
		requiresZones = { "sunset" },
	},
	{
		id = "c09_beacon",
		kind = "deliver",
		itemId = "crate_beacon",
		amount = 4,
		from = "sunset_station",
		to = "anchor_station",
		reward = 650,
		cooldownSeconds = 1500,
		requiresZones = { "sunset" },
		bonusWithin = 300,
	},
	{
		id = "c10_opal",
		kind = "supply",
		itemId = "rainbow_opal",
		amount = 5,
		to = "abyss_station",
		reward = 800,
		cooldownSeconds = 1800,
		requiresZones = { "abyss" },
	},
	{
		id = "c11_medicine_far",
		kind = "deliver",
		itemId = "crate_medicine",
		amount = 8,
		from = "abyss_station",
		to = "anchor_station",
		reward = 1500,
		cooldownSeconds = 2400,
		requiresZones = { "abyss" },
		bonusWithin = 420,
	},
	{
		id = "c12_gold",
		kind = "supply",
		itemId = "meteor_gold",
		amount = 4,
		to = "anchor_station",
		reward = 1400,
		cooldownSeconds = 2400,
		requiresZones = { "sunset" },
	},
	{
		id = "c13_parts",
		kind = "supply",
		itemId = "repair_parts",
		amount = 8,
		to = "abyss_station",
		reward = 1100,
		cooldownSeconds = 1800,
		requiresZones = { "abyss" },
	},
}

local byId: { [string]: ContractDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, "duplicate contract " .. def.id)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	MAX_ACTIVE = 2,
	TUTORIAL_CONTRACT = "c01_iron",
})
