--!strict
--[[
	상태 동기화: 프로필이 바뀌면(Bus.dirty) SYNC_THROTTLE 간격으로 묶어서 Snapshot 을 보낸다.
	스킨 선택도 여기서 받는다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local PuzzleService = require(script.Parent.PuzzleService)
local SandboxService = require(script.Parent.SandboxService)

local Shared = ReplicatedStorage.Shared
local Progress = require(Shared.Game.Progress)
local Snapshot = require(Shared.Game.Snapshot)
local Tuning = require(Shared.Game.Config.Tuning)

local StateService = {}

local dirty: { [Player]: boolean } = {}

function StateService.syncNow(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	dirty[player] = nil
	NetService.fire(
		player,
		"StateSync",
		Snapshot.build(profile, { now = os.time(), passes = MonetizationService.passesFor(player) })
	)
end

function StateService.start()
	Bus.dirty:connect(function(player: Player)
		dirty[player] = true
	end)
	Bus.profileLoaded:connect(function(player: Player)
		dirty[player] = true
	end)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player] = nil
	end)

	NetService.on("RequestSync", function(player: Player)
		StateService.syncNow(player)
		PuzzleService.sync(player)
		NetService.fire(player, "Showcase", SandboxService.showcaseList())
	end)

	NetService.on("SetSkin", function(player: Player, key: string)
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		local ok, reason = Progress.setSkin(profile, key, MonetizationService.passesFor(player))
		if not ok then
			NetService.notify(
				player,
				if reason == "need_invite"
					then "err.need_invite"
					elseif reason == "need_login" then "err.need_login"
					elseif reason == "need_premium" then "err.need_premium"
					else "err.need_pass"
			)
			return
		end
		Bus.dirty:fire(player)
		PuzzleService.refresh(player)
		Bus.passesChanged:fire(player)
	end)

	task.spawn(function()
		while true do
			task.wait(Tuning.SYNC_THROTTLE)
			for player in dirty do
				StateService.syncNow(player)
			end
		end
	end)
end

return StateService
