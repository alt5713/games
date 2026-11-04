--!strict
--[[
	[C 확장 포인트 — 인터페이스만] 교역 시세.

	C 는 정거장마다 시세가 다르고(예: 붉은 항로 희귀 광석 2배), 많이 팔면 값이 조금 내려갔다가
	시간이 지나면 돌아오는 시세를 원한다. 판매 코드(Seller)는 Economy/PriceModel 의 PriceModel
	인터페이스만 쓰므로, C 는 아래 TradeMarket 을 구현한 뒤 toPriceModel 로 감싸 넘기면 된다.
	A 는 고정가(PriceModel.fixed)만 쓴다.

	규칙(제안): 시세는 서버에서만 계산하고 저장한다. 플레이어 간 직접 거래(아이템 주고받기)는
	복제·사기 위험 때문에 MVP 에 넣지 않는다.
]]

local PriceModel = require(script.Parent.Parent.Economy.PriceModel)

export type Quote = { itemId: string, marketId: string, unitPrice: number }

export type TradeMarket = {
	-- 정거장(marketId)에서 아이템 1개 시세
	quote: (self: TradeMarket, marketId: string, itemId: string) -> number,
	-- 판매량을 시세에 반영
	recordSale: (self: TradeMarket, marketId: string, itemId: string, count: number) -> (),
	-- 시간이 지나 시세가 기준값으로 돌아오게 하는 틱(서버 루프에서 호출)
	tick: (self: TradeMarket, dt: number) -> (),
}

local TradeMarket = {}

function TradeMarket.conforms(market: any): boolean
	return type(market) == "table"
		and type(market.quote) == "function"
		and type(market.recordSale) == "function"
		and type(market.tick) == "function"
end

-- TradeMarket 을 판매 코드가 쓰는 PriceModel 로 감싼다. marketId 가 없으면 "default".
function TradeMarket.toPriceModel(market: TradeMarket): PriceModel.PriceModel
	assert(TradeMarket.conforms(market), "TradeMarket interface not implemented")
	local model = {}
	function model.unitPrice(
		_self: PriceModel.PriceModel,
		itemId: string,
		context: PriceModel.PriceContext
	): number
		local base = market:quote(context.marketId or "default", itemId)
		return math.max(0, math.floor(base * math.max(0, context.multiplier) + 0.5))
	end
	function model.onSold(
		_self: PriceModel.PriceModel,
		itemId: string,
		count: number,
		context: PriceModel.PriceContext
	)
		market:recordSale(context.marketId or "default", itemId, count)
	end
	return model :: PriceModel.PriceModel
end

return TradeMarket
