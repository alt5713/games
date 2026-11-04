--!strict
-- 일일 퀘스트 / 출석 보상 / 플레이 시간 집계 (Premium Payouts 체류 시간 설계).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Quests = require(ReplicatedStorage.Shared.Meta.Quests)
local RemoteService = require(script.Parent.RemoteService)

local QuestService = {}

export type Deps = {
	data: any,
	push: (Player) -> (),
	now: () -> number,
	onDailyClaimed: ((Player, any) -> ())?,
}

local deps: Deps

function QuestService.record(player: Player, kind: string, amount: number)
	local changed = false
	deps.data:update(player.UserId, function(data)
		changed = Quests.record(data, kind, amount, deps.now(), player.UserId)
		if kind == "kill" then
			data.stats.kills += amount
		elseif kind == "waves" then
			data.stats.waves += amount
		end
		return true
	end)
	if changed then
		deps.push(player)
	end
end

function QuestService.init(d: Deps)
	deps = d
	RemoteService.on("ClaimQuest", function(player: Player, questId: any)
		local data = deps.data:get(player.UserId)
		if not data then
			return
		end
		local ok, reward = Quests.claim(data, questId, deps.now(), player.UserId)
		if ok then
			deps.data:markDirty(player.UserId)
			RemoteService.fire("Notify", player, "hud.gems", { n = "+" .. tostring(reward) })
			RemoteService.fire("MatchEvent", player, { type = "reward", gems = reward, source = "quest" })
			deps.push(player)
		end
	end)
	RemoteService.on("ClaimDaily", function(player: Player)
		local data = deps.data:get(player.UserId)
		if not data then
			return
		end
		local ok, result = Quests.claimDaily(data, deps.now())
		if ok then
			deps.data:markDirty(player.UserId)
			RemoteService.fire("Notify", player, "hud.gems", { n = "+" .. tostring(result.gems) })
			RemoteService.fire(
				"MatchEvent",
				player,
				{ type = "reward", gems = result.gems, source = "daily" }
			)
			if deps.onDailyClaimed then
				deps.onDailyClaimed(player, result)
			end
			deps.push(player)
		end
	end)
	-- 1분마다 플레이 시간 퀘스트 진행 + 통계
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in Players:GetPlayers() do
				deps.data:update(player.UserId, function(data: any)
					data.stats.playSeconds += 60
					Quests.record(data, "play", 1, deps.now(), player.UserId)
					return true
				end)
				deps.push(player)
			end
		end
	end)
end

return QuestService
