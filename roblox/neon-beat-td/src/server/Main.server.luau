--!strict
-- 서버 부트스트랩. PlaceId 로 로비/매치/통합(Studio) 역할을 판정해 서비스를 초기화한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Meta.Cosmetics)
local PartyQueue = require(ReplicatedStorage.Shared.Lobby.PartyQueue)
local PlaceConfig = require(ReplicatedStorage.Shared.Places.PlaceConfig)
local Services = script.Parent.Services
local LobbyService = require(Services.LobbyService)
local MapService = require(Services.MapService)
local MatchService = require(Services.MatchService)
local QuestService = require(Services.QuestService)
local RemoteService = require(Services.RemoteService)
local Analytics = require(Services.Analytics)
local DataService = require(Services.DataService)
local EngagementService = require(Services.EngagementService)
local MetaService = require(Services.MetaService)
local MonetizationService = require(Services.MonetizationService)
local MemoryDataStore = require(Services.MemoryDataStore)
local ReceiptProcessor = require(Services.ReceiptProcessor)

local role = PlaceConfig.getRole(game.PlaceId)
print("[NeonBeatTD] server role:", role)

RemoteService.init()

local LOBBY_SPAWN = Vector3.new(0, 6, 28)
local dataStores =
	MemoryDataStore.resolve(game:GetService("DataStoreService"), game:GetService("RunService"):IsStudio())

local data = DataService.new({
	dataStoreService = dataStores,
	jobId = if game.JobId ~= "" then game.JobId else "studio",
	now = os.time,
	wait = task.wait,
	onLockLost = function(userId)
		-- 다른 서버가 이 유저의 데이터를 가져갔다: 이 서버에서는 더 이상 저장할 수 없으므로 내보낸다
		local player = Players:GetPlayerByUserId(userId)
		if player then
			player:Kick("다른 서버에서 접속되었어요. / You joined from another server.")
		end
	end,
})

-- 매치 Place: 첫 플레이어의 TeleportData(재검증)로 파티 구성을 정하고,
-- 파티원 프로필이 모두 로드되면(또는 20초 후) 한 번에 매치를 시작한다.
local pendingParty: { data: any, ready: { Player }, started: boolean }? = nil
local PARTY_WAIT = 20

local function startPending()
	local pending = pendingParty
	if pending and not pending.started then
		pending.started = true
		MatchService.start(pending.ready, pending.data)
	end
end

local function onMatchPlayerReady(player: Player)
	local joinData = player:GetJoinData()
	if not pendingParty then
		pendingParty = {
			data = PartyQueue.parseTeleportData(joinData and joinData.TeleportData),
			ready = {},
			started = false,
		}
		task.delay(PARTY_WAIT, startPending)
	end
	local pending = pendingParty :: any
	if pending.started then
		-- 늦게 온 플레이어: 이미 시작된 매치에는 합류시키지 않고 혼자 시작 (MVP 단순화)
		MatchService.start({ player }, pending.data)
		return
	end
	table.insert(pending.ready, player)
	local expected = #pending.data.party
	if expected == 0 or #pending.ready >= expected then
		startPending()
	end
end

local analytics = Analytics.new(game:GetService("AnalyticsService"))
EngagementService.init({
	data = data,
	push = function(player)
		MetaService.push(player)
	end,
	now = os.time,
	analytics = analytics,
	referralStore = dataStores:GetDataStore(EngagementService.REFERRAL_STORE),
})

local monetization
local processor = ReceiptProcessor.new({
	data = data,
	receiptStore = dataStores:GetDataStore(ReceiptProcessor.STORE_NAME),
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
	inMatch = function(player)
		return MatchService.getMatch(player) ~= nil
	end,
	onLoaded = function(player, profile)
		EngagementService.onLoaded(player, profile)
		-- 같은 서버로 재접속했으면 진행 중이던 매치에 다시 합류
		if MatchService.tryRejoin(player) then
			return
		end
		if role == "match" then
			onMatchPlayerReady(player)
		end
	end,
	beforeRelease = function(player)
		MatchService.handleLeave(player) -- 중간 정산(보석)은 프로필이 아직 로드된 상태에서
		EngagementService.beforeRelease(player)
	end,
})
monetization:start()

QuestService.init({
	data = data,
	push = MetaService.push,
	now = os.time,
	onDailyClaimed = EngagementService.dailyClaimed,
})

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
	lobbySpawn = LOBBY_SPAWN,
	unitGlow = function(userId)
		local profile = data:get(userId)
		return if profile then Cosmetics.equippedColor(profile, "unitGlow") else nil
	end,
	applyGemBonuses = function(player, gems)
		return monetization:applyGemBonuses(player, gems)
	end,
	grantGems = function(player, gems, _reason)
		local granted = monetization:applyGemBonuses(player, gems)
		if granted <= 0 then
			return 0
		end
		local ok = data:update(player.UserId, function(profile)
			profile.gems += granted
			return true
		end)
		return if ok then granted else 0
	end,
	onStat = function(player, stat, amount)
		if stat == "endlessWave" then
			QuestService.record(player, "endless", amount)
		elseif stat == "waves" or stat == "place" then
			QuestService.record(player, stat, amount)
		end
		EngagementService.record(player, stat, amount, MatchService.getMatch(player))
	end,
	onMatchEnd = function(match, results)
		for _, r in results do
			if r.kills > 0 then
				QuestService.record(r.player, "kill", r.kills)
			end
			if r.victory then
				QuestService.record(r.player, "win", 1)
			end
			EngagementService.matchFinished(r.player, match, r.victory)
			data:update(r.player.UserId, function(profile)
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
