--!strict
--[[
	플레이어 저장 데이터(프로필) 모양과 기본값. 버전을 올리면 Data/Migrations 에 단계를 추가한다.
]]

local Cargo = require(script.Parent.Parent.Parent.Engine.Cargo.Cargo)
local DailyQuests = require(script.Parent.Parent.Parent.Engine.Rewards.DailyQuests)
local DailyReward = require(script.Parent.Parent.Parent.Engine.Rewards.DailyReward)
local Playtime = require(script.Parent.Parent.Parent.Engine.Rewards.Playtime)
local StepFlow = require(script.Parent.Parent.Parent.Engine.Tutorial.StepFlow)
local Table = require(script.Parent.Parent.Parent.Engine.Util.Table)
local Types = require(script.Parent.Parent.Parent.Engine.Types)

export type Profile = {
	version: number,
	credits: number,
	totalEarned: number,
	cargo: Types.Cargo,
	ships: { owned: { [string]: boolean }, equipped: string },
	upgrades: { [string]: number },
	zones: { unlocked: { [string]: boolean }, current: string },
	discovery: { [string]: number },
	daily: DailyReward.State,
	quests: DailyQuests.State,
	playtime: Playtime.State,
	tutorial: StepFlow.State,
	boosts: { [string]: number },
	cosmetics: { trail: string, unlocked: { [string]: boolean } },
	receipts: { string },
	stats: { collected: number, sold: number, bossHits: number, bossesCleared: number, sales: number },
	-- v2: 첫 세션 리텐션·분석
	onboarding: {
		funnel: { [string]: boolean }, -- 이미 보낸 온보딩 퍼널 단계(재접속해도 한 번만)
		stagesRewarded: { [string]: boolean }, -- "s1".."s3": 튜토리얼 묶음 보상 받음
	},
	sessions: {
		count: number,
		firstAt: number,
		lastAt: number,
		lastDay: number,
		daysPlayed: number,
		totalSeconds: number,
		longestSeconds: number,
		previousAt: number, -- v3: 이번 접속 바로 전 접속 시각(복귀 안내 창)
	},
	invites: { count: number, rewardedFrom: { [string]: boolean } }, -- 친구 초대(꾸미기 보상만)
	-- v3: 청소 배지(작은 목표) — 달성해서 보상을 받은 배지 id
	milestones: { done: { [string]: boolean } },
	welcome: { lastDay: number }, -- v3: 복귀 안내 창을 마지막으로 닫은 날
	settings: { language: string }, -- v3: "" = 기기 로캘 따라감, "ko" | "en" = 아이가 고른 언어
}

local ProfileTemplate = {}

-- v1: 첫 출시 모양 / v2: cosmetics.unlocked, onboarding, sessions, invites 추가(ProfileMigrations steps[1])
-- v3: milestones, stats.sales, sessions.previousAt, welcome, settings 추가(steps[2])
ProfileTemplate.VERSION = 3

function ProfileTemplate.new(): Profile
	return {
		version = ProfileTemplate.VERSION,
		credits = 0,
		totalEarned = 0,
		cargo = Cargo.new(),
		ships = { owned = { sparrow = true }, equipped = "sparrow" },
		upgrades = { radius = 0, capacity = 0, power = 0 },
		zones = { unlocked = { meadow = true }, current = "meadow" },
		discovery = {},
		daily = DailyReward.newState(),
		quests = DailyQuests.newState(),
		playtime = Playtime.newState(),
		tutorial = StepFlow.newState(),
		boosts = {},
		cosmetics = { trail = "default", unlocked = { default = true } },
		receipts = {},
		stats = { collected = 0, sold = 0, bossHits = 0, bossesCleared = 0, sales = 0 },
		onboarding = { funnel = {}, stagesRewarded = {} },
		sessions = {
			count = 0,
			firstAt = 0,
			lastAt = 0,
			lastDay = -1,
			daysPlayed = 0,
			totalSeconds = 0,
			longestSeconds = 0,
			previousAt = 0,
		},
		invites = { count = 0, rewardedFrom = {} },
		milestones = { done = {} },
		welcome = { lastDay = -1 },
		settings = { language = "" },
	}
end

function ProfileTemplate.copy(profile: Profile): Profile
	return Table.deepCopy(profile)
end

return ProfileTemplate
