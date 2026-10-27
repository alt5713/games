--!strict
--[[
	상태 동기화: 프로필이 바뀌면(Bus.dirty) SYNC_THROTTLE 간격으로 묶어서 Snapshot 을 보낸다.
	정박 상태가 바뀌거나(교역소 버튼) 시세가 움직일 때(정박 중 2초마다)도 다시 보낸다.
	배 능력치 속성(속도·수거 범위)도 이때 함께 갱신한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local ShipService = require(script.Parent.ShipService)

local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Snapshot = require(Game.Snapshot)
local Tuning = require(Game.Config.Tuning)

local StateService = {}

local LIVE_PRICE_SECONDS = 2

local dirty: { [Player]: boolean } = {}
local lastDock: { [Player]: string | boolean } = {}
local lastLive: { [Player]: number } = {}

function StateService.syncNow(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	dirty[player] = nil
	local ctx = PlayerContext.build(player)
	if ctx.dockedAt and ctx.market then
		-- 정박하면 그 정거장 시세를 "마지막으로 본 시세"로 남긴다
		Actions.recordPrices(profile, ctx.dockedAt :: string, ctx.market :: any, ctx.now)
	end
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
	-- 퇴장한 플레이어 항목이 다시 생기지 않게(퇴장 뒤에 오는 dirty 무시)
	Bus.dirty:connect(function(player: Player)
		if player.Parent ~= nil then
			dirty[player] = true
		end
	end)
	Bus.profileLoaded:connect(function(player: Player)
		if player.Parent ~= nil then
			dirty[player] = true
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player] = nil
		lastDock[player] = nil
		lastLive[player] = nil
	end)
	NetService.on("RequestSync", function(player: Player)
		dirty[player] = true
	end)
	task.spawn(function()
		while true do
			task.wait(Tuning.SYNC_THROTTLE)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local dock: string | boolean = ShipService.dockedAt(player) or false
				if dock ~= lastDock[player] then
					lastDock[player] = dock
					dirty[player] = true
				end
				local profile = DataService.get(player)
				local live = dock ~= false or (profile ~= nil and Actions.intelActive(profile, os.time()))
				if live and now - (lastLive[player] or 0) >= LIVE_PRICE_SECONDS then
					lastLive[player] = now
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
