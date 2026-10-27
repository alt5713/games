--!strict
--[[
	분석 이벤트(폴리싱 Phase 5, Creator Rewards: 첫 세션 리텐션을 재려고). Roblox AnalyticsService 로 보낸다.
	  온보딩 퍼널(사람마다 한 번, 순서대로 — Game/Funnel.luau):
	    1 접속 → 2 첫 등불 → 3 튜토리얼 공격·구르기 → 4 튜토리얼 끝 → 5 회랑 등불 → 6 풍향계 기사
	    → 7 대기실 등불 → 8 첫 보스 도전 → 9 첫 보스 처치
	  진행(Progression): 보스전 시작·성공·실패("Boss", 1, "ClockworkWarden")
	  경제(Economy, 통화 "Embers"): 큰 보상(보스·중간 보스·출석·튜토리얼)은 Source, 강해지기는 Sink
	  사용자 지정(Custom): 출석 도장(DailyStamp)
	게임 규칙은 이 서비스에 의존하지 않는다(Bus 만 구독). 분석이 실패해도 게임은 그대로.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Analytics = require(script.Parent.Parent.Engine.Analytics)
local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local DataService = require(script.Parent.DataService)

local Funnel = require(ReplicatedStorage.Shared.Game.Funnel)

local TelemetryService = {}

local analytics: Analytics.Analytics

local LANTERN_STEP: { [string]: string } = {
	gate_lantern = "first_lantern",
	cloister_lantern = "cloister_lantern",
	ante_lantern = "ante_lantern",
}

local function enumOrName(path: { string }): any
	local ok, value = pcall(function()
		local node: any = Enum
		for _, name in path do
			node = node[name]
		end
		return node
	end)
	return if ok then value else path[#path]
end

function TelemetryService.analytics(): Analytics.Analytics
	return analytics
end

function TelemetryService.reach(player: Player, key: string)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	for _, step in Funnel.pending(profile.funnel, key) do
		if not Analytics.onboarding(analytics, player, step.index, step.name) then
			break -- 못 보낸 단계부터 다음 기회에 다시(순서 유지)
		end
		Funnel.markLogged(profile.funnel, step)
	end
end

function TelemetryService.init()
	analytics = Analytics.new({
		service = AnalyticsService :: any,
		now = Clock.now,
		maxPerMinute = 40,
		flowSource = enumOrName({ "AnalyticsEconomyFlowType", "Source" }),
		flowSink = enumOrName({ "AnalyticsEconomyFlowType", "Sink" }),
		log = function(message)
			warn(message)
		end,
	})
end

function TelemetryService.start()
	Bus.profileLoaded:connect(function(player: Player)
		TelemetryService.reach(player, "joined")
	end)
	Bus.rested:connect(function(player: Player, lanternId: string?)
		local key = if lanternId then LANTERN_STEP[lanternId] else nil
		if key then
			TelemetryService.reach(player, key)
		end
	end)
	Bus.tutorialStep:connect(function(player: Player, step: number, done: boolean)
		if step == 2 then
			TelemetryService.reach(player, "tutorial_moves")
		end
		if done then
			TelemetryService.reach(player, "tutorial_done")
		end
	end)
	Bus.midbossCleared:connect(function(player: Player)
		TelemetryService.reach(player, "midboss_clear")
	end)
	Bus.bossFight:connect(function(player: Player, status: string)
		if status == "start" then
			TelemetryService.reach(player, "boss_attempt")
		elseif status == "complete" then
			TelemetryService.reach(player, "boss_clear")
		end
		Analytics.progression(analytics, player, "Boss", status, 1, "ClockworkWarden")
	end)
	Bus.levelUp:connect(function(player: Player, level: number, cost: number, balance: number)
		Analytics.economy(analytics, player, "sink", cost, balance, "Gameplay", "LevelUp" .. level)
	end)
	Bus.embersGained:connect(function(player: Player, amount: number, source: string, balance: number)
		local transaction = if source == "DailyReward" or source == "TutorialReward"
			then "Onboarding"
			else "Gameplay"
		if source == "DailyReward" then
			transaction = "TimedReward"
			Analytics.custom(analytics, player, "DailyStamp", amount)
		end
		Analytics.economy(analytics, player, "source", amount, balance, transaction, source)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Analytics.forget(analytics, player)
	end)
end

return TelemetryService
