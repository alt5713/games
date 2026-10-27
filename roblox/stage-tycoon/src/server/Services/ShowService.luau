--!strict
--[[
	공연 이벤트. 라인업 파워·무대 단계·초당 팬으로 보상을 계산해 지급한다(Performance/Show).
	보너스 공급자(합동 공연 등)는 addBonusProvider 로 등록한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Income = require(ReplicatedStorage.Shared.Economy.Income)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local Show = require(ReplicatedStorage.Shared.Performance.Show)

local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local TycoonService = require(script.Parent.TycoonService)

local ShowService = {}

export type BonusInfo = { multiplier: number, partners: { number } }

local bonusProviders: { (Player, number) -> BonusInfo } = {}
local performedListeners: { (Player, number) -> () } = {}

function ShowService.addBonusProvider(provider: (Player, number) -> BonusInfo)
	table.insert(bonusProviders, provider)
end

function ShowService.onPerformed(callback: (Player, number) -> ())
	table.insert(performedListeners, callback)
end

function ShowService.perform(player: Player): number
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return 0
	end
	local now = os.time()
	local ok, reason = Show.canPerform(profile, now)
	if not ok then
		NetService.notify(player, reason or "err.unknown")
		return 0
	end

	local bonus = 1
	local partners = {}
	for _, provider in bonusProviders do
		local info = provider(player, now)
		bonus *= info.multiplier
		for _, userId in info.partners do
			table.insert(partners, userId)
		end
	end

	local perSecond = Income.perSecond(profile.owned, TycoonService.multiplierFor(player, profile))
	local power = Show.lineupPower(profile.trainees, profile.lineup)
	local amount = Show.reward(perSecond, power, BuildRules.stageTier(profile.owned), bonus)

	profile.lastShowAt = now
	profile.stats.shows += 1
	TycoonService.bank(profile, amount)

	for _, callback in performedListeners do
		task.spawn(callback, player, now)
	end

	NetService.fireAll(Remotes.ToClient.ShowResult, {
		userId = player.UserId,
		slot = player:GetAttribute("PlotSlot"),
		amount = amount,
		bonusPercent = math.floor((bonus - 1) * 100 + 0.5),
		partners = partners,
	})
	NetService.notify(player, "msg.show_done", { amount = Format.short(amount) })
	TycoonService.sync(player)
	return amount
end

function ShowService.start()
	NetService.on(Remotes.ToServer.PerformShow, function(player)
		ShowService.perform(player)
	end)
	TycoonService.addSnapshotContributor(function(_, profile, snapshot)
		snapshot.showCooldown = Show.cooldownRemaining(profile.lastShowAt, os.time())
		snapshot.lineupPower = Show.lineupPower(profile.trainees, profile.lineup)
	end)
end

return ShowService
