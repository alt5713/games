--!strict
--[[
	클라이언트 원격 래퍼. 서버가 만든 ReplicatedStorage.Remotes 를 기다려 쓴다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)

local Net = {}

local folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME)

function Net.send(name: string, ...: any)
	assert(Remotes.ToServer[name], "unknown ToServer remote " .. name)(
		folder:WaitForChild(name) :: RemoteEvent
	):FireServer(...)
end

function Net.on(name: string, fn: (...any) -> ())
	assert(Remotes.ToClient[name], "unknown ToClient remote " .. name)(
		folder:WaitForChild(name) :: RemoteEvent
	).OnClientEvent:Connect(fn)
end

return Net
