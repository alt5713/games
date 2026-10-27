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
local DataService = require(Services.DataService)
local MetaService = require(Services.MetaService)

local role = PlaceConfig.getRole(game.PlaceId)
print("[NeonBeatTD] server role:", role)

RemoteService.init()

local data = DataService.new({
	dataStoreService = game:GetService("DataStoreService"),
	jobId = if game.JobId ~= "" then game.JobId else "studio",
	now = os.time,
	wait = task.wait,
})

MetaService.init({
	data = data,
	hasExtraSlots = function(_player)
		return false -- Phase 5: MonetizationService 로 교체
	end,
})

MatchService.init({
	getLoadout = MetaService.getLoadout,
	hasSpeedPass = function(_player)
		return false -- Phase 5: MonetizationService 로 교체
	end,
	consumeRevive = function(_player)
		return false
	end,
	onMatchEnd = function(match, results)
		for _, r in results do
			data:update(r.player.UserId, function(profile)
				profile.gems += r.gems
				profile.stats.matches += 1
				if r.victory then
					profile.stats.wins += 1
				end
				if match.modeId == "endless" then
					profile.stats.bestEndless = math.max(profile.stats.bestEndless, match.state.sim.wave)
				end
				return true
			end)
			MetaService.push(r.player)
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
		local teleportData = PartyQueue.parseTeleportData(joinData and joinData.TeleportData)
		MatchService.start({ player }, teleportData)
	end)
end
