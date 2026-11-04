--!strict
--[[
	일일 출석(ClaimDaily 요청)과 세션 목표(머문 시간 자동 보상).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyLogin = require(ReplicatedStorage.Shared.Rewards.DailyLogin)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Income = require(ReplicatedStorage.Shared.Economy.Income)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local SessionGoals = require(ReplicatedStorage.Shared.Rewards.SessionGoals)

local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local TycoonService = require(script.Parent.TycoonService)

local RewardService = {}

local joinedAt: { [Player]: number } = {}
local claimedListeners: { (Player, number) -> () } = {}

-- 출석 수령 알림(분석용). day = 주기 안 일차
function RewardService.onDailyClaimed(callback: (Player, number) -> ())
	table.insert(claimedListeners, callback)
end
local goalsClaimed: { [Player]: { [number]: boolean } } = {}

local function perSecond(player: Player, profile: any): number
	return Income.perSecond(profile.owned, TycoonService.multiplierFor(player, profile))
end

function RewardService.claimDaily(player: Player): boolean
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return false
	end
	local ok, day, reward = DailyLogin.claim(profile.daily, os.time(), perSecond(player, profile))
	if not ok then
		NetService.notify(player, "err.already_claimed")
		return false
	end
	for _, callback in claimedListeners do
		task.spawn(callback, player, day)
	end
	TycoonService.bank(profile, reward)
	NetService.notify(player, "msg.daily_claimed", { amount = Format.short(reward) })
	TycoonService.sync(player)
	task.spawn(PlayerDataService.saveNow, player)
	return true
end

local function checkGoals(player: Player)
	local profile = PlayerDataService.get(player)
	local started = joinedAt[player]
	if profile == nil or started == nil then
		return
	end
	local claimed = goalsClaimed[player]
	for _, index in SessionGoals.due(os.clock() - started, claimed) do
		local reward = SessionGoals.reward(index, perSecond(player, profile))
		TycoonService.bank(profile, reward)
		NetService.notify(player, "msg.session_goal", { amount = Format.short(reward) })
	end
end

function RewardService.start()
	NetService.on(Remotes.ToServer.ClaimDaily, function(player)
		RewardService.claimDaily(player)
	end)

	local function onPlayerAdded(player: Player)
		joinedAt[player] = os.clock()
		goalsClaimed[player] = {}
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		joinedAt[player] = nil
		goalsClaimed[player] = nil
	end)

	TycoonService.addSnapshotContributor(function(player, profile, snapshot)
		local now = os.time()
		local nextStreak = DailyLogin.nextStreak(profile.daily, now)
		local cycleDay = DailyLogin.cycleDay(nextStreak)
		local rate = perSecond(player, profile)
		local preview = {}
		for day = 1, DailyLogin.CYCLE do
			preview[day] = DailyLogin.reward(day, rate)
		end
		snapshot.daily = {
			canClaim = DailyLogin.canClaim(profile.daily, now),
			cycleDay = cycleDay,
			streak = profile.daily.streak,
			rewards = preview,
		}
		local started = joinedAt[player]
		snapshot.nextGoalIn = started and SessionGoals.nextIn(os.clock() - started)
		-- 퀘스트 창의 "오래 놀면 받는 보너스" 목록 (품질 Phase 5)
		snapshot.sessionGoals = started
			and SessionGoals.view(os.clock() - started, goalsClaimed[player] or {}, rate)
	end)

	task.spawn(function()
		while true do
			task.wait(15)
			for player in joinedAt do
				local ok, err = pcall(checkGoals :: any, player)
				if not ok then
					warn("[RewardService] goal check failed", err)
				end
			end
		end
	end)
end

return RewardService
