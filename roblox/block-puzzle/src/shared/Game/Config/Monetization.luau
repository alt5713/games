--!strict
--[[
	수익화 설정 — 가격과 id 는 모두 예시 데이터다.
	실제 id 는 Creator Hub 에서 만든 뒤 채운다(0 = 아직 없음 → 구매 버튼이 "준비 중"으로 보임).

	원칙(페이투윈·유료 가챠 금지)
	  - 확률형 결제 상품이 없다. 모든 상품은 효과가 정해져 있다.
	  - 힌트를 쓰면 그 판의 별은 최대 2개(Puzzle/Stars). 무제한 힌트 패스로 별·순위를 살 수 없다.
	  - 레벨 스킵 토큰은 다음 레벨만 열어 주고 별은 0개다(별 합계·순위에 안 들어감).
	  - 주간 대결·친구 대결에서는 힌트와 스킵을 쓸 수 없다.
	  - 스킨 팩·대형 부지는 외형·창작 공간만 바꾼다(퍼즐 진행과 무관).
	  - 친구 초대 보너스 스킨(우정 무지개)은 돈으로 살 수 없다(Skins.unlock = "invite").
	  - 이름·설명 문구는 Locale/Strings 의 shop.<key>.name / .desc (한국어 + 영어).
]]

-- kind: "convenience"(편의 — 힌트·건너뛰기·작업 공간) | "cosmetic"(외형만)
-- priceStatus: "example" = 아직 정하지 않은 가격(예시 데이터). 확정되면 "decided" 로 바꾼다.
export type Kind = "convenience" | "cosmetic"
export type PriceStatus = "example" | "decided"

export type PassDef = {
	key: string,
	id: number,
	nameKey: string,
	descKey: string,
	kind: Kind,
	examplePriceRobux: number,
	priceStatus: PriceStatus,
}

export type ProductDef = {
	key: string,
	id: number,
	nameKey: string,
	descKey: string,
	kind: Kind,
	examplePriceRobux: number,
	priceStatus: PriceStatus,
	hintTokens: number?,
	skipTokens: number?,
}

local passes: { PassDef } = {
	{
		key = "hint_unlimited",
		id = 0,
		nameKey = "shop.hint_unlimited.name",
		descKey = "shop.hint_unlimited.desc",
		kind = "convenience",
		examplePriceRobux = 199,
		priceStatus = "example",
	},
	{
		key = "skin_pack",
		id = 0,
		nameKey = "shop.skin_pack.name",
		descKey = "shop.skin_pack.desc",
		kind = "cosmetic",
		examplePriceRobux = 99,
		priceStatus = "example",
	},
	{
		key = "big_plot",
		id = 0,
		nameKey = "shop.big_plot.name",
		descKey = "shop.big_plot.desc",
		kind = "convenience",
		examplePriceRobux = 149,
		priceStatus = "example",
	},
}

local products: { ProductDef } = {
	{
		key = "hint_pack_3",
		id = 0,
		nameKey = "shop.hint_pack_3.name",
		descKey = "shop.hint_pack_3.desc",
		kind = "convenience",
		examplePriceRobux = 25,
		priceStatus = "example",
		hintTokens = 3,
	},
	{
		key = "skip_token",
		id = 0,
		nameKey = "shop.skip_token.name",
		descKey = "shop.skip_token.desc",
		kind = "convenience",
		examplePriceRobux = 35,
		priceStatus = "example",
		skipTokens = 1,
	},
}

local passByKey: { [string]: PassDef } = {}
for _, pass in passes do
	passByKey[pass.key] = pass
end
local productByKey: { [string]: ProductDef } = {}
for _, product in products do
	productByKey[product.key] = product
end

return table.freeze({
	passes = passes,
	products = products,
	passByKey = passByKey,
	productByKey = productByKey,
	-- 결제 상품이 줄 수 있는 효과는 이것뿐이다(테스트가 검사). 별·기록·순위·조각을 직접 주는 효과는 없다.
	ALLOWED_EFFECTS = table.freeze({ hintTokens = true, skipTokens = true }),
})
