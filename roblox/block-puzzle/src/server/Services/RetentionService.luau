--!strict
--[[
	첫 세션 리텐션 + Creator Rewards 지표(서버).
	  - 튜토리얼 3단계(조각 놓기 → 완성하기 → 돌려서 놓기)를 실제 행동(Bus.gameEvent)으로 판정, 마치면 힌트 +1(예시)
	  - 세션 지표: 세션 수·하루 플레이 시간·10분 도달한 날 → AnalyticsService 퍼널·커스텀 이벤트
	      온보딩 퍼널(한 번): Joined → FirstPiecePlaced → FirstLevelCleared → TutorialDone → Level3Cleared
	                          → Played10Minutes → Level10Cleared
	      되풀이 퍼널 DailyPuzzle(하루마다): Opened → FirstPiecePlaced → Cleared
	      커스텀: SessionStart / NewUserSession / ReturnedAfterDays / Played10MinutesToday / SessionLengthSeconds
	      진행: LogProgressionStart/Complete/Fail("Campaign", 레벨 번호)
	  - 친구 초대 보너스(외형만): 초대 링크(Player:GetJoinData().ReferredByPlayerId)로 들어온 **신규** 유저와
	    초대한 사람 모두 "우정 무지개" 스킨. 초대한 사람이 다른 서버·오프라인이면 작은 DataStore 큐에 적어 두고
	    다음 접속 때 받는다. 돈·진행·별과 무관하다.
	체류 시간을 늘리려는 강제 장치는 없다(지표만 잰다).
]]

