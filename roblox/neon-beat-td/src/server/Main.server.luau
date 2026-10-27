--!strict
-- 서버 부트스트랩. PlaceId 로 로비/매치/통합(Studio) 역할을 판정해 서비스를 초기화한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaceConfig = require(ReplicatedStorage.Shared.Places.PlaceConfig)
local Services = script.Parent.Services
local RemoteService = require(Services.RemoteService)
local LobbyService = require(Services.LobbyService)

local role = PlaceConfig.getRole(game.PlaceId)
print("[NeonBeatTD] server role:", role)

RemoteService.init()

local function startMatch(players: { Player }, data: any)
	-- Phase 3 이후 MatchService 로 연결
	print("[NeonBeatTD] match requested", data.mapId, data.modeId, #players)
end

if role == "lobby" or role == "combined" then
	LobbyService.init(startMatch)
end
