--!strict
--[[
	플레이어 데이터(프로필) 보관. Phase 2 에서는 메모리 전용이며 Phase 3 에서 세션 락 저장소가 붙는다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)

type Profile = ProfileTemplate.Profile

local PlayerDataService = {}

local profiles: { [Player]: Profile } = {}
local loadedListeners: { (Player, Profile) -> () } = {}

function PlayerDataService.get(player: Player): Profile?
	return profiles[player]
end

function PlayerDataService.onLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedListeners, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile)
	end
end

local function onPlayerAdded(player: Player)
	local profile = ProfileTemplate.new()
	profiles[player] = profile
	for _, callback in loadedListeners do
		task.spawn(callback, player, profile)
	end
end

function PlayerDataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		profiles[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

function PlayerDataService.players(): { [Player]: Profile }
	return profiles
end

return PlayerDataService
