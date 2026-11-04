--!strict
--[[
	판매소: 화물을 전부 팔아 크레딧으로 바꾼다.
	가격은 PriceModel 이 정하고, 지갑 반영은 Wallet 만 한다.
]]

local Cargo = require(script.Parent.Parent.Cargo.Cargo)
local PriceModel = require(script.Parent.PriceModel)
local Types = require(script.Parent.Parent.Types)
local Wallet = require(script.Parent.Wallet)

export type SaleLine = { itemId: string, count: number, unitPrice: number, total: number }

export type SaleResult = {
	earned: number,
	itemCount: number,
	lines: { SaleLine },
}

export type SellerHolder = {
	credits: number,
	totalEarned: number,
	cargo: Types.Cargo,
}

local Seller = {}

-- 화물을 바꾸지 않고 예상 판매액만 계산한다(HUD 표시용).
function Seller.quote(
	cargo: Types.Cargo,
	model: PriceModel.PriceModel,
	context: PriceModel.PriceContext
): number
	local total = 0
	for itemId, count in cargo.items do
		total += model:unitPrice(itemId, context) * count
	end
	return total
end

function Seller.sellAll(
	holder: SellerHolder,
	model: PriceModel.PriceModel,
	context: PriceModel.PriceContext
): SaleResult
	local result: SaleResult = { earned = 0, itemCount = 0, lines = {} }
	if next(holder.cargo.items) == nil then
		return result
	end
	local sold = Cargo.clear(holder.cargo)
	local ids = {}
	for itemId in sold do
		table.insert(ids, itemId)
	end
	table.sort(ids)
	local total = 0
	for _, itemId in ids do
		local count = sold[itemId]
		local unit = model:unitPrice(itemId, context)
		local lineTotal = unit * count
		total += lineTotal
		result.itemCount += count
		table.insert(result.lines, { itemId = itemId, count = count, unitPrice = unit, total = lineTotal })
	end
	result.earned = Wallet.earn(holder, total)
	for _, line in result.lines do
		model:onSold(line.itemId, line.count, context)
	end
	return result
end

--[[
	[C 확장] 한 품목만 count 개 판다. 가격이 0(이 판매소에서 안 받는 품목)이면 화물을 건드리지 않는다.
	sellAll 과 달리 다른 화물(예: 계약 화물)은 그대로 남는다.
]]
function Seller.sellItem(
	holder: SellerHolder,
	model: PriceModel.PriceModel,
	context: PriceModel.PriceContext,
	item: Types.ItemDef,
	count: number
): SaleResult
	local result: SaleResult = { earned = 0, itemCount = 0, lines = {} }
	local unit = model:unitPrice(item.id, context)
	if unit <= 0 then
		return result
	end
	local sold = Cargo.remove(holder.cargo, item, count)
	if sold <= 0 then
		return result
	end
	local total = unit * sold
	result.earned = Wallet.earn(holder, total)
	result.itemCount = sold
	table.insert(result.lines, { itemId = item.id, count = sold, unitPrice = unit, total = total })
	model:onSold(item.id, sold, context)
	return result
end

return Seller
