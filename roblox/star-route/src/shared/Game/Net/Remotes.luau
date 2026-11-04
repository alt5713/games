--!strict
--[[
	RemoteEvent 목록과 요청별 인자 검증·레이트 리밋.
	서버(재사용하는 A 의 NetService)가 ReplicatedStorage.Remotes 아래에 만들고 클라이언트는 기다려 쓴다.
	RemoteFunction 은 쓰지 않는다(서버가 클라이언트 응답을 기다리지 않도록).
	모든 인자는 허용 목록·범위로 검증한다(아이템·배·성계·계약 id 는 설정 표에 있는 것만).
]]

local Engine = script.Parent.Parent.Parent.Engine
local Validate = require(Engine.Security.Validate)

local Config = script.Parent.Parent.Config
local Contracts = require(Config.Contracts)
local Daily = require(Config.Daily)
local Items = require(Config.Items)
local Monetization = require(Config.Monetization)
local Ships = require(Config.Ships)
local Systems = require(Config.Systems)
local Upgrades = require(Config.Upgrades)

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

Remotes.ToServer = table.freeze({
	Board = "Board",
	LaserStart = "LaserStart",
	LaserStop = "LaserStop",
	SellItem = "SellItem",
	SellAll = "SellAll",
	BuyGood = "BuyGood",
	Refuel = "Refuel",
	BuyUpgrade = "BuyUpgrade",
	BuyShip = "BuyShip",
	EquipShip = "EquipShip",
	UnlockZone = "UnlockZone",
	Warp = "Warp",
	AcceptContract = "AcceptContract",
	DeliverContract = "DeliverContract",
	AbandonContract = "AbandonContract",
	ClaimDaily = "ClaimDaily",
	ClaimQuest = "ClaimQuest",
	ClaimPlaytime = "ClaimPlaytime",
	TutorialEvent = "TutorialEvent",
	SkipTutorial = "SkipTutorial",
	SetTrail = "SetTrail",
	PromptPurchase = "PromptPurchase",
	RequestSync = "RequestSync",
	-- Quality Phase 5: 복귀 안내 창 닫기, 언어 저장
	AckWelcome = "AckWelcome",
	SetLanguage = "SetLanguage",
})

Remotes.ToClient = table.freeze({
	StateSync = "StateSync",
	Notify = "Notify",
	Effect = "Effect",
	LaserResult = "LaserResult",
	RaidState = "RaidState",
	Leaderboard = "Leaderboard",
})

export type Rule = {
	args: { Validate.Validator },
	capacity: number,
	refill: number,
}

local tutorialEvents = { launch = true, open_starmap = true }
local purchasable: { [string]: boolean } = {}
for _, pass in Monetization.allPasses do
	purchasable[pass.key] = true
end
for _, product in Monetization.products do
	purchasable[product.key] = true
end
local sellable: { [string]: boolean } = {}
local goods: { [string]: boolean } = {}
for _, def in Items.list do
	if def.kind ~= "contract" then
		sellable[def.id] = true
	end
	if def.kind == "good" then
		goods[def.id] = true
	end
end

-- 노드·해적 키: "site:slot:gen" 또는 "pirate:n" 모양만(영문·숫자·_·: 48자 이하)
local function targetKey(): Validate.Validator
	local base = Validate.string(48)
	return function(value)
		local ok, clean = base(value)
		if not ok or not string.match(clean, "^[%w_:]+$") then
			return false, nil
		end
		return true, clean
	end
end

-- 없어도 되는 인자(nil 이면 통과). 시세 확인 값처럼 옛 클라이언트가 안 보낼 수 있는 것
local function optional(validator: Validate.Validator): Validate.Validator
	return function(value)
		if value == nil then
			return true, nil
		end
		return validator(value)
	end
end

-- 화면에서 본 1개 값(시세 확인, 동시 거래 경합 방지)
local QUOTE = optional(Validate.number(1, 10 ^ 7, true))

Remotes.Rules = table.freeze({
	Board = { args = {}, capacity = 3, refill = 1 },
	LaserStart = { args = { targetKey() }, capacity = 8, refill = 4 },
	LaserStop = { args = {}, capacity = 8, refill = 4 },
	SellItem = {
		args = { Validate.oneOf(sellable), Validate.number(1, 999, true), QUOTE },
		capacity = 8,
		refill = 3,
	},
	SellAll = { args = {}, capacity = 4, refill = 1 },
	BuyGood = {
		args = { Validate.oneOf(goods), Validate.number(1, 200, true), QUOTE },
		capacity = 6,
		refill = 2,
	},
	Refuel = { args = {}, capacity = 3, refill = 1 },
	BuyUpgrade = { args = { Validate.oneOf(Upgrades.byId) }, capacity = 8, refill = 4 },
	BuyShip = { args = { Validate.oneOf(Ships.byId) }, capacity = 3, refill = 1 },
	EquipShip = { args = { Validate.oneOf(Ships.byId) }, capacity = 3, refill = 1 },
	UnlockZone = { args = { Validate.oneOf(Systems.byId) }, capacity = 3, refill = 1 },
	Warp = { args = { Validate.oneOf(Systems.byId) }, capacity = 2, refill = 0.3 },
	AcceptContract = { args = { Validate.oneOf(Contracts.byId) }, capacity = 4, refill = 1 },
	DeliverContract = { args = { Validate.oneOf(Contracts.byId) }, capacity = 4, refill = 1 },
	AbandonContract = { args = { Validate.oneOf(Contracts.byId) }, capacity = 4, refill = 1 },
	ClaimDaily = { args = {}, capacity = 2, refill = 0.2 },
	ClaimQuest = { args = { Validate.number(1, Daily.QUESTS_PER_DAY, true) }, capacity = 4, refill = 1 },
	ClaimPlaytime = { args = {}, capacity = 2, refill = 0.2 },
	TutorialEvent = { args = { Validate.oneOf(tutorialEvents) }, capacity = 4, refill = 1 },
	SkipTutorial = { args = {}, capacity = 2, refill = 0.2 },
	SetTrail = { args = { Validate.oneOf(Monetization.trails) }, capacity = 3, refill = 1 },
	PromptPurchase = { args = { Validate.oneOf(purchasable) }, capacity = 3, refill = 0.5 },
	RequestSync = { args = {}, capacity = 3, refill = 0.5 },
	AckWelcome = { args = {}, capacity = 2, refill = 0.2 },
	SetLanguage = { args = { Validate.oneOf({ ko = true, en = true }) }, capacity = 3, refill = 0.5 },
} :: { [string]: Rule })

return table.freeze(Remotes)
