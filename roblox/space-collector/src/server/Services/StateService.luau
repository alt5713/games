--!strict
--[[
	상태 동기화: 프로필이 바뀌면(Bus.dirty) SYNC_THROTTLE 간격으로 묶어서 Snapshot 을 보낸다.
	배 능력치 속성(반경·속도)도 이때 함께 갱신한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local ShipService = require(script.Parent.ShipService)
local WorldService = require(script.Parent.WorldService)

local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Snapshot = require(Game.Snapshot)
local Tuning = require(Game.Config.Tuning)

local StateService = {}

local dirty: { [Player]: boolean } = {}
local lastPad: { [Player]: string? } = {}

function StateService.syncNow(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	dirty[player] = nil
	local ctx = PlayerContext.build(player)
	NetService.fire(player, "StateSync", Snapshot.build(profile, ctx))
	ShipService.refresh(player)
end

function StateService.init()
	ShipService.setStatsProvider(function(player: Player)
		local profile = DataService.get(player)
		if profile == nil then
			return nil
		end
		local ctx = PlayerContext.build(player)
		local stats = Actions.stats(profile, ctx)
		return {
			speed = stats.speed,
			radius = stats.radius,
			vip = Actions.modifiers(profile, ctx).vip,
		}
	end)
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
		lastPad[player] = nil
	end)
	NetService.on("RequestSync", function(player: Player)
		dirty[player] = true
	end)
	task.spawn(function()
		while true do
			task.wait(Tuning.SYNC_THROTTLE)
			for _, player in Players:GetPlayers() do
				-- 판매 패드에 들어가고 나갈 때도 버튼 표시를 위해 다시 보낸다
				local position = ShipService.position(player)
				local pad = if position then WorldService.padZoneNear(position) else nil
				if pad ~= lastPad[player] then
					lastPad[player] = pad
					dirty[player] = true
				end
				if dirty[player] then
					task.spawn(StateService.syncNow, player)
				end
			end
		end
	end)
end

return StateService
