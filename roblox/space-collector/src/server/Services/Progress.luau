--!strict
--[[
	진행이 바뀐 뒤 공통 처리: 튜토리얼 묶음 보상 지급·알림 + 청소 배지 + 온보딩 퍼널 기록.
	GameService(요청 처리)와 CollectService(흡입)가 같이 부른다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MetricsService = require(script.Parent.MetricsService)
local NetService = require(script.Parent.NetService)

local Actions = require(ReplicatedStorage.Shared.Game.Actions)

local Progress = {}

function Progress.after(player: Player, profile: any)
	for _, grant in Actions.claimStageRewards(profile) do
		NetService.notify(player, "msg.stage_reward", { stage = grant.stage, credits = grant.credits })
		NetService.effect(player, "daily", nil, {})
		MetricsService.economy(player, true, grant.credits, "Onboarding", "tutorial_stage_" .. grant.stage)
		if grant.trail then
			NetService.notify(player, "msg.trail_unlocked", { trailId = grant.trail })
		end
	end
	for _, grant in Actions.claimMilestones(profile) do
		NetService.notify(
			player,
			"msg.milestone",
			{ goal = "goal." .. grant.kind, target = grant.target, credits = grant.credits }
		)
		NetService.effect(player, "daily", nil, {})
		MetricsService.economy(player, true, grant.credits, "Gameplay", "milestone_" .. grant.kind)
	end
	MetricsService.syncOnboarding(player, profile)
end

return Progress
