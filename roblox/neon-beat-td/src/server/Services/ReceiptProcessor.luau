--!strict
-- 개발자 상품 영수증 처리 (MarketplaceService.ProcessReceipt 의 실제 로직).
-- 원칙:
--   1) 같은 PurchaseId 는 절대 두 번 지급하지 않는다 (프로필 영수증 기록 + 전역 영수증 DataStore).
--   2) 지급이 저장까지 확정되지 않으면 NotProcessedYet 을 반환해 Roblox 가 나중에 다시 호출하게 한다.
--   3) 저장 실패 시 메모리상의 지급을 되돌린다 (재시도 때 이중 지급 방지).
-- 상품은 외형(1회성)·외형 이펙트 횟수·후원뿐이다 (Monetization/Config). 이미 가진 1회성 외형의
-- 영수증이 와도(다른 기기에서 동시 구매 등) 중복 지급 없이 기록만 하고 PurchaseGranted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Monetization.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Meta.Cosmetics)
local Profile = require(ReplicatedStorage.Shared.Meta.Profile)

local ReceiptProcessor = {}
ReceiptProcessor.__index = ReceiptProcessor

ReceiptProcessor.STORE_NAME = "NBT_Receipts_v1"

export type Options = {
	data: any, -- DataService 인스턴스
	receiptStore: any, -- GlobalDataStore (감사/중복 방지용)
	isPlayerInGame: (userId: number) -> boolean,
	now: () -> number,
	productById: ((number) -> Config.Product?)?,
	onGranted: ((userId: number, product: Config.Product) -> ())?,
}

function ReceiptProcessor.new(opts: Options)
	local self = setmetatable({}, ReceiptProcessor)
	self.data = opts.data
	self.receiptStore = opts.receiptStore
	self.isPlayerInGame = opts.isPlayerInGame
	self.now = opts.now
	self.productById = opts.productById or Config.productById
	self.onGranted = opts.onGranted
	self.inFlight = {} :: { [string]: boolean }
	self.log = {} :: { { purchaseId: string, decision: string, reason: string } }
	return self
end

-- 지급 적용. 반환: 되돌리기 함수 (이 지급이 "추가한 것만" 되돌린다 — 저장 대기 중 다른 변경은 보존)
local function applyGrant(data: any, grant: Config.Grant): () -> ()
	local addedCosmetic: string? = nil
	if grant.cosmetic and Cosmetics.grant(data, grant.cosmetic) then
		addedCosmetic = grant.cosmetic
	end
	local charges = grant.charges
	if charges then
		for key, amount in charges do
			data.charges[key] = (data.charges[key] or 0) + amount
		end
	end
	-- tip: 지급할 것 없음 (감사 메시지만)
	return function()
		if addedCosmetic then
			data.cosmetics.owned[addedCosmetic] = nil
			for kind, id in data.cosmetics.equipped do
				if id == addedCosmetic then
					data.cosmetics.equipped[kind] = Cosmetics.DEFAULT[kind]
				end
			end
		end
		if charges then
			for key, amount in charges do
				data.charges[key] = math.max(0, (data.charges[key] or 0) - amount)
			end
		end
	end
end

function ReceiptProcessor:_decide(purchaseId: string, granted: boolean, reason: string)
	table.insert(
		self.log,
		{ purchaseId = purchaseId, decision = if granted then "granted" else "retry", reason = reason }
	)
	if #self.log > 200 then
		table.remove(self.log, 1)
	end
	return if granted
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

function ReceiptProcessor:_recordGlobal(purchaseId: string, userId: number, productId: number)
	pcall(function()
		self.receiptStore:SetAsync(purchaseId, { userId = userId, productId = productId, time = self.now() })
	end)
end

function ReceiptProcessor:process(receipt: any)
	if type(receipt) ~= "table" then
		return self:_decide("?", false, "bad_receipt")
	end
	local userId, productId, purchaseId = receipt.PlayerId, receipt.ProductId, receipt.PurchaseId
	if
		type(userId) ~= "number"
		or type(productId) ~= "number"
		or type(purchaseId) ~= "string"
		or purchaseId == ""
	then
		return self:_decide(tostring(purchaseId), false, "bad_receipt")
	end
	if self.inFlight[purchaseId] then
		return self:_decide(purchaseId, false, "in_flight")
	end
	local product = self.productById(productId)
	if not product then
		-- 알 수 없는 상품: 지급하지 않고 보류 (Config 에 ID 를 넣으면 다음 호출 때 처리됨)
		return self:_decide(purchaseId, false, "unknown_product")
	end

	self.inFlight[purchaseId] = true
	local decision = self:_processLocked(userId, productId, purchaseId, product)
	self.inFlight[purchaseId] = nil
	return decision
end

function ReceiptProcessor:_processLocked(
	userId: number,
	productId: number,
	purchaseId: string,
	product: Config.Product
)
	-- 1) 전역 영수증 기록 확인 (다른 서버에서 이미 지급된 경우)
	local okGet, existing = pcall(function()
		return self.receiptStore:GetAsync(purchaseId)
	end)
	if not okGet then
		return self:_decide(purchaseId, false, "receipt_store_unavailable")
	end
	if existing ~= nil then
		return self:_decide(purchaseId, true, "already_granted_global")
	end

	-- 2) 플레이어가 이 서버에 있고 프로필이 로드되어 있어야 지급 가능
	if not self.isPlayerInGame(userId) then
		return self:_decide(purchaseId, false, "player_not_in_game")
	end
	local data = self.data:get(userId)
	if not data then
		return self:_decide(purchaseId, false, "profile_not_loaded")
	end

	-- 3) 프로필 영수증 기록 확인 (전역 기록 쓰기가 실패했던 경우)
	if Profile.hasPurchase(data, purchaseId) then
		self:_recordGlobal(purchaseId, userId, productId)
		return self:_decide(purchaseId, true, "already_granted_profile")
	end

	-- 4) 지급 + 영수증 기록을 같은 프로필 저장으로 원자적으로 확정
	local undo = applyGrant(data, product.grant)
	Profile.recordPurchase(data, purchaseId)
	local saved = self.data:save(userId)
	if not saved then
		-- 롤백 후 재시도 요청
		undo()
		local i = table.find(data.purchaseHistory, purchaseId)
		if i then
			table.remove(data.purchaseHistory, i)
		end
		return self:_decide(purchaseId, false, "save_failed")
	end

	-- 5) 전역 기록 (실패해도 프로필 기록이 중복을 막는다)
	self:_recordGlobal(purchaseId, userId, productId)
	if self.onGranted then
		self.onGranted(userId, product)
	end
	return self:_decide(purchaseId, true, "granted")
end

return ReceiptProcessor
