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
	cosmetics: { trail: string },
	receipts: { string },
	stats: { collected: number, sold: number, bossHits: number, bossesCleared: number },
}

local ProfileTemplate = {}

ProfileTemplate.VERSION = 1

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
		cosmetics = { trail = "default" },
		receipts = {},
		stats = { collected = 0, sold = 0, bossHits = 0, bossesCleared = 0 },
	}
end

function ProfileTemplate.copy(profile: Profile): Profile
	return Table.deepCopy(profile)
end

return ProfileTemplate
