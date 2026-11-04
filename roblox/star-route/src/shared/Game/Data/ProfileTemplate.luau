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

export type Sessions = {
	count: number,
	firstAt: number,
	lastAt: number,
	lastDay: number,
	daysPlayed: number,
	totalSeconds: number,
	longestSeconds: number,
	previousAt: number, -- v4: 이번 접속 바로 전 접속 시각(복귀 안내 "며칠 만에 왔어요")
}

export type RaidState = {
	protectionLeft: number, -- 신규 유저 보호 남은 플레이 시간(초). 0 보다 크면 해적이 화물을 못 가져감
	rewardDay: number, -- rewardsToday 를 센 날(Day.index)
	rewardsToday: number, -- 오늘 보상을 받은 습격 수(하루 상한)
	plundered: number, -- 지금까지 해적에게 빼앗긴 광석 수(통계)
	recovered: number, -- 습격을 막아 되찾은 광석 수(통계)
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
	cosmetics: { trail: string, unlocked: { [string]: boolean } },
	receipts: { string },
	stats: Stats,
	-- v2: 접속 기록(재방문·분석) + 해적 습격 보호·보상 상한
	sessions: Sessions,
	raid: RaidState,
	-- v3: 첫 세션 리텐션(튜토리얼 묶음 보상·온보딩 퍼널)·친구 초대(꾸미기만)
	onboarding: {
		funnel: { [string]: boolean }, -- 이미 보낸 온보딩 퍼널 단계(재접속해도 한 번만)
		stagesRewarded: { [string]: boolean }, -- "s1".."s3": 튜토리얼 묶음 보상 받음
	},
	invites: { count: number, rewardedFrom: { [string]: boolean } },
	-- v4: 항해 배지(Config/Progression.MILESTONES)·복귀 안내 창·설정(언어)
	milestones: { done: { [string]: boolean } },
	welcome: { lastShownDay: number }, -- 복귀 안내 창을 마지막으로 보여 준 날(하루 한 번)
	settings: { language: string }, -- "" = 자동(Roblox 로캘), "ko" | "en"
}

local ProfileTemplate = {}

-- v1: 첫 MVP 모양 / v2: sessions, raid 추가(steps[1]) / v3: cosmetics.unlocked, onboarding, invites 추가(steps[2])
-- v4: milestones, welcome, settings, sessions.previousAt 추가(steps[3], Quality Phase 4·5)
ProfileTemplate.VERSION = 4
ProfileTemplate.START_FUEL = 90
ProfileTemplate.NEW_PLAYER_PROTECTION = 20 * 60 -- 신규 유저 해적 보호(플레이 시간 초, 예시 데이터)

function ProfileTemplate.newSessions(): Sessions
	return {
		count = 0,
		firstAt = 0,
		lastAt = 0,
		lastDay = -1,
		daysPlayed = 0,
		totalSeconds = 0,
		longestSeconds = 0,
		previousAt = 0,
	}
end

function ProfileTemplate.newRaid(protection: number): RaidState
	return { protectionLeft = protection, rewardDay = -1, rewardsToday = 0, plundered = 0, recovered = 0 }
end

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
		cosmetics = { trail = "default", unlocked = { default = true } },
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
		sessions = ProfileTemplate.newSessions(),
		raid = ProfileTemplate.newRaid(ProfileTemplate.NEW_PLAYER_PROTECTION),
		onboarding = { funnel = {}, stagesRewarded = {} },
		invites = { count = 0, rewardedFrom = {} },
		milestones = { done = {} },
		welcome = { lastShownDay = -1 },
		settings = { language = "" },
	}
end

function ProfileTemplate.copy(profile: Profile): Profile
	return Table.deepCopy(profile)
end

return ProfileTemplate
