--!strict
--[[
	게임 패스·개발자 상품.
	  - 패스 보유: GamePassCache(실패는 캐시하지 않고 재시도). 구매 완료 이벤트로 즉시 반영.
	  - 개발자 상품: MarketplaceService.ProcessReceipt 는 이 파일에서 한 번만 지정한다(단일 콜백).
	    ReceiptProcessor 가 PurchaseId 를 프로필에 기록해 같은 영수증을 두 번 지급하지 않는다.
	  - 개발자 상품은 플레이어가 고른 꾸미기 하나만 준다(랜덤 없음). 이미 가진 것은 구매 창을 띄우지 않는다.
	  - 보스전 중에는 구매 창을 띄우지 않는다(전투 화면 결제 유도 금지).
	  - id 가 0(아직 Creator Hub 에서 안 만듦)인 상품은 구매 창을 띄우지 않는다.
	  - Studio 테스트용: 서버 속성 DebugPasses(예: "weapon_skin_pack,extra_save_slots")로 패스를 켤 수 있다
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
local Account = require(Game.Account)
local Monetization = require(Game.Config.Monetization)

local MonetizationService = {}

local passCache =
	GamePassCache.new({ marketplace = MarketplaceService :: any, attempts = 3, wait = task.wait })
local owned: { [Player]: { [string]: boolean } } = {}
local processor: ReceiptProcessor.ReceiptProcessor
local isBusy: (Player) -> boolean = function(_player: Player)
	return false
end

local productKeyById: { [number]: string } = {}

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

-- Roblox Premium 회원인가(품질 Phase 6 Premium 친화 훅). 실패하면 아니라고 본다.
function MonetizationService.isPremium(player: Player): boolean
	local ok, name = pcall(function()
		return (player :: any).MembershipType.Name
	end)
	return ok and name == "Premium"
end

function MonetizationService.passesFor(player: Player): { [string]: boolean }
	local result = table.clone(owned[player] or {})
	for key in debugPasses() do
		result[key] = true
	end
	-- Premium 회원: Premium 전용 외형 + 함께 여는 편의(그 편의가 켜져 있을 때만). 판매·결제와 무관.
	local premium = Monetization.PREMIUM
	if premium.enabled and MonetizationService.isPremium(player) then
		result.premium = true
		local convenience = premium.convenience
		local pass = if convenience then Monetization.passByKey[convenience] else nil
		if pass and Monetization.isEnabled(pass) then
			result[pass.key] = true
		end
	end
	return result
end

-- 보스전 중인지 알려 주는 함수(BossService 가 넣는다)
function MonetizationService.setBusyCheck(fn: (Player) -> boolean)
	isBusy = fn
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

local function findPlayer(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

function MonetizationService.init()
	for _, product in Monetization.products do
		if product.id > 0 then
			productKeyById[product.id] = product.key
		end
	end
	local handlers: { [string]: ReceiptProcessor.Handler } = {}
	for _, product in Monetization.products do
		local key = product.key
		handlers[key] = function(profileCopy, _receipt)
			return Account.grantProduct(profileCopy, key), nil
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

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		GamePassCache.grant(passCache, player.UserId, passId)
		for _, pass in Monetization.passes do
			if pass.id == passId then
				local set = owned[player] or {}
				owned[player] = set
				set[pass.key] = true
			end
		end
		NetService.notify(player, "msg.purchase_thanks")
		Bus.passesChanged:fire(player)
		Bus.dirty:fire(player)
	end)

	Bus.profileLoaded:connect(refreshPasses)
	-- Premium 가입·해지가 게임 중에 바뀌면 외형 보유를 다시 보낸다
	pcall(function()
		Players.PlayerMembershipChanged:Connect(function(player: Player)
			Bus.passesChanged:fire(player)
			Bus.dirty:fire(player)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		GamePassCache.clear(passCache, player.UserId)
	end)

	NetService.on("PromptPurchase", function(player: Player, key: string)
		if isBusy(player) then
			NetService.notify(player, "shop.busy")
			return
		end
		local pass = Monetization.passByKey[key]
		local any = pass or Monetization.productByKey[key]
		if any and not Monetization.isEnabled(any) then
			NetService.notify(player, "shop.not_ready") -- 꺼 둔 상품(소유자 결정 전)
			return
		end
		if pass then
			if MonetizationService.passesFor(player)[key] then
				NetService.notify(player, "shop.owned")
				return
			end
			if pass.id <= 0 then
				NetService.notify(player, "shop.not_ready")
				return
			end
			MarketplaceService:PromptGamePassPurchase(player, pass.id)
			return
		end
		local product = Monetization.productByKey[key]
		if product then
			local profile = DataService.get(player)
			if profile and Account.ownsProductItem(profile, key) then
				NetService.notify(player, "shop.owned")
				return
			end
			if product.id <= 0 then
				NetService.notify(player, "shop.not_ready")
				return
			end
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
	end)
end

return MonetizationService
