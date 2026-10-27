--!strict
--[[
	RemoteEvent 생성·연결. 클라이언트 요청은 모두 이 모듈을 거친다.
	  - ToServer 원격은 Remotes.Rules 의 레이트 리밋·인자 검증(RemoteGuard)을 통과해야 핸들러가 실행된다.
	  - ToClient 원격을 클라이언트가 서버로 쏘면 위반으로 기록한다.
	  - 짧은 시간에 위반이 너무 많으면 킥한다.
	RemoteFunction 은 쓰지 않는다(서버가 클라이언트 응답을 기다리지 않도록).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local RemoteGuard = require(script.Parent.Parent.Lib.RemoteGuard)

local NetService = {}

local NOTIFY_COOLDOWN = 3

local folder: Folder
local events: { [string]: RemoteEvent } = {}
local lastRateNotice: { [Player]: number } = {}

function NetService.fire(player: Player, name: string, ...: any)
	local remote = events[name]
	assert(remote and Remotes.ToClient[name], "unknown ToClient remote " .. name)
	remote:FireClient(player, ...)
end

function NetService.notify(player: Player, messageKey: string, args: { [string]: any }?)
	NetService.fire(player, Remotes.ToClient.Notify, messageKey, args or {})
end

local guard = RemoteGuard.new({
	now = os.clock,
	onViolation = function(player, remote, kind)
		if kind == "rate" then
			local now = os.clock()
			if (lastRateNotice[player] or 0) + NOTIFY_COOLDOWN < now then
				lastRateNotice[player] = now
				NetService.notify(player, "err.rate_limited")
			end
		elseif kind ~= "error" then
			warn(("[NetService] %s from %d on %s"):format(kind, player.UserId, remote))
		end
	end,
	onAbuse = function(player, count)
		warn(("[NetService] kicking %d after %d violations"):format(player.UserId, count))
		player:Kick("비정상적인 요청이 너무 많아요. (Too many invalid requests.)")
	end,
})

function NetService.init()
	folder = Instance.new("Folder")
	folder.Name = Remotes.FOLDER_NAME
	local function create(name: string)
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		events[name] = remote
	end
	for _, name in Remotes.ToServer :: { [string]: string } do
		create(name)
	end
	for _, name in Remotes.ToClient :: { [string]: string } do
		create(name)
	end
	for _, name in Remotes.ToClient :: { [string]: string } do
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

-- 클라이언트 요청 핸들러 등록. 핸들러는 검증·정리된 인자만 받는다.
function NetService.on(name: string, handler: (Player, ...any) -> ())
	local remote = events[name]
	local rule = Remotes.Rules[name]
	assert(remote and Remotes.ToServer[name], "unknown ToServer remote " .. name)
	assert(rule, "missing Remotes.Rules entry for " .. name)
	remote.OnServerEvent:Connect(RemoteGuard.wrap(guard, name, rule, handler))
end

function NetService.fireAll(name: string, ...: any)
	local remote = events[name]
	assert(remote and Remotes.ToClient[name], "unknown ToClient remote " .. name)
	remote:FireAllClients(...)
end

return NetService
