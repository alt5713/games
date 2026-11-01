--!strict
--[[
	클라이언트로 보내는 프로필 요약(진행도·힌트·보상·보유 패스). 영수증 같은 내부 값은 보내지 않는다.
]]

local Levels = require(script.Parent.Parent.Levels)
local Progress = require(script.Parent.Progress)
local Retention = require(script.Parent.Retention)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Sandbox = require(script.Parent.Sandbox)
local Tuning = require(script.Parent.Config.Tuning)
local DailyQuests = require(script.Parent.DailyQuests)
local LoginRewards = require(script.Parent.LoginRewards)
local NextGoal = require(script.Parent.NextGoal)

export type Context = { now: number, passes: { [string]: boolean } }

local Snapshot = {}

function Snapshot.build(profile: ProfileTemplate.Profile, ctx: Context): { [string]: any }
	local levels = {}
	for _, level in Levels.list do
		local record = profile.levels[level.id]
		levels[level.id] = {
			unlocked = Progress.isUnlocked(profile, level.number),
			stars = if record then record.stars else 0,
			skipped = if record then record.skipped else false,
			bestTime = if record then record.bestTime else 0,
		}
	end
	local builds = {}
	for _, slot in Sandbox.SLOTS do
		local build = profile.sandbox.builds[slot]
		builds[slot] = if build then { title = build.name, pieces = #build.items } else nil
	end
	local daily = Progress.dailyLevel(math.floor(ctx.now / 86400))
	local week = Progress.weekIndex(ctx.now)
	return {
		levels = levels,
		totalStars = Progress.totalStars(profile),
		maxStars = Levels.count * 3,
		hints = {
			free = Progress.freeHintsLeft(profile, ctx.now),
			freeMax = Tuning.FREE_HINTS_PER_DAY,
			tokens = profile.hints.tokens,
			unlimited = ctx.passes.hint_unlimited == true,
		},
		skipTokens = profile.skipTokens,
		skip = {
			free = Progress.freeSkipsLeft(profile, ctx.now),
			freeMax = Tuning.FREE_SKIPS_PER_DAY,
			minSeconds = Tuning.FREE_SKIP_MIN_SECONDS,
		},
		daily = {
			levelId = daily.id,
			done = Progress.dailyDone(profile, ctx.now),
			streak = profile.daily.streak,
		},
		weekly = {
			week = week,
			levelId = Progress.weeklyLevel(week).id,
			bestTime = if profile.weekly.week == week then profile.weekly.bestTime / 10 else 0,
		},
		versus = { played = profile.versus.played, wins = profile.versus.wins },
		sandbox = { builds = builds, published = profile.sandbox.published },
		likes = profile.likes.received,
		skin = Progress.skinFor(profile, ctx.passes),
		passes = table.clone(ctx.passes),
		unlockedPieces = Progress.unlockedPieces(profile),
		tutorial = {
			step = profile.tutorial.step,
			total = Retention.TUTORIAL_STEPS,
			done = profile.tutorial.done,
			text = Retention.tutorialText(profile),
		},
		tutorialDone = profile.tutorial.done,
		invite = { rewarded = profile.invite.rewarded, referrals = profile.invite.referrals },
		unlocks = table.clone(profile.unlocks),
		quests = DailyQuests.view(profile, ctx.now),
		login = LoginRewards.view(profile, ctx.now),
		claimable = DailyQuests.claimable(profile, ctx.now)
			+ (if LoginRewards.available(profile, ctx.now) then 1 else 0),
		nextGoal = NextGoal.compute(profile, ctx.now),
	}
end

return Snapshot
