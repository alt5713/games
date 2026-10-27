--!strict
-- RemoteEvent/RemoteFunction 생성 및 안전한 핸들러 연결.
-- 모든 클라이언트 입력은 (1) 레이트 리밋 (2) 핸들러 내부 타입 검증 (3) pcall 격리를 거친다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local RemoteService = {}

local folder: Folder? = nil
local events: { [string]: RemoteEvent } = {}
local functions: { [string]: RemoteFunction } = {}

-- 레이트 리밋 훅: (player, remoteName) -> boolean. Phase 8 에서 RateLimiter 로 교체.
RemoteService.allow = function(_player: Player, _name: string): boolean
	return true
end

function RemoteService.init()
	if folder then
		return
	end
	local f = Instance.new("Folder")
	f.Name = Remotes.FOLDER
	for _, name in Remotes.Events do
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = f
		events[name] = ev
	end
	for _, name in Remotes.Functions do
		local fn = Instance.new("RemoteFunction")
		fn.Name = name
		fn.Parent = f
		functions[name] = fn
	end
	f.Parent = ReplicatedStorage
	folder = f
end

function RemoteService.on(name: string, handler: (Player, ...any) -> ())
	local ev = assert(events[name], "unknown remote " .. name)
	ev.OnServerEvent:Connect(function(player: Player, ...)
		if not RemoteService.allow(player, name) then
			return
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			warn(string.format("[Remote:%s] %s: %s", name, player.Name, tostring(err)))
		end
	end)
end

function RemoteService.onInvoke(name: string, handler: (Player, ...any) -> any)
	local fn = assert(functions[name], "unknown remote function " .. name)
	fn.OnServerInvoke = function(player: Player, ...)
		if not RemoteService.allow(player, name) then
			return nil
		end
		local ok, result = pcall(handler, player, ...)
		if not ok then
			warn(string.format("[RemoteFn:%s] %s: %s", name, player.Name, tostring(result)))
			return nil
		end
		return result
	end
end

function RemoteService.fire(name: string, player: Player, ...: any)
	events[name]:FireClient(player, ...)
end

function RemoteService.fireAll(name: string, ...: any)
	events[name]:FireAllClients(...)
end

return RemoteService
