--!strict
--[[
	RemoteEvent 목록과 요청별 인자 검증·레이트 리밋.
	서버가 ReplicatedStorage.Remotes 아래에 만들고 클라이언트는 기다려 쓴다.
	RemoteFunction 은 쓰지 않는다(서버가 클라이언트 응답을 기다리지 않도록).
]]

local Engine = script.Parent.Parent.Parent.Engine
local Validate = require(Engine.Security.Validate)

local Config = script.Parent.Parent.Config
local Daily = require(Config.Daily)
local Monetization = require(Config.Monetization)
local Ships = require(Config.Ships)
local Upgrades = require(Config.Upgrades)
local Zones = require(Config.Zones)

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

Remotes.ToServer = table.freeze({
	Board = "Board",
	SetSuction = "SetSuction",
	Sell = "Sell",
	BuyUpgrade = "BuyUpgrade",
	BuyShip = "BuyShip",
	EquipShip = "EquipShip",
	UnlockZone = "UnlockZone",
	Warp = "Warp",
	ClaimDaily = "ClaimDaily",
	ClaimQuest = "ClaimQuest",
	ClaimPlaytime = "ClaimPlaytime",
	TutorialEvent = "TutorialEvent",
	SkipTutorial = "SkipTutorial",
	SetTrail = "SetTrail",
	PromptPurchase = "PromptPurchase",
	RequestSync = "RequestSync",
	AckWelcome = "AckWelcome", -- Quality Phase 5: 복귀 안내 창 닫기(오늘은 다시 안 띄움)
	SetLanguage = "SetLanguage", -- Quality Phase 5: 고른 언어 저장("auto" | "ko" | "en")
})

Remotes.ToClient = table.freeze({
	StateSync = "StateSync",
	Notify = "Notify",
	Effect = "Effect",
	BossState = "BossState",
	Leaderboard = "Leaderboard",
})

export type Rule = {
	args: { Validate.Validator },
	capacity: number,
	refill: number,
}

local tutorialEvents = { launch = true, open_starmap = true }
local languageChoices = { auto = true, ko = true, en = true }
local purchasable: { [string]: boolean } = {}
for _, pass in Monetization.allPasses do
	purchasable[pass.key] = true
end
for _, product in Monetization.products do
	purchasable[product.key] = true
end

Remotes.Rules = table.freeze({
	Board = { args = {}, capacity = 3, refill = 1 },
	SetSuction = { args = { Validate.boolean() }, capacity = 10, refill = 5 },
	Sell = { args = {}, capacity = 4, refill = 1 },
	BuyUpgrade = { args = { Validate.oneOf(Upgrades.byId) }, capacity = 8, refill = 4 },
	BuyShip = { args = { Validate.oneOf(Ships.byId) }, capacity = 3, refill = 1 },
	EquipShip = { args = { Validate.oneOf(Ships.byId) }, capacity = 3, refill = 1 },
	UnlockZone = { args = { Validate.oneOf(Zones.byId) }, capacity = 3, refill = 1 },
	Warp = { args = { Validate.oneOf(Zones.byId) }, capacity = 2, refill = 0.3 },
	ClaimDaily = { args = {}, capacity = 2, refill = 0.2 },
	ClaimQuest = { args = { Validate.number(1, Daily.QUESTS_PER_DAY, true) }, capacity = 4, refill = 1 },
	ClaimPlaytime = { args = {}, capacity = 2, refill = 0.2 },
	TutorialEvent = { args = { Validate.oneOf(tutorialEvents) }, capacity = 4, refill = 1 },
	SkipTutorial = { args = {}, capacity = 2, refill = 0.2 },
	SetTrail = { args = { Validate.oneOf(Monetization.trails) }, capacity = 3, refill = 1 },
	PromptPurchase = { args = { Validate.oneOf(purchasable) }, capacity = 3, refill = 0.5 },
	RequestSync = { args = {}, capacity = 3, refill = 0.5 },
	AckWelcome = { args = {}, capacity = 2, refill = 0.2 },
	SetLanguage = { args = { Validate.oneOf(languageChoices) }, capacity = 3, refill = 0.3 },
} :: { [string]: Rule })

return table.freeze(Remotes)
