--!strict
--[[
	개발자 상품 영수증 처리 (MarketplaceService.ProcessReceipt 의 본체).

	원칙
	  1. 플레이어가 서버에 없거나 프로필이 없으면 NotProcessedYet (Roblox 가 나중에 다시 호출).
	  2. PurchaseId 가 프로필 receipts 에 있으면 이미 지급된 것 → 저장만 확인하고 PurchaseGranted.
	  3. 지급은 프로필 사본에 적용해 보고, 성공해야만 원본에 반영 + PurchaseId 기록(같은 프로필 =
	     같은 DataStore 레코드이므로 지급과 기록이 원자적으로 함께 저장된다).
	  4. 저장에 실패하면 NotProcessedYet. 메모리에는 지급·기록이 함께 남아 재시도 때 2번으로 처리된다.
	  5. 같은 PurchaseId 가 동시에 들어오면 뒤의 것은 NotProcessedYet.
]]

export type Decision = "PurchaseGranted" | "NotProcessedYet"

export type ReceiptInfo = {
	PurchaseId: string,
	PlayerId: number,
	ProductId: number,
	CurrencySpent: number?,
	PlaceIdWherePurchased: number?,
}

-- handler(profileCopy, receipt) → 성공 여부, 커밋 후 실행할 콜백(알림 등)
export type Handler = (any, ReceiptInfo) -> (boolean, (() -> ())?)

export type Options = {
	getProfile: (userId: number) -> any,
	save: (userId: number) -> boolean,
	productKeyForId: (productId: number) -> string?,
	handlers: { [string]: Handler },
	maxReceipts: number?,
	log: ((string) -> ())?,
}

export type ReceiptProcessor = {
	options: Options,
	inFlight: { [string]: boolean },
	maxReceipts: number,
	log: (string) -> (),
}

local ReceiptProcessor = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

function ReceiptProcessor.new(options: Options): ReceiptProcessor
	return {
		options = options,
		inFlight = {},
		maxReceipts = options.maxReceipts or 100,
		log = options.log or function() end,
	}
end

function ReceiptProcessor.hasReceipt(profile: any, purchaseId: string): boolean
	return type(profile.receipts) == "table" and table.find(profile.receipts, purchaseId) ~= nil
end

local function recordReceipt(profile: any, purchaseId: string, maxReceipts: number)
	profile.receipts = profile.receipts or {}
	table.insert(profile.receipts, purchaseId)
	while #profile.receipts > maxReceipts do
		table.remove(profile.receipts, 1)
	end
end

-- 프로필 테이블의 정체성(다른 서비스가 참조 중)을 유지한 채 내용을 교체한다.
local function commit(target: any, source: any)
	for key in target do
		if source[key] == nil then
			target[key] = nil
		end
	end
	for key, value in source do
		target[key] = value
	end
end

function ReceiptProcessor.process(self: ReceiptProcessor, receipt: ReceiptInfo): Decision
	local purchaseId = tostring(receipt.PurchaseId)
	if self.inFlight[purchaseId] then
		return "NotProcessedYet"
	end
	self.inFlight[purchaseId] = true
	local ok, decision = pcall(function(): Decision
		local options = self.options
		local profile = options.getProfile(receipt.PlayerId)
		if profile == nil then
			return "NotProcessedYet"
		end

		if ReceiptProcessor.hasReceipt(profile, purchaseId) then
			return if options.save(receipt.PlayerId) then "PurchaseGranted" else "NotProcessedYet"
		end

		local key = options.productKeyForId(receipt.ProductId)
		local handler = key and options.handlers[key]
		if handler == nil then
			self.log(("unknown product %s (purchase %s)"):format(tostring(receipt.ProductId), purchaseId))
			return "NotProcessedYet"
		end

		local working = deepCopy(profile)
		local handled, granted, afterCommit = pcall(handler :: any, working, receipt)
		if not handled or granted ~= true then
			self.log(("grant failed for %s: %s"):format(purchaseId, tostring(granted)))
			return "NotProcessedYet"
		end

		recordReceipt(working, purchaseId, self.maxReceipts)
		commit(profile, working)
		if afterCommit then
			local callbackOk, callbackErr = pcall(afterCommit)
			if not callbackOk then
				self.log("afterCommit error: " .. tostring(callbackErr))
			end
		end

		return if options.save(receipt.PlayerId) then "PurchaseGranted" else "NotProcessedYet"
	end)
	self.inFlight[purchaseId] = nil
	if not ok then
		self.log("receipt processing error: " .. tostring(decision))
		return "NotProcessedYet"
	end
	return decision :: Decision
end

export type ProductEntry = { key: string, id: number }

export type ProductOptions = {
	products: { ProductEntry },
	-- grant(프로필 사본, 상품 key) → 지급 성공 여부. 게임 규칙(Actions.grantProduct 등)
	grant: (profileCopy: any, productKey: string) -> boolean,
	getProfile: (userId: number) -> any,
	save: (userId: number) -> boolean,
	maxReceipts: number?,
	log: ((string) -> ())?,
}

--[[
	상품 표로 영수증 처리기를 만든다(MonetizationService 가 쓰는 배선을 테스트할 수 있게 엔진으로 뺌).
	id 가 0 이하(아직 Creator Hub 에서 안 만듦)인 상품은 id 표에 넣지 않는다.
]]
function ReceiptProcessor.forProducts(options: ProductOptions): ReceiptProcessor
	local keyById: { [number]: string } = {}
	local handlers: { [string]: Handler } = {}
	for _, product in options.products do
		if product.id > 0 then
			keyById[product.id] = product.key
		end
		local key = product.key
		handlers[key] = function(profileCopy, _receipt)
			return options.grant(profileCopy, key) == true, nil
		end
	end
	return ReceiptProcessor.new({
		getProfile = options.getProfile,
		save = options.save,
		productKeyForId = function(productId)
			return keyById[productId]
		end,
		handlers = handlers,
		maxReceipts = options.maxReceipts,
		log = options.log,
	})
end

return ReceiptProcessor
