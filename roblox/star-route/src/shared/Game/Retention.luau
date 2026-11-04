--!strict
--[[
	재방문(리텐션) 화면용 계산(순수). 서버 Snapshot 이 계산해 보내고 클라이언트는 그리기만 한다.
	  - welcome: 하루 이상 지나 다시 왔을 때 한 번 띄우는 "다시 왔네요" 창의 내용
	  - dailyPanel: HUD 의 작은 "오늘" 패널(출석 1줄 + 오늘의 의뢰 3줄 + 10분 비행 상자 1줄, 진행 막대)
]]

local Engine = script.Parent.Parent.Engine
local DailyReward = require(Engine.Rewards.DailyReward)
local Day = require(Engine.Util.Day)
local Playtime = require(Engine.Rewards.Playtime)

local Config = script.Parent.Config
local Daily = require(Config.Daily)

local Actions = require(script.Parent.Actions)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

export type Welcome = {
	days: number, -- 며칠 만에 왔는지(1 이상)
	streakKept: boolean, -- 출석 연속이 이어지는지(어제 받았으면)
	nextStreak: number,
	loginCredits: number, -- 오늘 받을 출석 보상
	canClaim: boolean,
	questCount: number,
	featuredSite: string, -- 오늘의 광맥(희귀 바위 3배 장소)
	demandStation: string, -- 오늘의 수요(한 정거장 한 광석 +40%)
	demandItem: string,
}

export type PanelRow = {
	kind: "login" | "quest" | "playtime",
	index: number?, -- 의뢰 번호
	textKey: string,
	args: { [string]: any },
	progress: number,
	target: number,
	ratio: number,
	claimable: boolean,
	claimed: boolean,
}

local Retention = {}

Retention.WELCOME_MIN_DAYS = 1

--[[
	복귀 안내: 이번 접속 전 마지막 접속(sessions.previousAt)이 다른 날이고, 오늘 아직 안 보여 줬으면.
	첫 접속(previousAt = 0)이나 튜토리얼 중에는 튜토리얼이 맡으므로 띄우지 않는다.
]]
function Retention.welcome(profile: ProfileTemplate.Profile, now: number): Welcome?
	local previous = profile.sessions.previousAt
	if previous <= 0 or not profile.tutorial.done then
		return nil
	end
	local today = Day.index(now)
	local days = today - Day.index(previous)
	if days < Retention.WELCOME_MIN_DAYS or profile.welcome.lastShownDay == today then
		return nil
	end
	local nextStreak = DailyReward.nextStreak(profile.daily, today)
	local demandStation, demandItem = Actions.dailyDemand(today)
	return {
		days = days,
		streakKept = nextStreak > 1,
		nextStreak = nextStreak,
		loginCredits = DailyReward.rewardFor(nextStreak, Daily.loginRewards).credits,
		canClaim = DailyReward.canClaim(profile.daily, today),
		questCount = Daily.QUESTS_PER_DAY,
		featuredSite = Actions.featuredSite(today),
		demandStation = demandStation,
		demandItem = demandItem,
	}
end

-- "알겠어요"를 누르면 오늘은 다시 띄우지 않는다. 반환: 바뀌었는지
function Retention.ackWelcome(profile: ProfileTemplate.Profile, now: number): boolean
	local today = Day.index(now)
	if profile.welcome.lastShownDay == today then
		return false
	end
	profile.welcome.lastShownDay = today
	return true
end

local function row(
	kind: any,
	index: number?,
	textKey: string,
	args: { [string]: any },
	progress: number,
	target: number,
	claimable: boolean,
	claimed: boolean
): PanelRow
	return {
		kind = kind,
		index = index,
		textKey = textKey,
		args = args,
		progress = math.floor(math.min(progress, target)),
		target = target,
		ratio = if target > 0 then math.clamp(progress / target, 0, 1) else 1,
		claimable = claimable,
		claimed = claimed,
	}
end

-- HUD "오늘" 패널: 출석 → 의뢰 3개 → 10분 상자. 받을 수 있는 줄은 claimable
function Retention.dailyPanel(profile: ProfileTemplate.Profile, now: number): { PanelRow }
	local today = Day.index(now)
	local rows: { PanelRow } = {}
	local canLogin = DailyReward.canClaim(profile.daily, today)
	table.insert(
		rows,
		row(
			"login",
			nil,
			"panel.login",
			{ streak = DailyReward.nextStreak(profile.daily, today) },
			1,
			1,
			canLogin,
			not canLogin
		)
	)
	if profile.quests.day == today then
		for index, questId in profile.quests.ids do
			local def = Daily.questById[questId]
			if def then
				local progress = profile.quests.progress[index] or 0
				local claimed = profile.quests.claimed[index] == true
				table.insert(
					rows,
					row(
						"quest",
						index,
						"quest." .. def.kind,
						{ target = def.target, itemId = def.itemId },
						progress,
						def.target,
						not claimed and progress >= def.target,
						claimed
					)
				)
			end
		end
	end
	local seconds = if profile.playtime.day == today then profile.playtime.seconds else 0
	local claimedBox = profile.playtime.day == today and profile.playtime.claimed
	table.insert(
		rows,
		row(
			"playtime",
			nil,
			"panel.playtime",
			{ goal = Daily.PLAYTIME_GOAL_SECONDS // 60 },
			seconds,
			Daily.PLAYTIME_GOAL_SECONDS,
			Playtime.canClaim(profile.playtime, today, Daily.PLAYTIME_GOAL_SECONDS),
			claimedBox
		)
	)
	return rows
end

Retention.TEXT_KEYS = table.freeze({
	"panel.title",
	"panel.login",
	"panel.playtime",
	"welcome.title",
	"welcome.days",
	"welcome.streak_kept",
	"welcome.streak_new",
	"welcome.login",
	"welcome.quests",
	"welcome.featured",
	"welcome.demand",
	"welcome.ok",
	"welcome.open_daily",
})

return table.freeze(Retention)
