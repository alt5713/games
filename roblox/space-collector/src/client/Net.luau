--!strict
--[[
	클라이언트 원격 래퍼. 서버가 만든 ReplicatedStorage.Remotes 를 기다려 쓴다.
	(주의: `assert(...)` 다음 줄을 `(` 로 시작하면 Luau 가 함수 호출로 이어 붙인다. 그래서 local 에 먼저 담는다.
	 예전 코드는 그 때문에 assert 가 돌려준 문자열을 함수처럼 불러 모든 원격 전송이 실패했다 — 스모크 테스트로 막음)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)

local Net = {}

local folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME)

function Net.send(name: string, ...: any)
	assert(Remotes.ToServer[name], "unknown ToServer remote " .. name)
	local remote = folder:WaitForChild(name) :: RemoteEvent
	remote:FireServer(...)
end

function Net.on(name: string, fn: (...any) -> ())
	assert(Remotes.ToClient[name], "unknown ToClient remote " .. name)
	local remote = folder:WaitForChild(name) :: RemoteEvent
	remote.OnClientEvent:Connect(fn)
end

return Net
