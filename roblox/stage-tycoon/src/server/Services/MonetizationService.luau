--!strict
--[[
	수익화 서비스 — 편의·외형만 판다(재화 판매·생산 배수·유료 뽑기 없음).
	  - ProcessReceipt 콜백은 이 파일에서 단 한 번만 등록한다(다른 곳에서 대입 금지).
	  - 게임 패스: GamePassCache + PromptGamePassPurchaseFinished
	    auto_collect(편의) · vip_lights / neon_pack(조명 꾸미기)
	  - 개발자 상품: build_boost(즉시 건설, 편의) · cheer_fireworks(불꽃놀이 연출, 외형)
	  - Premium: 수집기 보관 한도 2배(편의) + 전용 조명 꾸미기, PlayerMembershipChanged 반영
	다른 서비스는 registerProductHandler 로 상품 지급 로직을 추가할 수 있다(Config.Products 에 있는 키만).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Benefits = require(ReplicatedStorage.Shared.Monetization.Benefits)
local Config = require(ReplicatedStorage.Shared.Monetization.Config)
local CosmeticCatalog = require(ReplicatedStorage.Shared.Cosmetics.Catalog)
local Grants = require(ReplicatedStorage.Shared.Monetization.Grants)
local Proposed = require(ReplicatedStorage.Shared.Monetization.Proposed)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local GamePassCache = require(script.Parent.Parent.Lib.GamePassCache)
local ReceiptProcessor = require(script.Parent.Parent.Lib.ReceiptProcessor)

local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local TycoonService = require(script.Parent.TycoonService)

local MonetizationService = {}

local passCache = GamePassCache.new({
	marketplace = MarketplaceService :: any,
	wait = function(seconds)
		task.wait(seconds)
	end,
})
local handlers: { [string]: ReceiptProcessor.Handler } = {}
local entitlementListeners: { (Player) -> () } = {}

-- 게임 패스·Premium 보유가 바뀌었을 때(구매·가입·해지) 알림. 이름표·조명 등 외형 갱신용.
function MonetizationService.onEntitlementsChanged(callback: (Player) -> ())
	table.insert(entitlementListeners, callback)
end

local function entitlementsChanged(player: Player)
	for _, callback in entitlementListeners do
		task.spawn(callback, player)
	end
end
local processor: ReceiptProcessor.ReceiptProcessor
local receiptRegistered = false

function MonetizationService.registerProductHandler(key: string, handler: ReceiptProcessor.Handler)
	assert(Config.Products[key], "unknown product key " .. key)
	assert(handlers[key] == nil, "duplicate product handler " .. key)
	handlers[key] = handler
end

-- 캐시만 본다(양보 없음). 틱 루프·스냅샷에서 사용.
function MonetizationService.ownedPasses(player: Player): { [string]: boolean }
	local owned = {}
	for key, pass in Config.GamePasses do
		if GamePassCache.cached(passCache, player.UserId, pass.id) then
			owned[key] = true
		end
	end
	return owned
end

-- API 로 보유 여부를 채운다(양보함). 입장 시와 실패분 재시도에 사용.
local function fetchPasses(player: Player): boolean
	local allKnown = true
	for _, pass in Config.GamePasses do
		local _, known = GamePassCache.owns(passCache, player.UserId, pass.id)
		allKnown = allKnown and known
	end
	return allKnown
end

function MonetizationService.isPremium(player: Player): boolean
	return player.MembershipType == Enum.MembershipType.Premium
end

-- 꾸미기 보유 근거(게임 패스·Premium). 프로필에 저장하지 않고 매번 계산한다.
function MonetizationService.entitlements(player: Player): CosmeticCatalog.Entitlements
	return {
		passes = MonetizationService.ownedPasses(player),
		premium = MonetizationService.isPremium(player),
	}
end

local function refreshAttributes(player: Player)
	player:SetAttribute("Premium", MonetizationService.isPremium(player))
end

local function playerById(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

-- ── 상품 지급 (재화 없음: 편의·외형) ─────────────────────────────────

local function buildBoostHandler(profile: any, receipt: ReceiptProcessor.ReceiptInfo)
	local player = playerById(receipt.PlayerId)
	local result = Grants.buildBoost(profile, os.time())
	return true,
		function()
			if player then
				NetService.notify(
					player,
					if result == "finished" then "msg.construction_done" else "msg.boost_stored"
				)
				TycoonService.render(player)
				TycoonService.sync(player)
			end
		end
end

local function fireworksHandler(profile: any, receipt: ReceiptProcessor.ReceiptInfo)
	local player = playerById(receipt.PlayerId)
	Grants.fireworks(profile)
	return true,
		function()
			if player then
				NetService.fireAll(Remotes.ToClient.Celebrate, {
					userId = player.UserId,
					slot = player:GetAttribute("PlotSlot"),
				})
				NetService.notify(player, "msg.purchase_thanks")
			end
		end
end

-- ── 수명 주기 ───────────────────────────────────────────────────────────

function MonetizationService.init()
	MonetizationService.registerProductHandler("build_boost", buildBoostHandler)
	MonetizationService.registerProductHandler("cheer_fireworks", fireworksHandler)

	processor = ReceiptProcessor.new({
		getProfile = function(userId)
			local player = playerById(userId)
			return player and PlayerDataService.get(player)
		end,
		save = function(userId)
			local player = playerById(userId)
			return player ~= nil and PlayerDataService.saveNow(player)
		end,
		productKeyForId = Config.productKeyForId,
		handlers = handlers,
		maxReceipts = Config.MAX_RECEIPTS,
		log = function(message)
			warn("[Receipt]", message)
		end,
	})
end

function MonetizationService.start()
	assert(not receiptRegistered, "ProcessReceipt must be registered exactly once")
	receiptRegistered = true
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local decision = ReceiptProcessor.process(processor, receiptInfo)
		return if decision == "PurchaseGranted"
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased or Config.passKeyForId(passId) == nil then
			return
		end
		GamePassCache.grant(passCache, player.UserId, passId)
		refreshAttributes(player)
		NetService.notify(player, "msg.purchase_thanks")
		TycoonService.render(player)
		TycoonService.sync(player)
		entitlementsChanged(player)
	end)

	Players.PlayerMembershipChanged:Connect(function(player)
		refreshAttributes(player)
		TycoonService.sync(player)
		entitlementsChanged(player)
	end)

	local function onPlayerAdded(player: Player)
		-- 실패한 조회는 최대 5분 동안 30초 간격으로 다시 시도한다.
		for _ = 1, 10 do
			local allKnown = fetchPasses(player)
			if player.Parent == nil then
				return
			end
			refreshAttributes(player)
			TycoonService.render(player)
			entitlementsChanged(player)
			if allKnown then
				return
			end
			task.wait(30)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		GamePassCache.clear(passCache, player.UserId)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	TycoonService.addCollectorCapProvider(function(player)
		return Benefits.collectorCapMultiplier(MonetizationService.isPremium(player))
	end)
	-- 제안 상품 "팬 2배"(페이투윈): FeatureFlags.doubleFansPass 가 false(기본)면 등록조차 하지 않는다.
	if Config.isProposedEnabled("double_fans") then
		local pass = Config.ProposedPasses.double_fans
		TycoonService.addMultiplierProvider(function(player)
			local owned = { double_fans = GamePassCache.cached(passCache, player.UserId, pass.id) }
			return Proposed.fanMultiplier(owned)
		end)
	end
	TycoonService.addAutoCollectProvider(function(player)
		return Benefits.autoCollect(MonetizationService.ownedPasses(player))
	end)
	TycoonService.addSnapshotContributor(function(player, _, snapshot)
		local passes = {}
		for key in MonetizationService.ownedPasses(player) do
			table.insert(passes, key)
		end
		snapshot.passes = passes
		snapshot.premium = MonetizationService.isPremium(player)
	end)
end

return MonetizationService
