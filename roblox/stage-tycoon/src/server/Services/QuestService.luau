--!strict
--[[
	일일 퀘스트 (품질 Phase 5, Rewards/DailyQuests). 서비스는 얇게: 행동을 기록하고 ClaimQuest 요청을 처리한다.
	  - 건설(TycoonService "purchase") · 수집("collect") · 공연(ShowService) · 뽑기(TraineeService) · 플레이 시간(1분마다)
	  - 하루가 바뀌면(UTC) 접속 중이어도 다음 기록 때 새 퀘스트로 바뀐다.
	  - 보상은 게임 재화(팬)만. 받기 판정·보상 계산은 모두 서버.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyQuests = require(ReplicatedStorage.Shared.Rewards.DailyQuests)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Income = require(ReplicatedStorage.Shared.Economy.Income)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ShowService = require(script.Parent.ShowService)
local TraineeService = require(script.Parent.TraineeService)
local TycoonService = require(script.Parent.TycoonService)

local QuestService = {}

local PLAY_TICK_SECONDS = 60

local function perSecond(player: Player, profile: any): number
	return Income.perSecond(profile.owned, TycoonService.multiplierFor(player, profile))
end

function QuestService.record(player: Player, event: string, amount: number?)
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return
	end
	DailyQuests.ensure(profile.quests, os.time(), player.UserId)
	local completed = DailyQuests.record(profile.quests, event, amount)
	if #completed > 0 then
		NetService.notify(player, "msg.quest_done")
		TycoonService.sync(player)
	end
end

function QuestService.claim(player: Player, index: number): boolean
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return false
	end
	DailyQuests.ensure(profile.quests, os.time(), player.UserId)
	local ok, reward, reason = DailyQuests.claim(profile.quests, index, perSecond(player, profile))
	if not ok then
		NetService.notify(player, reason or "err.unknown")
		return false
	end
	TycoonService.bank(profile, reward)
	NetService.notify(player, "msg.quest_claimed", { amount = Format.short(reward) })
	TycoonService.sync(player)
	task.spawn(PlayerDataService.saveNow, player)
	return true
end

function QuestService.start()
	NetService.on(Remotes.ToServer.ClaimQuest, function(player, index)
		QuestService.claim(player, index)
	end)

	TycoonService.onAction(function(player, action)
		if action == "purchase" then
			QuestService.record(player, "build")
		elseif action == "collect" then
			QuestService.record(player, "collect")
		end
	end)
	ShowService.onPerformed(function(player)
		QuestService.record(player, "show")
	end)
	TraineeService.onDraw(function(player)
		QuestService.record(player, "draw")
	end)

	TycoonService.addSnapshotContributor(function(player, profile, snapshot)
		DailyQuests.ensure(profile.quests, os.time(), player.UserId)
		snapshot.quests = DailyQuests.view(profile.quests, perSecond(player, profile))
		snapshot.questClaimable = DailyQuests.hasClaimable(profile.quests)
	end)

	-- 플레이 시간 퀘스트: 1분마다 접속 중인 플레이어에게 1분씩
	task.spawn(function()
		while true do
			task.wait(PLAY_TICK_SECONDS)
			for _, player in Players:GetPlayers() do
				task.spawn(QuestService.record, player, "play", 1)
			end
		end
	end)
end

return QuestService
