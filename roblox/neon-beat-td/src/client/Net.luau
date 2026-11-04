--!strict
-- 원격 이벤트 접근 래퍼 (클라이언트)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local Net = {}

local folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER)

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.fire(name: string, ...: any)
	Net.event(name):FireServer(...)
end

function Net.on(name: string, fn: (...any) -> ())
	return Net.event(name).OnClientEvent:Connect(fn)
end

function Net.invoke(name: string, ...: any): any
	local fn = folder:WaitForChild(name) :: RemoteFunction
	local ok, result = pcall(fn.InvokeServer, fn, ...)
	return if ok then result else nil
end

return Net