local AnalyticsService = game:GetService("AnalyticsService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Analytics = require(script.Parent.Parent.Engine.Analytics)
local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local NetService = require(script.Parent.NetService)

local Shared = ReplicatedStorage.Shared
local Retention = require(Shared.Game.Retention)
local Tuning = require(Shared.Game.Config.Tuning)
local Balance = require(Shared.Game.Config.Balance)
local DailyQuests = require(Shared.Game.DailyQuests)
local LoginRewards = require(Shared.Game.LoginRewards)

local RetentionService = {}

RetentionService.INVITE_STORE_NAME = "StackWorkshopInvites_v1"

local analytics: Analytics.Analytics
local inviteStore: any
local sessionStartedAt: { [Player]: number } = {}
local lastTick: { [Player]: number } = {}
local dailyLogged: { [Player]: { [string]: boolean } } = {}

function RetentionService.analytics(): Analytics.Analytics
	return analytics
end

local function onboard(player: Player, key: string)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local step = Retention.onboardingStep(profile, key)
	if step then
		Analytics.onboarding(analytics, player, step.step, step.name)
	end
end

local function dailyStep(player: Player, key: string)
	local logged = dailyLogged[player] or {}
	dailyLogged[player] = logged
	local day = Retention.dailyFunnelSession(player.UserId, os.time())
	local mark = day .. ":" .. key
	if logged[mark] then
		return
	end
	logged[mark] = true
	local def = Retention.DAILY_STEPS[key]
	Analytics.funnel(analytics, player, Retention.DAILY_FUNNEL, day, def.step, def.name)
end

local function tutorial(player: Player, event: Retention.TutorialEvent, rotated: boolean?)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local result = Retention.tutorialEvent(profile, event, rotated)
	if not result.advanced then
		return
	end
	if result.done then
		NetService.notify(player, "tut.done", { hints = result.rewardHints })
		onboard(player, "tutorial_done")
	else
		NetService.notify(player, "tut.advanced", { step = result.step, total = Retention.TUTORIAL_STEPS })
	end
	Bus.dirty:fire(player)
end

-- ── 친구 초대 크레딧 큐(초대한 사람이 이 서버에 없을 때) ──

RetentionService.QUEUE_ATTEMPTS = 3

-- 초대 크레딧을 큐에 적는다. 일시 오류면 짧게 기다렸다 다시(최대 QUEUE_ATTEMPTS 번). 같은 친구는 한 번만 적힌다(멱등).
local function queueCredit(inviterId: number, friendId: number): boolean
	for attempt = 1, RetentionService.QUEUE_ATTEMPTS do
		local ok = pcall(function()
			inviteStore:UpdateAsync("inviter_" .. inviterId, function(old: any): any
				local list = if type(old) == "table" then old else {}
				if not table.find(list, friendId) and #list < Retention.MAX_FRIENDS_TRACKED then
					table.insert(list, friendId)
				end
				return list
			end)
		end)
		if ok then
			return true
		end
		if attempt < RetentionService.QUEUE_ATTEMPTS then
			task.wait(attempt)
		end
	end
	warn(("[Retention] invite credit for %d could not be queued"):format(inviterId))
	return false
end

local function claimCredits(player: Player)
	local claimed: { number } = {}
	local ok = pcall(function()
		inviteStore:UpdateAsync("inviter_" .. player.UserId, function(old: any): any
			if type(old) ~= "table" or #old == 0 then
				return nil
			end
			claimed = old
			return {}
		end)
	end)
	if not ok then
		return
	end
	for _, friendId in claimed do
		RetentionService.credit(player, friendId)
	end
end

function RetentionService.credit(inviter: Player, friendId: number)
	local profile = DataService.get(inviter)
	if profile == nil then
		queueCredit(inviter.UserId, friendId)
		return
	end
	local first, counted = Retention.creditInviter(profile, friendId)
	if counted then
		Analytics.custom(analytics, inviter, "InviteConverted", 1)
		NetService.notify(inviter, if first then "msg.invite_reward" else "msg.invite_friend_joined")
		Bus.dirty:fire(inviter)
	end
end

local function referral(player: Player, isNew: boolean)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local ok, joinData = pcall(function()
		return (player :: any):GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return
	end
	local referrer = tonumber(joinData.ReferredByPlayerId) or 0
	if referrer <= 0 or referrer % 1 ~= 0 then
		return
	end
	if not Retention.acceptReferral(profile, player.UserId, referrer, isNew) then
		return
	end
	Analytics.custom(analytics, player, "JoinedViaInvite", 1)
	NetService.notify(player, "msg.invite_joined_reward")
	local inviter = Players:GetPlayerByUserId(referrer)
	if inviter and DataService.get(inviter) then
		RetentionService.credit(inviter, player.UserId)
	else
		queueCredit(referrer, player.UserId)
	end
end

-- ── 플레이 시간 ──────────────────────────────────────────

local function tick(player: Player)
	local profile = DataService.get(player)
	local last = lastTick[player]
	if profile == nil or last == nil then
		return
	end
	local now = os.clock()
	lastTick[player] = now
	local result = Retention.addPlayTime(profile, os.time(), now - last)
	if result.reachedTenMinutesToday then
		Analytics.custom(analytics, player, "Played10MinutesToday", 1)
		onboard(player, "played_10min")
	end
end

-- 일일 퀘스트 진행(서버가 본 행동만). 막 끝난 퀘스트가 있으면 알려 준다.
local function quest(player: Player, event: DailyQuests.Event, amount: number?)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local finished = DailyQuests.record(profile, os.time(), event, amount)
	if #finished > 0 then
		NetService.notify(player, "quest.done")
	end
	Bus.dirty:fire(player)
end

function RetentionService.claimLogin(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local ok, _reward, slot = LoginRewards.claim(profile, os.time())
	if not ok then
		NetService.notify(player, "err.claim_already")
		return
	end
	Analytics.custom(analytics, player, "LoginRewardClaimed", slot)
	NetService.notify(player, "msg.login_reward", { n = slot })
	Bus.dirty:fire(player)
end

function RetentionService.claimQuest(player: Player, index: number)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local ok, reason, hints = DailyQuests.claim(profile, os.time(), index)
	if not ok then
		NetService.notify(player, if reason == "claimed" then "err.claim_already" else "err.claim_not_done")
		return
	end
	Analytics.custom(analytics, player, "DailyQuestClaimed", index)
	NetService.notify(player, "msg.quest_reward", { n = hints })
	Bus.dirty:fire(player)
end

local function onLoaded(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local info = Retention.beginSession(profile, os.time())
	sessionStartedAt[player] = os.clock()
	lastTick[player] = os.clock()
	onboard(player, "joined")
	Analytics.custom(analytics, player, if info.isNew then "NewUserSession" else "SessionStart", 1)
	if info.returning then
		Analytics.custom(analytics, player, "ReturnedAfterDays", info.daysAway)
	end
	DailyQuests.refresh(profile, os.time())
	local welcome = Retention.welcomeBack(info, Balance.RETENTION.RETURN_NOTICE_DAYS)
	if welcome then
		NetService.fire(player, "Welcome", welcome)
	end
	referral(player, info.isNew)
	claimCredits(player)
	Bus.dirty:fire(player)
end

local function onLeaving(player: Player)
	tick(player)
	local started = sessionStartedAt[player]
	if started then
		Analytics.custom(analytics, player, "SessionLengthSeconds", math.floor(os.clock() - started))
	end
	sessionStartedAt[player] = nil
	lastTick[player] = nil
	dailyLogged[player] = nil
end

local function onGameEvent(player: Player, name: string, data: { [string]: any })
	local mode = data.mode
	if name == "opened" then
		if mode == "campaign" then
			Analytics.progression(analytics, player, "Start", "Campaign", data.levelNumber, data.levelName)
		elseif mode == "daily" then
			dailyStep(player, "opened")
		end
	elseif name == "placed" then
		quest(player, "place")
		if data.rotated == true then
			quest(player, "rotate")
		end
		onboard(player, "first_place")
		tutorial(player, "place", data.rotated == true)
		if mode == "daily" then
			dailyStep(player, "first_place")
		end
	elseif name == "cleared" then
		if mode == "campaign" or mode == "daily" then
			quest(player, "clear")
			if (data.stars or 0) >= 3 then
				quest(player, "three_star")
			end
			if mode == "daily" then
				quest(player, "daily")
			end
		end
		onboard(player, "first_clear")
		tutorial(player, "clear")
		if mode == "campaign" then
			Analytics.progression(analytics, player, "Complete", "Campaign", data.levelNumber, data.levelName)
			if data.levelNumber >= 3 then
				onboard(player, "level3_clear")
			end
			if data.levelNumber >= 10 then
				onboard(player, "level10_clear")
			end
		elseif mode == "daily" then
			dailyStep(player, "cleared")
		end
	elseif name == "quit" and mode == "campaign" then
		Analytics.progression(analytics, player, "Fail", "Campaign", data.levelNumber, data.levelName)
	end
end

function RetentionService.init()
	analytics = Analytics.new(AnalyticsService :: any, function(message)
		warn("[Analytics] " .. message)
	end)
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(RetentionService.INVITE_STORE_NAME)
	end)
	inviteStore = if ok and store and not DataService.usingMemoryStore then store else MemoryDataStore.new()
end

function RetentionService.start()
	Bus.profileLoaded:connect(onLoaded)
	Bus.playerLeaving:connect(onLeaving)
	Bus.gameEvent:connect(onGameEvent)
	NetService.on("ClaimLogin", RetentionService.claimLogin)
	NetService.on("ClaimQuest", function(player: Player, index: number)
		RetentionService.claimQuest(player, index)
	end)
	task.spawn(function()
		while true do
			task.wait(Tuning.PLAYTIME_TICK)
			for _, player in Players:GetPlayers() do
				tick(player)
			end
		end
	end)
end

-- 테스트용: 플레이 시간 집계를 바로 한 번 돌린다.
RetentionService.tick = tick

return RetentionService
