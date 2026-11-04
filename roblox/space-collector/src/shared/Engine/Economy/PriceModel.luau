--!strict
--[[
	판매 가격 모델 인터페이스와 기본 구현(고정가).

	A(별가루 청소단): PriceModel.fixed — 아이템 기본가 × context.multiplier(패스·이벤트 보너스).
	C(별광맥 항로):  Extensions/TradeMarket 의 TradeMarket 인터페이스를 구현해 정거장별 시세를
	                  넣는다. 판매 코드는 PriceModel 만 알기 때문에 바꿀 필요가 없다.
]]

local Types = require(script.Parent.Parent.Types)

export type PriceContext = {
	marketId: string?, -- 판매 장소(구역/정거장) id
	multiplier: number, -- 패스·이벤트·친구 보너스를 합친 배율
}

export type PriceModel = {
	-- 아이템 1개 가격(정수, 0 이상)
	unitPrice: (self: PriceModel, itemId: string, context: PriceContext) -> number,
	-- 판매가 끝난 뒤 호출(시세 변동 모델용). 고정가 모델은 아무것도 하지 않는다.
	onSold: (self: PriceModel, itemId: string, count: number, context: PriceContext) -> (),
}

local PriceModel = {}

function PriceModel.fixed(catalog: { [string]: Types.ItemDef }): PriceModel
	local model = {}
	function model.unitPrice(_self: PriceModel, itemId: string, context: PriceContext): number
		local def = catalog[itemId]
		if def == nil then
			return 0
		end
		return math.max(0, math.floor(def.value * math.max(0, context.multiplier) + 0.5))
	end
	function model.onSold(_self: PriceModel, _itemId: string, _count: number, _context: PriceContext) end
	return model :: PriceModel
end

-- 인터페이스 확인(테스트·C 확장 등록 시 사용)
function PriceModel.conforms(model: any): boolean
	return type(model) == "table" and type(model.unitPrice) == "function" and type(model.onSold) == "function"
end

return PriceModel
