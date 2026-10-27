--!strict
--[[
	플레이어 저장 데이터(프로필) 모양과 기본값. 버전을 올리면 ProfileMigrations 에 단계를 추가한다.
	이름(ships/upgrades/zones/cargo/credits/receipts …)은 엔진 함수가 기대하는 모양을 그대로 따른다.
]]

local Engine = script.Parent.Parent.Parent.Engine
local Cargo = require(Engine.Cargo.Cargo)
local ContractBook = require(Engine.Contracts.ContractBook)
local DailyQuests = require(Engine.Rewards.DailyQuests)
local DailyReward = require(Engine.Rewards.DailyReward)
local Playtime = require(Engine.Rewards.Playtime)
local StepFlow = require(Engine.Tutorial.StepFlow)
local Table = require(Engine.Util.Table)
local Types = require(Engine.Types)

export type Stats = {
	mined: number, -- 깬 노드 수
	collected: number, -- 수거한 조각 수
	sold: number, -- 판 개수
	tradeVolume: number, -- 총 거래액(순위표): 판매액 + 계약 보상, 되판 교역품은 이익만
	contractsDone: number,
	warps: number,
	raidHits: number,
	raidsWon: number,
}

export type Profile = {
	version: number,
	credits: number,
	totalEarned: number,
	fuel: number,
	cargo: Types.Cargo,
	cargoCost: { [string]: number }, -- 교역품 매입 원가(되팔 때 이익만 거래액에 넣기 위해)
	ships: { owned: { [string]: boolean }, equipped: string },
	upgrades: { [string]: number },
	zones: { unlocked: { [string]: boolean }, current: string },
	discovery: { [string]: number },
	lastPrices: { [string]: { [string]: number } }, -- 마지막으로 본 정거장 시세
	lastPricesAt: { [string]: number },
	contracts: ContractBook.State,
	daily: DailyReward.State,
	quests: DailyQuests.State,
	playtime: Playtime.State,
	tutorial: StepFlow.State,
	boosts: { [string]: number },
	cosmetics: { trail: string },
	receipts: { string },
	stats: Stats,
}

local ProfileTemplate = {}

ProfileTemplate.VERSION = 1
ProfileTemplate.START_FUEL = 90

function ProfileTemplate.new(): Profile
	return {
		version = ProfileTemplate.VERSION,
		credits = 0,
		totalEarned = 0,
		fuel = ProfileTemplate.START_FUEL,
		cargo = Cargo.new(),
		cargoCost = {},
		ships = { owned = { sparrow = true }, equipped = "sparrow" },
		upgrades = { power = 0, capacity = 0, radius = 0 },
		zones = { unlocked = { anchor = true }, current = "anchor" },
		discovery = {},
		lastPrices = {},
		lastPricesAt = {},
		contracts = ContractBook.newState(),
		daily = DailyReward.newState(),
		quests = DailyQuests.newState(),
		playtime = Playtime.newState(),
		tutorial = StepFlow.newState(),
		boosts = {},
		cosmetics = { trail = "default" },
		receipts = {},
		stats = {
			mined = 0,
			collected = 0,
			sold = 0,
			tradeVolume = 0,
			contractsDone = 0,
			warps = 0,
			raidHits = 0,
			raidsWon = 0,
		},
	}
end

function ProfileTemplate.copy(profile: Profile): Profile
	return Table.deepCopy(profile)
end

return ProfileTemplate
