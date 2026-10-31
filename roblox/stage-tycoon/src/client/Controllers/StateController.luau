--!strict
--[[
	서버 스냅샷 보관과 원격 호출 래퍼. UI 는 changed 를 구독해 다시 그린다.
]]

local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local Strings = require(ReplicatedStorage.Shared.Locale.Strings)

local StateController = {}

local folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME)
local changedEvent = Instance.new("BindableEvent")

StateController.snapshot = {} :: { [string]: any }
-- 직전 스냅샷(연출 판정용, UI/Feedback). changed 는 (새 스냅샷, 직전 스냅샷) 을 넘긴다.
StateController.previous = {} :: { [string]: any }
StateController.changed = changedEvent.Event
StateController.language = Strings.normalizeLanguage(LocalizationService.RobloxLocaleId)

function StateController.remote(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function StateController.send(name: string, ...: any)
	assert(Remotes.ToServer[name], "unknown ToServer remote " .. name)
	StateController.remote(name):FireServer(...)
end

function StateController.t(key: string, args: { [string]: any }?): string
	return Strings.format(key, StateController.language, args)
end

function StateController.start()
	StateController.remote(Remotes.ToClient.StateSync).OnClientEvent:Connect(function(snapshot)
		if type(snapshot) == "table" then
			StateController.previous = StateController.snapshot
			StateController.snapshot = snapshot
			changedEvent:Fire(snapshot, StateController.previous)
		end
	end)
	StateController.send(Remotes.ToServer.RequestSync)
end

return StateController
