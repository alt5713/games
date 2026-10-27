--!strict
-- 서버 부트스트랩. PlaceId 로 로비/매치/통합(Studio) 역할을 판정해 서비스를 초기화한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyQueue = require(ReplicatedStorage.Shared.Lobby.PartyQueue)
local PlaceConfig = require(ReplicatedStorage.Shared.Places.PlaceConfig)
local Services = script.Parent.Services
local LobbyService = require(Services.LobbyService)
local MatchService = require(Services.MatchService)
local RemoteService = require(Services.RemoteService)

local role = PlaceConfig.getRole(game.PlaceId)
print("[NeonBeatTD] server role:", role)

RemoteService.init()

local DEFAULT_LOADOUT = {
	{ defId = "kick_drummer", evolved = false },
	{ defId = "hihat_sprite", evolved = false },
}

MatchService.init({
	getLoadout = function(_player)
		return DEFAULT_LOADOUT -- Phase 4: DataService 인벤토리로 교체
	end,
	hasSpeedPass = function(_player)
		return false -- Phase 5: MonetizationService 로 교체
	end,
	consumeRevive = function(_player)
		return false
	end,
	onMatchEnd = function(_match, results)
		for _, r in results do
			print("[NeonBeatTD] result", r.player.Name, r.victory, r.gems)
		end
	end,
})

if role == "lobby" or role == "combined" then
	LobbyService.init(MatchService.start)
end

if role == "match" then
	-- 매치 Place: 첫 플레이어의 TeleportData 로 매치를 시작 (재검증 필수)
	Players.PlayerAdded:Connect(function(player)
		local joinData = player:GetJoinData()
		local data = PartyQueue.parseTeleportData(joinData and joinData.TeleportData)
		MatchService.start({ player }, data)
	end)
end
