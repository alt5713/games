--!strict
-- RemoteEvent/RemoteFunction 생성 및 안전한 핸들러 연결.
-- 모든 클라이언트 입력은 (1) 레이트 리밋 (2) 핸들러 내부 타입 검증 (3) pcall 격리를 거친다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local RateLimiter = require(ReplicatedStorage.Shared.Security.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Security.Validate)

local RemoteService = {}

local folder: Folder? = nil
local events: { [string]: RemoteEvent } = {}
local functions: { [string]: RemoteFunction } = {}

local limiter = RateLimiter.new(os.clock)
local lastWarn: { [Player]: number } = {}
RemoteService.limiter = limiter

-- (1) 레이트 리밋 (2) 인자 스키마. 실패하면 핸들러를 호출하지 않는다.
function RemoteService.allow(player: Player, name: string, ...: any): boolean
	if not limiter:allow(player.UserId, name) then
		if limiter:isAbusive(player.UserId) then
			player:Kick("요청이 너무 많아요. / Too many requests.")
		elseif os.clock() - (lastWarn[player] or 0) > 3 then
			lastWarn[player] = os.clock()
			RemoteService.fire("Notify", player, "notify.rateLimited")
		end
		return false
	end
	local schema = Validate.SCHEMAS[name]
	if not schema or not Validate.args(schema, ...) then
		return false
	end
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
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		limiter:forget(player.UserId)
		lastWarn[player] = nil
	end)
end

function RemoteService.on(name: string, handler: (Player, ...any) -> ())
	local ev = assert(events[name], "unknown remote " .. name)
	ev.OnServerEvent:Connect(function(player: Player, ...)
		if not RemoteService.allow(player, name, ...) then
			return
		end
		local ok, err = pcall(handler :: (...any) -> ...any, player, ...)
		if not ok then
			warn(string.format("[Remote:%s] %s: %s", name, player.Name, tostring(err)))
		end
	end)
end

function RemoteService.onInvoke(name: string, handler: (Player, ...any) -> any)
	local fn = assert(functions[name], "unknown remote function " .. name)
	fn.OnServerInvoke = function(player: Player, ...)
		if not RemoteService.allow(player, name, ...) then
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
