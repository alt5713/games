--!strict
--[[
	분석 기록(AnalyticsService) — Creator Rewards(일일 참여·신규 유저 유입) 지표를 보기 위한 것.
	  - 온보딩 퍼널: 1 입장 → 2~8 튜토리얼 7단계 완료(프로필에 보낸 단계를 저장해 계정당 한 번만)
	  - 세션 길이 퍼널 "SessionLength": 세션마다 1·3·5·10·15·30분 이정표
	  - 사용자 지정 이벤트: session_start / session_end(값 = 초, 필드 = 신규·재방문, 세션 수, 튜토리얼 상태),
	    daily_claim, tutorial_skip, invite_join
	  - 경제: 크레딧 획득(판매·보상)·사용(업그레이드·배·행성)
	기록은 Engine/MetricsLogger 가 pcall·플레이어별 분당 한도로 감싼다. 개인정보(이름·채팅)는 보내지 않는다.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MetricsLogger = require(script.Parent.Parent.Engine.MetricsLogger)

local Funnel = require(ReplicatedStorage.Shared.Engine.Analytics.Funnel)
local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Tutorial = require(Game.Config.Tutorial)

local MetricsService = {}

MetricsService.SESSION_FUNNEL = "SessionLength"
MetricsService.CURRENCY = "Credits"

local TICK = 15

type Session = { id: string, startedAt: number, lastElapsed: number, newPlayer: boolean }

local logger: MetricsLogger.Logger
local sessions: { [Player]: Session } = {}

local function enumName(enumType: any, item: string): string
	local ok, value = pcall(function()
		return enumType[item].Name
	end)
	return if ok then value else item
end

function MetricsService.init()
	local ok, service = pcall(function()
		return game:GetService("AnalyticsService")
	end)
	local flowSource, flowSink = "Source", "Sink"
	pcall(function()
		flowSource = (Enum :: any).AnalyticsEconomyFlowType.Source
		flowSink = (Enum :: any).AnalyticsEconomyFlowType.Sink
	end)
	local keys = (Enum :: any).AnalyticsCustomFieldKeys
	logger = MetricsLogger.new({
		service = if ok then service :: any else nil,
		now = os.clock,
		perMinute = 60,
		fieldKeys = {
			enumName(keys, "CustomField01"),
			enumName(keys, "CustomField02"),
			enumName(keys, "CustomField03"),
		},
		flowSource = flowSource,
		flowSink = flowSink,
		log = function(message)
			warn("[MetricsService] " .. message)
		end,
	})
end

-- 튜토리얼 진행에 맞춰 아직 안 보낸 온보딩 퍼널 단계를 보낸다(몇 번 불러도 안전)
function MetricsService.syncOnboarding(player: Player, profile: any)
	if logger == nil then
		return
	end
	local tutorial = profile.tutorial
	local reached = if tutorial.done and tutorial.step > #Tutorial.steps
		then #Tutorial.steps + 1
		else tutorial.step
	local skipped = tutorial.done and tutorial.step <= #Tutorial.steps
	local wasSkipped = profile.onboarding.funnel.skipped == true
	for _, entry in Funnel.onboardingPending(Tutorial.stepIds, reached, skipped, profile.onboarding.funnel) do
		MetricsLogger.onboarding(logger, player, entry.step, entry.name)
	end
	if skipped and not wasSkipped then
		MetricsLogger.custom(logger, player, "tutorial_skip", tutorial.step)
	end
end

function MetricsService.custom(player: Player, eventName: string, value: number?, fields: { any }?)
	if logger then
		MetricsLogger.custom(logger, player, eventName, value, fields)
	end
end

-- source=true: 번 크레딧 / false: 쓴 크레딧. kind 예: "Gameplay", "Onboarding", "TimedReward", "Shop"
function MetricsService.economy(player: Player, source: boolean, amount: number, kind: string, sku: string?)
	local profile = DataService.get(player)
	if logger == nil or profile == nil then
		return
	end
	MetricsLogger.economy(logger, player, source, MetricsService.CURRENCY, amount, profile.credits, kind, sku)
end

local function sessionFields(profile: any, newPlayer: boolean): { any }
	return {
		if newPlayer then "new" else "returning",
		profile.sessions.count,
		if profile.tutorial.done then "tutorial_done" else "tutorial_step_" .. profile.tutorial.step,
	}
end

local function begin(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local newPlayer, newDay = Actions.beginSession(profile, os.time())
	sessions[player] = {
		id = HttpService:GenerateGUID(false),
		startedAt = os.clock(),
		lastElapsed = 0,
		newPlayer = newPlayer,
	}
	MetricsLogger.custom(
		logger,
		player,
		"session_start",
		profile.sessions.daysPlayed,
		sessionFields(profile, newPlayer)
	)
	if newDay and profile.sessions.daysPlayed > 1 then
		-- 다른 날 다시 왔다(D1·D7 재방문은 대시보드 리텐션과 함께 본다)
		MetricsLogger.custom(logger, player, "return_day", profile.sessions.daysPlayed)
	end
	MetricsService.syncOnboarding(player, profile)
	Bus.dirty:fire(player)
end

local function tick(player: Player, session: Session)
	local elapsed = os.clock() - session.startedAt
	for _, mark in Funnel.crossed(session.lastElapsed, elapsed) do
		MetricsLogger.funnel(
			logger,
			player,
			MetricsService.SESSION_FUNNEL,
			session.id,
			mark.index,
			Funnel.markName(mark.seconds)
		)
	end
	session.lastElapsed = elapsed
end

local function finish(player: Player)
	local session = sessions[player]
	sessions[player] = nil
	local profile = DataService.get(player) -- Bus.playerLeaving 은 아직 프로필을 읽을 수 있을 때 온다
	if session == nil or profile == nil then
		return
	end
	tick(player, session)
	local seconds = os.clock() - session.startedAt
	Actions.endSession(profile, seconds)
	MetricsLogger.custom(
		logger,
		player,
		"session_end",
		math.floor(seconds),
		sessionFields(profile, session.newPlayer)
	)
	MetricsLogger.forget(logger, player)
end

function MetricsService.start()
	Bus.profileLoaded:connect(begin)
	Bus.playerLeaving:connect(finish)
	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, player in Players:GetPlayers() do
				local session = sessions[player]
				if session then
					tick(player, session)
				end
			end
		end
	end)
end

return MetricsService
