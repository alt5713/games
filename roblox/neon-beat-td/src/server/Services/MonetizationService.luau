--!strict
-- 게임 패스 소유 캐시, 개발자 상품 영수증(ProcessReceipt 단일 등록), Premium 처리.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Monetization.Config)

local MonetizationService = {}
MonetizationService.__index = MonetizationService

export type Options = {
	marketplace: any, -- MarketplaceService
	players: any, -- Players
	processor: any, -- ReceiptProcessor
	onChanged: ((player: any, reason: string) -> ())?,
	wait: ((number) -> ())?,
}

local receiptRegistered = false

function MonetizationService.new(opts: Options)
	local self = setmetatable({}, MonetizationService)
	self.marketplace = opts.marketplace
	self.players = opts.players
	self.processor = opts.processor
	self.onChanged = opts.onChanged
	self.wait = opts.wait or function(_s: number) end
	self.ownership = {} :: { [number]: { [string]: boolean } } -- userId → passKey → 소유
	return self
end

-- 패스 소유 여부 로드 (UserOwnsGamePassAsync 는 실패할 수 있으므로 재시도, 실패 시 미소유로 간주)
function MonetizationService:loadOwnership(player: any)
	local cache = self.ownership[player.UserId] or {}
	self.ownership[player.UserId] = cache
	for _, pass in Config.passes do
		if pass.id == 0 or cache[pass.key] then
			continue
		end
		for attempt = 1, 3 do
			local ok, owns = pcall(function()
				return self.marketplace:UserOwnsGamePassAsync(player.UserId, pass.id)
			end)
			if ok then
				cache[pass.key] = owns == true
				break
			elseif attempt < 3 then
				self.wait(attempt)
			end
		end
	end
end

function MonetizationService:owns(player: any, key: string): boolean
	local cache = self.ownership[player.UserId]
	return cache ~= nil and cache[key] == true
end

function MonetizationService:isPremium(player: any): boolean
	return player.MembershipType == Enum.MembershipType.Premium
end

function MonetizationService:applyGemBonuses(player: any, base: number): number
	return Config.applyGemBonuses(base, self:owns(player, "gems2x"), self:isPremium(player))
end

-- 구매 프롬프트 (클라이언트 요청 검증). 반환: (ok, reason)
function MonetizationService:prompt(player: any, kind: any, key: any): (boolean, string?)
	if kind == "premium" then
		if self:isPremium(player) then
			return false, "already_premium"
		end
		self.marketplace:PromptPremiumPurchase(player)
		return true, nil
	end
	if type(key) ~= "string" then
		return false, "bad_key"
	end
	if kind == "pass" then
		local pass = Config.passByKey(key)
		if not pass then
			return false, "bad_key"
		end
		if pass.id == 0 then
			return false, "not_configured"
		end
		if self:owns(player, pass.key) then
			return false, "already_owned"
		end
		self.marketplace:PromptGamePassPurchase(player, pass.id)
		return true, nil
	elseif kind == "product" then
		local product = Config.productByKey(key)
		if not product then
			return false, "bad_key"
		end
		if product.id == 0 then
			return false, "not_configured"
		end
		self.marketplace:PromptProductPurchase(player, product.id)
		return true, nil
	end
	return false, "bad_kind"
end

function MonetizationService:_onPassPurchaseFinished(player: any, passId: number, purchased: boolean)
	if not purchased then
		return
	end
	local pass = Config.passById(passId)
	if not pass then
		return
	end
	local cache = self.ownership[player.UserId] or {}
	self.ownership[player.UserId] = cache
	cache[pass.key] = true
	if self.onChanged then
		self.onChanged(player, "pass:" .. pass.key)
	end
end

function MonetizationService:start()
	-- ProcessReceipt 는 게임 전체에서 단 하나만 등록되어야 한다
	assert(not receiptRegistered, "ProcessReceipt already registered")
	receiptRegistered = true
	self.marketplace.ProcessReceipt = function(receiptInfo)
		return self.processor:process(receiptInfo)
	end

	self.marketplace.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		self:_onPassPurchaseFinished(player, passId, purchased)
	end)

	self.players.PlayerAdded:Connect(function(player)
		self:loadOwnership(player)
		if self.onChanged then
			self.onChanged(player, "ownership")
		end
	end)
	for _, player in self.players:GetPlayers() do
		self:loadOwnership(player)
	end
	self.players.PlayerRemoving:Connect(function(player)
		self.ownership[player.UserId] = nil
	end)
	self.players.PlayerMembershipChanged:Connect(function(player)
		if self.onChanged then
			self.onChanged(player, "membership")
		end
	end)
end

-- 테스트 전용: 단일 등록 플래그 초기화
function MonetizationService._resetForTests()
	receiptRegistered = false
end

return MonetizationService
