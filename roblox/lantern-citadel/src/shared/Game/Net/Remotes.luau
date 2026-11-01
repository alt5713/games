--!strict
--[[
	RemoteEvent 목록과 요청별 인자 검증·레이트 리밋.
	서버가 ReplicatedStorage.Remotes 아래에 만들고 클라이언트는 기다려 쓴다.
	RemoteFunction 은 쓰지 않는다(서버가 클라이언트 응답을 기다리지 않도록).

	클라이언트는 "무엇을 하고 싶은지"만 보낸다. 맞았는지·얼마나 아픈지·누구를 때렸는지는 보내지 않는다
	(히트 판정은 서버가 캐릭터 위치로 계산).
]]

local Shared = script.Parent.Parent.Parent
local Validate = require(Shared.Engine.Security.Validate)

local Game = script.Parent.Parent
local Cosmetics = require(Game.Config.Cosmetics)
local DailyQuests = require(Game.DailyQuests)
local Monetization = require(Game.Config.Monetization)

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

Remotes.ToServer = table.freeze({
	RequestSync = "RequestSync",
	Action = "Action",
	Guard = "Guard",
	LevelUp = "LevelUp",
	BankEmbers = "BankEmbers",
	PlaceSign = "PlaceSign",
	RemoveSign = "RemoveSign",
	Summon = "Summon",
	LeaveParty = "LeaveParty",
	SelectSlot = "SelectSlot",
	Equip = "Equip",
	PromptPurchase = "PromptPurchase",
	RequestRanking = "RequestRanking",
	SetPvp = "SetPvp",
	DuelRequest = "DuelRequest",
	DuelRespond = "DuelRespond",
	ClaimQuest = "ClaimQuest", -- 품질 Phase 5: 일일 퀘스트 보상 받기(번호만, 진행은 서버가 셈)
	EmberWish = "EmberWish", -- 품질 Phase 6: 불씨 소원(게임 재화 뽑기, 기본 꺼짐) — 인자 없음, 난수·차감은 서버
})

Remotes.ToClient = table.freeze({
	StateSync = "StateSync",
	Notify = "Notify",
	BossCue = "BossCue",
	CombatFx = "CombatFx",
	Ranking = "Ranking",
	LanternMenu = "LanternMenu",
	Signs = "Signs",
	Duel = "Duel",
})

Remotes.ACTIONS = table.freeze({ light = true, heavy = true, roll = true, parry = true, flask = true })

export type Rule = {
	args: { Validate.Validator },
	capacity: number,
	refill: number,
}

local purchasable: { [string]: boolean } = {}
-- 꺼 둔 상품(enabled = false)은 구매 요청 자체를 받지 않는다(품질 Phase 6)
for _, pass in Monetization.passes do
	if Monetization.isEnabled(pass) then
		purchasable[pass.key] = true
	end
end
for _, product in Monetization.products do
	if Monetization.isEnabled(product) then
		purchasable[product.key] = true
	end
end

local cosmeticKeys: { [string]: boolean } = {}
for _, item in Cosmetics.list do
	cosmeticKeys[item.key] = true
end

local userId = Validate.number(1, 2 ^ 53, true)

Remotes.Rules = table.freeze({
	RequestSync = { args = {}, capacity = 3, refill = 0.5 },
	-- 전투 입력: 1초에 8번까지(약공격 연타 + 구르기 + 패리를 넉넉히 덮는 값)
	Action = { args = { Validate.oneOf(Remotes.ACTIONS) }, capacity = 10, refill = 8 },
	Guard = { args = { Validate.boolean() }, capacity = 10, refill = 8 },
	LevelUp = { args = {}, capacity = 4, refill = 1 },
	BankEmbers = { args = {}, capacity = 3, refill = 0.5 },
	PlaceSign = { args = {}, capacity = 3, refill = 0.3 },
	RemoveSign = { args = {}, capacity = 3, refill = 0.3 },
	Summon = { args = { userId }, capacity = 3, refill = 0.3 },
	LeaveParty = { args = {}, capacity = 3, refill = 0.3 },
	SelectSlot = { args = { Validate.number(1, Monetization.EXTRA_SLOTS, true) }, capacity = 3, refill = 0.3 },
	Equip = {
		args = { Validate.oneOf(Cosmetics.CATEGORIES), Validate.oneOf(cosmeticKeys) },
		capacity = 5,
		refill = 1,
	},
	PromptPurchase = { args = { Validate.oneOf(purchasable) }, capacity = 3, refill = 0.5 },
	RequestRanking = { args = {}, capacity = 3, refill = 0.3 },
	SetPvp = { args = { Validate.boolean() }, capacity = 3, refill = 0.2 },
	DuelRequest = { args = { userId }, capacity = 3, refill = 0.2 },
	DuelRespond = { args = { userId, Validate.boolean() }, capacity = 3, refill = 0.5 },
	ClaimQuest = { args = { Validate.number(1, DailyQuests.COUNT, true) }, capacity = 3, refill = 0.5 },
	EmberWish = { args = {}, capacity = 2, refill = 0.2 },
} :: { [string]: Rule })

return table.freeze(Remotes)
