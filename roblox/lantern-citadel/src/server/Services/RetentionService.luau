--!strict
--[[
	첫 세션 리텐션(폴리싱 Phase 5, Creator Rewards 대응). 규칙은 Game/Retention.luau.
	  - 튜토리얼 3단계: 서버가 실제 행동(Bus.rested·actionDone·mobKilled)을 보고 넘긴다.
	    다 하면 보상 불씨 + 다음 추천 목표. 클라이언트는 진행을 StateSync 로 받기만 한다.
	  - 등불 출석: 접속하면(UTC 날마다 한 번) 자동으로 도장 + 보상. 7번째 도장은 외형(판매 안 함).
	  - 친구 보너스(외형만): 같은 서버에 친구가 있으면 둘 다 "우정 별빛 망토"를 한 번 받는다.
	    Player:IsFriendsWith 는 느리고 실패할 수 있어서 결과를 캐시하고, 실패는 캐시하지 않는다.
	    초대는 클라이언트의 SocialService 초대 창(LanternMenu 의 "친구 초대")으로 한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)

local Shared = ReplicatedStorage.Shared
local Account = require(Shared.Game.Account)
local Day = require(Shared.Engine.Util.Day)
local DailyQuests = require(Shared.Game.DailyQuests)
local Embers = require(Shared.Game.Embers)
local Retention = require(Shared.Game.Retention)
local Tuning = require(Shared.Game.Config.Tuning)

local RetentionService = {}

-- 복귀 안내(품질 Phase 5): 이번 접속에 보여 줄 창(StateService 가 한 번 꺼내 감)
local welcome: { [Player]: { [string]: any } } = {}

-- userId → (상대 userId → 친구 여부)
local friendCache: { [number]: { [number]: boolean } } = {}

local function isFriends(a: Player, b: Player): boolean
	local row = friendCache[a.UserId]
	if row and row[b.UserId] ~= nil then
		return row[b.UserId]
	end
	local ok, result = pcall(function()
		return a:IsFriendsWith(b.UserId)
	end)
	if not ok then
		return false
	end
	row = row or {}
	friendCache[a.UserId] = row
	row[b.UserId] = result == true
	return result == true
end

local function grantCosmetic(profile: any, id: string): boolean
	if profile.cosmetics.owned[id] then
		return false
	end
	profile.cosmetics.owned[id] = true
	return true
end

-- 오래 쉬다 온 사람: 안내 창 + 작은 선물(불씨). 출석 도장보다 먼저 본다(도장이 lastDay 를 오늘로 바꾸므로).
function RetentionService.checkReturning(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local today = Day.index(Clock.wall())
	if not Retention.isReturning(profile.daily, today) then
		return
	end
	local slot = Account.activeSlot(profile)
	local gained = Embers.gain(slot, Retention.WELCOME_GIFT)
	welcome[player] = {
		daysAway = Retention.daysAway(profile.daily, today),
		gift = gained,
		level = slot.level,
		goal = Retention.nextGoal(slot),
	}
	Bus.embersGained:fire(player, gained, "WelcomeBack", Embers.total(slot))
	Bus.dirty:fire(player)
end

-- 이번 접속의 복귀 안내를 한 번만 꺼낸다
function RetentionService.takeWelcome(player: Player): { [string]: any }?
	local data = welcome[player]
	welcome[player] = nil
	return data
end

-- 오늘의 퀘스트(날이 바뀌면 새로). 튜토리얼 전에는 만들지 않는다.
function RetentionService.ensureQuests(player: Player): boolean
	local profile = DataService.get(player)
	if profile == nil or not profile.tutorial.done then
		return false
	end
	return DailyQuests.ensureDay(profile.quests, Day.index(Clock.wall()))
end

local function questEvent(player: Player, event: string, amount: number?)
	local profile = DataService.get(player)
	if profile == nil or not profile.tutorial.done then
		return
	end
	RetentionService.ensureQuests(player)
	local finished = DailyQuests.event(profile.quests, event, amount)
	if #finished > 0 then
		NetService.notify(player, "msg.quest_done")
		Bus.dirty:fire(player)
	elseif event == "kill" or event == "roll" or event == "parry" then
		Bus.dirty:fire(player) -- 진행 숫자
	end
end

local function onClaimQuest(player: Player, index: number)
	local profile = DataService.get(player)
	if profile == nil or not profile.tutorial.done then
		return
	end
	RetentionService.ensureQuests(player)
	local embers, reason, bonus = DailyQuests.claim(profile.quests, index)
	if embers == nil then
		NetService.notify(player, "err.quest_" .. tostring(reason))
		return
	end
	local slot = Account.activeSlot(profile)
	local gained = Embers.gain(slot, embers + bonus)
	NetService.notify(
		player,
		if bonus > 0 then "msg.quest_bonus" else "msg.quest_claimed",
		{ amount = gained }
	)
	Bus.embersGained:fire(player, gained, "DailyQuest", Embers.total(slot))
	Bus.dirty:fire(player)
end

function RetentionService.claimDaily(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local reward, index = Retention.claimDaily(profile.daily, Day.index(Clock.wall()))
	if reward == nil then
		return
	end
	local slot = Account.activeSlot(profile)
	local gained = Embers.gain(slot, reward.embers)
	if reward.cosmetic then
		grantCosmetic(profile, reward.cosmetic)
	end
	NetService.notify(
		player,
		if reward.cosmetic then "msg.daily_claimed_cosmetic" else "msg.daily_claimed",
		{ slot = index, amount = gained }
	)
	Bus.embersGained:fire(player, gained, "DailyReward", Embers.total(slot))
	Bus.dirty:fire(player)
end

local function tutorialEvent(player: Player, event: string)
	local profile = DataService.get(player)
	if profile == nil or profile.tutorial.done then
		return
	end
	local finished, done = Retention.tutorialEvent(profile.tutorial, event)
	if finished == nil then
		if event == "light" or event == "roll" then
			Bus.dirty:fire(player) -- 진행 숫자(약공격 2/3 등)
		end
		return
	end
	if done then
		RetentionService.ensureQuests(player) -- 튜토리얼을 마치면 오늘의 퀘스트가 열린다
		local slot = Account.activeSlot(profile)
		local gained = Embers.gain(slot, Tuning.TUTORIAL_REWARD)
		NetService.notify(player, "msg.tutorial_done", { amount = gained })
		Bus.embersGained:fire(player, gained, "TutorialReward", Embers.total(slot))
	else
		NetService.notify(player, "msg.tutorial_step", { step = finished })
	end
	Bus.tutorialStep:fire(player, finished, done)
	Bus.dirty:fire(player)
end

-- 같은 서버의 친구 쌍을 찾아 우정 외형을 준다
function RetentionService.checkFriends(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and isFriends(player, other) then
			for _, side in { player, other } do
				local p = DataService.get(side)
				if p and not p.friendBonus then
					p.friendBonus = true
					grantCosmetic(p, Retention.FRIEND_COSMETIC)
					NetService.notify(side, "msg.friend_bonus")
					Bus.dirty:fire(side)
				end
			end
		end
	end
end

function RetentionService.start()
	Bus.profileLoaded:connect(function(player: Player)
		RetentionService.checkReturning(player)
		RetentionService.claimDaily(player)
		RetentionService.ensureQuests(player)
		RetentionService.checkFriends(player)
	end)
	Bus.rested:connect(function(player: Player)
		tutorialEvent(player, "rest")
		questEvent(player, "rest")
	end)
	Bus.actionDone:connect(function(player: Player, action: string)
		if action == "light" or action == "roll" then
			tutorialEvent(player, action)
		end
		if action == "roll" or action == "parry" then
			questEvent(player, action)
		end
	end)
	Bus.mobKilled:connect(function(player: Player)
		tutorialEvent(player, "kill")
		questEvent(player, "kill")
	end)
	Bus.midbossCleared:connect(function(player: Player)
		questEvent(player, "midboss")
	end)
	Bus.bossFight:connect(function(player: Player, status: string)
		if status == "start" then
			questEvent(player, "boss")
		end
	end)
	Bus.levelUp:connect(function(player: Player)
		questEvent(player, "level")
	end)
	NetService.on("ClaimQuest", onClaimQuest)
	Players.PlayerRemoving:Connect(function(player)
		friendCache[player.UserId] = nil
		welcome[player] = nil
	end)
end

return RetentionService
