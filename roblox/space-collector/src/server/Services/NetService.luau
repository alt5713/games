--!strict
--[[
	RemoteEvent 생성·연결. 클라이언트 요청은 모두 RemoteGuard(레이트 리밋 → 인자 검증)를 거친다.
	ToClient 원격을 클라이언트가 서버로 쏘면 위반으로 기록하고, 위반이 너무 많으면 킥한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)
local RemoteGuard = require(script.Parent.Parent.Engine.RemoteGuard)

local NetService = {}

local NOTIFY_COOLDOWN = 3

local events: { [string]: RemoteEvent } = {}
local lastRateNotice: { [Player]: number } = {}

local guard = RemoteGuard.new({
	now = os.clock,
	onViolation = function(player, remote, kind)
		if kind == "rate" then
			local now = os.clock()
			if (lastRateNotice[player] or 0) + NOTIFY_COOLDOWN < now then
				lastRateNotice[player] = now
				local net: any = NetService
				net.notify(player, "err.rate_limited")
			end
		elseif kind ~= "error" then
			warn(("[NetService] %s from %d on %s"):format(kind, player.UserId, remote))
		end
	end,
	onAbuse = function(player, count)
		warn(("[NetService] kicking %d after %d violations"):format(player.UserId, count))
		player:Kick("비정상적인 요청이 너무 많아요. (Too many invalid requests.)")
	end,
	-- 연타(레이트 리밋에 걸린 요청)는 1분에 1,200번(초당 20번 꾸준히)을 넘을 때만 킥. 이상한 인자는 60번
	rateAbuseThreshold = 1200,
})

function NetService.init()
	local folder = Instance.new("Folder")
	folder.Name = Remotes.FOLDER_NAME
	local groups: { { [string]: string } } = { Remotes.ToServer :: any, Remotes.ToClient :: any }
	for _, group in groups do
		for _, name in group do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
			events[name] = remote
		end
	end
	for _, name: string in Remotes.ToClient :: any do
		events[name].OnServerEvent:Connect(function(player)
			RemoteGuard.report(guard, player, name, "unexpected")
		end)
	end
	folder.Parent = ReplicatedStorage
end

function NetService.start()
	Players.PlayerRemoving:Connect(function(player)
		RemoteGuard.forget(guard, player)
		lastRateNotice[player] = nil
	end)
end

function NetService.on(name: string, handler: (Player, ...any) -> ())
	local remote = events[name]
	local rule = Remotes.Rules[name]
	assert(remote and Remotes.ToServer[name], "unknown ToServer remote " .. name)
	assert(rule, "missing Remotes.Rules entry for " .. name)
	remote.OnServerEvent:Connect(RemoteGuard.wrap(guard, name, rule, handler))
end

function NetService.fire(player: Player, name: string, ...: any)
	local remote = events[name]
	assert(remote and Remotes.ToClient[name], "unknown ToClient remote " .. name)
	remote:FireClient(player, ...)
end

function NetService.fireAll(name: string, ...: any)
	local remote = events[name]
	assert(remote and Remotes.ToClient[name], "unknown ToClient remote " .. name)
	remote:FireAllClients(...)
end

function NetService.notify(player: Player, messageKey: string, args: { [string]: any }?)
	NetService.fire(player, Remotes.ToClient.Notify, messageKey, args or {})
end

function NetService.effect(player: Player, name: string, position: Vector3?, extra: { [string]: any }?)
	NetService.fire(player, Remotes.ToClient.Effect, name, position, extra or {})
end

return NetService
