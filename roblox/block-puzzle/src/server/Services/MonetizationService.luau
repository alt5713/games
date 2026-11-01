--!strict
--[[
	게임 패스·개발자 상품.
	  - 패스 보유: GamePassCache(실패는 캐시하지 않고 재시도). 구매 완료 이벤트가 오면 API 로 다시 확인하고 반영.
	  - 개발자 상품: MarketplaceService.ProcessReceipt 는 이 파일에서 한 번만 지정한다(단일 콜백).
	    ReceiptProcessor 가 PurchaseId 를 프로필에 기록해 같은 영수증을 두 번 지급하지 않는다.
	  - id 가 0(아직 Creator Hub 에서 안 만듦)인 상품은 구매 창을 띄우지 않는다.
	  - Studio 테스트용: 서버 속성 DebugPasses(예: "hint_unlimited,skin_pack,big_plot")로 패스를 켤 수 있다
	    (Studio 에서만 동작).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local GamePassCache = require(script.Parent.Parent.Engine.GamePassCache)
local NetService = require(script.Parent.NetService)
local ReceiptProcessor = require(script.Parent.Parent.Engine.ReceiptProcessor)

local Game = ReplicatedStorage.Shared.Game
local Monetization = require(Game.Config.Monetization)
local Progress = require(Game.Progress)

local MonetizationService = {}

local passCache =
	GamePassCache.new({ marketplace = MarketplaceService :: any, attempts = 3, wait = task.wait })
local owned: { [Player]: { [string]: boolean } } = {}
local processor: ReceiptProcessor.ReceiptProcessor

local productKeyById: { [number]: string } = {}
for _, product in Monetization.products do
	if product.id > 0 then
		productKeyById[product.id] = product.key
	end
end

local function debugPasses(): { [string]: boolean }
	local result = {}
	if not RunService:IsStudio() then
		return result
	end
	local raw = workspace:GetAttribute("DebugPasses")
	if type(raw) == "string" then
		for key in raw:gmatch("[%w_]+") do
			result[key] = true
		end
	end
	return result
end

-- Roblox Premium 회원인지(Monetization.PREMIUM 훅: 전용 외형·저장 칸 +1). 실패하면 아님으로 본다.
function MonetizationService.isPremium(player: Player): boolean
	if not Monetization.PREMIUM.enabled then
		return false
	end
	local ok, premium = pcall(function()
		return (player :: any).MembershipType == Enum.MembershipType.Premium
	end)
	return ok and premium == true
end

function MonetizationService.passesFor(player: Player): { [string]: boolean }
	local result = table.clone(owned[player] or {})
	for key in debugPasses() do
		result[key] = true
	end
	if MonetizationService.isPremium(player) then
		result[Monetization.PREMIUM.key] = true
	end
	return result
end

local function refreshPasses(player: Player)
	local set = owned[player] or {}
	owned[player] = set
	for _, pass in Monetization.passes do
		set[pass.key] = GamePassCache.owns(passCache, player.UserId, pass.id)
	end
	Bus.passesChanged:fire(player)
	Bus.dirty:fire(player)
end

MonetizationService.VERIFY_RETRY_DELAYS = { 2, 4, 8 }

function MonetizationService.passKeyForId(passId: number): string?
	if type(passId) ~= "number" or passId <= 0 then
		return nil
	end
	for _, pass in Monetization.passes do
		if pass.id == passId then
			return pass.key
		end
	end
	return nil
end

local function findPlayer(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

function MonetizationService.init()
	local handlers: { [string]: ReceiptProcessor.Handler } = {}
	for _, product in Monetization.products do
		local key = product.key
		handlers[key] = function(profileCopy, _receipt)
			return Progress.grantProduct(profileCopy, key), nil
		end
	end
	processor = ReceiptProcessor.new({
		getProfile = function(userId)
			local player = findPlayer(userId)
			return if player then DataService.get(player) else nil
		end,
		save = function(userId)
			local player = findPlayer(userId)
			return player ~= nil and DataService.save(player)
		end,
		productKeyForId = function(productId)
			return productKeyById[productId]
		end,
		handlers = handlers,
		log = function(message)
			warn("[Receipt] " .. message)
		end,
	})
end

function MonetizationService.start()
	-- ★ ProcessReceipt 단일 콜백: 게임 전체에서 여기서만 지정한다.
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local decision = ReceiptProcessor.process(processor, receiptInfo :: any)
		local player = findPlayer(receiptInfo.PlayerId)
		if decision == "PurchaseGranted" and player then
			NetService.notify(player, "msg.purchase_thanks")
			Bus.dirty:fire(player)
		end
		return if decision == "PurchaseGranted"
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- 구매 완료 신호만 믿지 않고 UserOwnsGamePassAsync 로 다시 확인한 뒤 반영한다.
	-- 구매 직후에는 보유 확인이 늦게 반영될 수 있어서 VERIFY_RETRY_DELAYS 간격으로 몇 번 더 확인한다.
	-- 끝내 확인되지 않으면 안내만 한다(다음 접속 때 refreshPasses 가 다시 확인).
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		local key = MonetizationService.passKeyForId(passId)
		if key == nil then
			return
		end
		task.spawn(function()
			local attempts = #MonetizationService.VERIFY_RETRY_DELAYS + 1
			for attempt = 1, attempts do
				if player.Parent == nil then
					return
				end
				local owns = GamePassCache.verify(passCache, player.UserId, passId)
				if owns then
					local set = owned[player] or {}
					owned[player] = set
					set[key] = true
					NetService.notify(player, "msg.purchase_thanks")
					Bus.passesChanged:fire(player)
					Bus.dirty:fire(player)
					return
				end
				local delay = MonetizationService.VERIFY_RETRY_DELAYS[attempt]
				if delay then
					task.wait(delay)
				end
			end
			NetService.notify(player, "msg.purchase_pending")
		end)
	end)

	Bus.profileLoaded:connect(refreshPasses)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		GamePassCache.clear(passCache, player.UserId)
	end)

	-- Premium 가입·해지가 게임 안에서 바뀌면 외형·저장 칸을 바로 다시 계산한다.
	pcall(function()
		(Players :: any).PlayerMembershipChanged:Connect(function(player: Player)
			Bus.passesChanged:fire(player)
			Bus.dirty:fire(player)
		end)
	end)

	NetService.on("PromptPurchase", function(player: Player, key: string)
		if not Monetization.purchasable[key] then
			NetService.notify(player, "shop.not_ready") -- 비활성 상품(원격 검증에서 이미 거부되지만 한 번 더)
			return
		end
		local pass = Monetization.passByKey[key]
		if pass then
			if pass.id <= 0 then
				NetService.notify(player, "shop.not_ready")
				return
			end
			if MonetizationService.passesFor(player)[key] then
				NetService.notify(player, "shop.owned")
				return
			end
			MarketplaceService:PromptGamePassPurchase(player, pass.id)
			return
		end
		local product = Monetization.productByKey[key]
		if product then
			if product.id <= 0 then
				NetService.notify(player, "shop.not_ready")
				return
			end
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
	end)
end

return MonetizationService
