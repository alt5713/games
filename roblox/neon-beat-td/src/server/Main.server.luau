--!strict
-- 서버 부트스트랩. PlaceId 로 로비/매치/통합(Studio) 역할을 판정해 서비스를 초기화한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyQueue = require(ReplicatedStorage.Shared.Lobby.PartyQueue)
local PlaceConfig = require(ReplicatedStorage.Shared.Places.PlaceConfig)
local Services = script.Parent.Services
local LobbyService = require(Services.LobbyService)
local MapService = require(Services.MapService)
local MatchService = require(Services.MatchService)
local QuestService = require(Services.QuestService)
local RemoteService = require(Services.RemoteService)
local DataService = require(Services.DataService)
local MetaService = require(Services.MetaService)
local MonetizationService = require(Services.MonetizationService)
local ReceiptProcessor = require(Services.ReceiptProcessor)

local role = PlaceConfig.getRole(game.PlaceId)
print("[NeonBeatTD] server role:", role)

RemoteService.init()

local data = DataService.new({
	dataStoreService = game:GetService("DataStoreService"),
	jobId = if game.JobId ~= "" then game.JobId else "studio",
	now = os.time,
	wait = task.wait,
})

local monetization
local processor = ReceiptProcessor.new({
	data = data,
	receiptStore = game:GetService("DataStoreService"):GetDataStore(ReceiptProcessor.STORE_NAME),
	isPlayerInGame = function(userId)
		return Players:GetPlayerByUserId(userId) ~= nil
	end,
	now = os.time,
	onGranted = function(userId, _product)
		local player = Players:GetPlayerByUserId(userId)
		if player then
			RemoteService.fire("Notify", player, "notify.purchaseThanks")
			MetaService.push(player)
		end
	end,
})
monetization = MonetizationService.new({
	marketplace = game:GetService("MarketplaceService"),
	players = Players,
	processor = processor,
	wait = task.wait,
	onChanged = function(player, _reason)
		MetaService.push(player)
	end,
})

MetaService.init({
	data = data,
	hasExtraSlots = function(player)
		return monetization:owns(player, "extraSlots")
	end,
	isPremium = function(player)
		return monetization:isPremium(player)
	end,
	ownsPass = function(player, key)
		return monetization:owns(player, key)
	end,
})
monetization:start()

QuestService.init({ data = data, push = MetaService.push, now = os.time })

RemoteService.on("PromptPurchase", function(player, kind, key)
	local ok, reason = monetization:prompt(player, kind, key)
	if not ok and reason == "not_configured" then
		RemoteService.fire("Notify", player, "notify.notConfigured")
	end
end)

MatchService.init({
	getLoadout = MetaService.getLoadout,
	hasSpeedPass = function(player)
		return monetization:owns(player, "speed2x")
	end,
	consumeRevive = function(player)
		local consumed = false
		data:update(player.UserId, function(profile)
			if profile.reviveTokens > 0 then
				profile.reviveTokens -= 1
				consumed = true
				return true
			end
			return false
		end)
		if consumed then
			RemoteService.fire("Notify", player, "notify.reviveUsed")
			MetaService.push(player)
		end
		return consumed
	end,
	buildMap = MapService.build,
	onStat = function(player, stat, amount)
		if stat == "endlessWave" then
			QuestService.record(player, "endless", amount)
		else
			QuestService.record(player, stat, amount) -- "waves" | "place"
		end
	end,
	onMatchEnd = function(match, results)
		for _, r in results do
			if r.kills > 0 then
				QuestService.record(r.player, "kill", r.kills)
			end
			if r.victory then
				QuestService.record(r.player, "win", 1)
			end
			data:update(r.player.UserId, function(profile)
				profile.gems += monetization:applyGemBonuses(r.player, r.gems)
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
