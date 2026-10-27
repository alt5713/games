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
]]

export type PassDef = {
	key: string,
	id: number,
	name: string,
	desc: string,
	examplePriceRobux: number,
}

export type ProductDef = {
	key: string,
	id: number,
	name: string,
	desc: string,
	examplePriceRobux: number,
	hintTokens: number?,
	skipTokens: number?,
}

local passes: { PassDef } = {
	{
		key = "hint_unlimited",
		id = 0,
		name = "무제한 힌트",
		desc = "캠페인·오늘의 퍼즐에서 힌트를 마음껏 써요. (힌트를 쓴 판은 별 최대 2개)",
		examplePriceRobux = 199,
	},
	{
		key = "skin_pack",
		id = 0,
		name = "색상·재질 스킨 팩",
		desc = "유리·네온·나무결 조각 스킨. 모양과 점수는 그대로예요.",
		examplePriceRobux = 99,
	},
	{
		key = "big_plot",
		id = 0,
		name = "쇼케이스 대형 부지",
		desc = "자유 모드 작업대가 커지고 더 많은 조각을 놓을 수 있어요.",
		examplePriceRobux = 149,
	},
}

local products: { ProductDef } = {
	{
		key = "hint_pack_3",
		id = 0,
		name = "힌트 3개 묶음",
		desc = "힌트 3개를 받아요. (힌트를 쓴 판은 별 최대 2개)",
		examplePriceRobux = 25,
		hintTokens = 3,
	},
	{
		key = "skip_token",
		id = 0,
		name = "레벨 스킵 토큰",
		desc = "막힌 레벨을 건너뛰고 다음 레벨을 열어요. 건너뛴 레벨은 별 0개예요.",
		examplePriceRobux = 35,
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
	PRICE_NOTE = "가격은 예시 데이터예요.",
})
