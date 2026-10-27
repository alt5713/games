--!strict
--[[
	수익화 서비스.
	  - ProcessReceipt 콜백은 이 파일에서 단 한 번만 등록한다(다른 곳에서 대입 금지).
	  - 게임 패스: GamePassCache + PromptGamePassPurchaseFinished
	  - Premium: 소소한 편의 보너스(+10% 팬), PlayerMembershipChanged 반영
	다른 서비스는 registerProductHandler 로 상품 지급 로직을 추가한다(예: 행운 연습생 뽑기).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Benefits = require(ReplicatedStorage.Shared.Monetization.Benefits)
local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
local Config = require(ReplicatedStorage.Shared.Monetization.Config)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Income = require(ReplicatedStorage.Shared.Economy.Income)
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

local function refreshAttributes(player: Player)
	local owned = MonetizationService.ownedPasses(player)
	player:SetAttribute("VipSkin", Benefits.vipSkin(owned))
	player:SetAttribute("Premium", MonetizationService.isPremium(player))
end

local function playerById(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

-- ── 기본 상품 지급 ─────────────────────────────────────────────────────

local function currentPerSecond(player: Player?, profile: any): number
	if player == nil then
		return Income.perSecond(profile.owned)
	end
	return Income.perSecond(profile.owned, TycoonService.multiplierFor(player, profile))
end

local function fanPackHandler(key: string): ReceiptProcessor.Handler
	return function(profile, receipt)
		local player = playerById(receipt.PlayerId)
		local amount = Benefits.fanPackAmount(key, currentPerSecond(player, profile))
		TycoonService.bank(profile, amount)
		return true,
			function()
				if player then
					NetService.notify(player, "msg.purchase_thanks", { amount = Format.short(amount) })
					TycoonService.sync(player)
				end
			end
	end
end

local function buildBoostHandler(profile: any, receipt: ReceiptProcessor.ReceiptInfo)
	local player = playerById(receipt.PlayerId)
	local finished = BuildRules.finishNow(profile)
	if finished == nil then
		-- 건설 중이 아닐 때 구매되면 손해가 없도록 소형 팬 묶음으로 대신 지급한다.
		TycoonService.bank(profile, Benefits.fanPackAmount("fans_small", currentPerSecond(player, profile)))
	end
	return true,
		function()
			if player then
				NetService.notify(player, if finished then "msg.construction_done" else "msg.purchase_thanks")
				TycoonService.render(player)
				TycoonService.sync(player)
			end
		end
end

-- ── 수명 주기 ───────────────────────────────────────────────────────────

function MonetizationService.init()
	MonetizationService.registerProductHandler("fans_small", fanPackHandler("fans_small"))
	MonetizationService.registerProductHandler("fans_large", fanPackHandler("fans_large"))
	MonetizationService.registerProductHandler("build_boost", buildBoostHandler)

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
	end)

	Players.PlayerMembershipChanged:Connect(function(player)
		refreshAttributes(player)
		TycoonService.sync(player)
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

	TycoonService.addMultiplierProvider(function(player)
		return Benefits.fanMultiplier(
			MonetizationService.ownedPasses(player),
			MonetizationService.isPremium(player)
		)
	end)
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
