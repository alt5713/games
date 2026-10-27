--!strict
--[[
	RemoteEvent 생성·연결. 클라이언트 요청은 모두 이 모듈을 거친다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local NetService = {}

local folder: Folder
local events: { [string]: RemoteEvent } = {}

function NetService.init()
	folder = Instance.new("Folder")
	folder.Name = Remotes.FOLDER_NAME
	for _, group in { Remotes.ToServer, Remotes.ToClient } do
		for _, name in group do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
			events[name] = remote
		end
	end
	folder.Parent = ReplicatedStorage
end

-- 클라이언트 요청 핸들러 등록. handler 의 인자는 검증 전 원본이므로 반드시 직접 검사한다.
function NetService.on(name: string, handler: (Player, ...any) -> ())
	local remote = events[name]
	assert(remote and Remotes.ToServer[name], "unknown ToServer remote " .. name)
	remote.OnServerEvent:Connect(handler)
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

return NetService
