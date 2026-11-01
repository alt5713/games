--!strict
--[[
	게임 패스·개발자 상품.
	  - 패스 보유: GamePassCache(실패는 캐시하지 않고 재시도). 구매 완료 이벤트로 즉시 반영.
	  - 개발자 상품: MarketplaceService.ProcessReceipt 는 이 파일에서 한 번만 지정한다(단일 콜백).
	    ReceiptProcessor 가 PurchaseId 를 프로필에 기록해 같은 영수증을 두 번 지급하지 않는다.
	  - id 가 0(아직 Creator Hub 에서 안 만듦)인 상품은 구매 창을 띄우지 않는다.
	  - enabled = false(애매한 상품, 결정 대기)도 구매 창을 띄우지 않는다. 이미 산 영수증은 그대로 지급한다.
	  - Premium 회원 판정(isPremium)과 가입 권유(promptPremium, 기본 끔).
	  - Studio 테스트용: 패스 id 가 0 이면 서버 속성 DebugPasses(예: "auto_sell,vip")로 켤 수 있다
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
local Actions = require(Game.Actions)
local Monetization = require(Game.Config.Monetization)

local MonetizationService = {}

--[[
	공유 파일 호환(별광맥 항로 C 도 이 서비스를 쓴다): C 의 Config/Monetization 에는 Quality Phase 6 필드
	(allPasses·allPassByKey·premium·enabled)가 없을 수 있으므로 없으면 예전 동작으로 돌아간다.
	  - allPasses 없음 → passes, allPassByKey 없음 → passByKey
	  - enabled 없음(nil) → 켜진 것으로 본다
	  - premium 없음 → Premium 혜택 없음
]]
local config: any = Monetization
local ALL_PASSES: { any } = config.allPasses or config.passes
local ALL_PASS_BY_KEY: { [string]: any } = config.allPassByKey or config.passByKey
local PREMIUM: any = config.premium or { ENABLED = false, UPSELL_PROMPT_ENABLED = false }

local function isEnabled(entry: any): boolean
	return entry.enabled ~= false
end

local passCache =
	GamePassCache.new({ marketplace = MarketplaceService :: any, attempts = 3, wait = task.wait })
local owned: { [Player]: { [string]: boolean } } = {}
local processor: ReceiptProcessor.ReceiptProcessor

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

-- Roblox Premium 회원인지(외형·편의 혜택용). 확인 실패는 "아님"
function MonetizationService.isPremium(player: Player): boolean
	if not PREMIUM.ENABLED then
		return false
	end
	local ok, premium = pcall(function()
		return player.MembershipType == Enum.MembershipType.Premium
	end)
	return ok and premium == true
end

--[[
	Premium 가입 권유 창(PromptPremiumPurchase). 아이 대상 게임이라 애매해서 기본 끔(Config: UPSELL_PROMPT_ENABLED).
	켜기로 결정하면 상점 창의 Premium 줄에서 부른다(원격은 그때 추가).
]]
function MonetizationService.promptPremium(player: Player): boolean
	if not PREMIUM.UPSELL_PROMPT_ENABLED or MonetizationService.isPremium(player) then
		return false
	end
	return pcall(function()
		MarketplaceService:PromptPremiumPurchase(player)
	end)
end

function MonetizationService.passesFor(player: Player): { [string]: boolean }
	local result = table.clone(owned[player] or {})
	for key in debugPasses() do
		result[key] = true
	end
	return result
end

local function refreshPasses(player: Player)
	local set = owned[player] or {}
	owned[player] = set
	for _, pass in ALL_PASSES do
		local has = GamePassCache.owns(passCache, player.UserId, pass.id)
		set[pass.key] = has
	end
	Bus.dirty:fire(player)
end

local function findPlayer(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

function MonetizationService.init()
	processor = ReceiptProcessor.forProducts({
		products = Monetization.products :: any,
		grant = function(profileCopy, key)
			return Actions.grantProduct(profileCopy, key, os.time())
		end,
		getProfile = function(userId)
			local player = findPlayer(userId)
			return if player then DataService.get(player) else nil
		end,
		save = function(userId)
			local player = findPlayer(userId)
			return player ~= nil and DataService.save(player)
		end,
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
			NetService.effect(player, "upgrade", nil, {})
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
		for _, pass in ALL_PASSES do
			if pass.id == passId then
				local set = owned[player] or {}
				owned[player] = set
				set[pass.key] = true
			end
		end
		NetService.notify(player, "msg.purchase_thanks")
		Bus.dirty:fire(player)
	end)

	Bus.profileLoaded:connect(refreshPasses)
	-- Premium 가입·해지가 게임 중에 바뀌면 혜택 표시를 다시 보낸다
	Players.PlayerMembershipChanged:Connect(function(player)
		Bus.dirty:fire(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		GamePassCache.clear(passCache, player.UserId)
	end)

	NetService.on("PromptPurchase", function(player: Player, key: string)
		local pass = ALL_PASS_BY_KEY[key]
		if pass then
			if not isEnabled(pass) then
				NetService.notify(player, "shop.disabled") -- 결정 대기(애매한 상품, README 결정 목록)
				return
			end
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
			if not isEnabled(product) then
				NetService.notify(player, "shop.disabled")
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
