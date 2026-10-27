--!strict
--[[
	수익화 설정 — 가격과 id 는 모두 예시 데이터다.
	실제 id 는 Creator Hub 에서 만든 뒤 채운다(0 = 아직 없음 → 구매 버튼이 "준비 중"으로 보임).

	원칙(근거 문서 6-2) — Game/MonetizationPolicy 가 코드로 검사한다(tests/monetization.spec)
	  - 파는 것은 외형(무기 빛·등불 불꽃·망토)과 저장 슬롯뿐이다.
	  - 능력치·물약 수·불씨·보스 건너뛰기·부활·불씨 보호를 팔지 않는다(tests/purchases.spec 이 검사).
	  - 유료 랜덤(상자·뽑기)이 없다. 개발자 상품은 플레이어가 고른 그 꾸미기 하나를 준다.
	  - 전투 HUD·보스 아레나·쓰러짐 화면에는 결제 버튼이 없다(상점은 등불 메뉴 안에서만).
	  - Premium Payouts 는 2025-07-24 에 끝났다. Premium 전용 혜택 코드는 넣지 않았다(Creator Rewards 기준).
]]

export type PriceStatus = "example" | "final"

export type PassDef = {
	key: string,
	id: number,
	kind: "cosmetic" | "convenience", -- 외형 / 편의(전투·진행 이점 없음)
	name: string,
	desc: string,
	examplePriceRobux: number,
	priceStatus: PriceStatus, -- "example" 이면 화면에 "예시 가격"으로 보인다
}

export type ProductDef = {
	key: string,
	id: number,
	name: string,
	desc: string,
	examplePriceRobux: number,
	priceStatus: PriceStatus,
	category: string, -- 주는 꾸미기 종류
	cosmetic: string, -- 주는 꾸미기 키(정해져 있음)
}

local passes: { PassDef } = {
	{
		key = "weapon_skin_pack",
		id = 0,
		kind = "cosmetic",
		name = "무기 외형 팩",
		desc = "놋쇠·달빛·산호 검 외형 3종. 공격력은 그대로예요.",
		examplePriceRobux = 149,
		priceStatus = "example",
	},
	{
		key = "lantern_skin_pack",
		id = 0,
		kind = "cosmetic",
		name = "등불 외형 팩",
		desc = "허리 등불 불꽃 색 3종(박하·보라·장미). 밝기와 효과는 그대로예요.",
		examplePriceRobux = 99,
		priceStatus = "example",
	},
	{
		key = "extra_save_slots",
		id = 0,
		kind = "convenience",
		name = "추가 저장 슬롯",
		desc = "등불지기를 2명 더 만들어 처음부터 따로 키울 수 있어요(슬롯 3개).",
		examplePriceRobux = 79,
		priceStatus = "example",
	},
}

local products: { ProductDef } = {
	{
		key = "cos_weapon_starlight",
		id = 0,
		name = "별가루 검 외형",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 35,
		priceStatus = "example",
		category = "weapon",
		cosmetic = "starlight_blade",
	},
	{
		key = "cos_lantern_aurora",
		id = 0,
		name = "오로라 불꽃 외형",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 25,
		priceStatus = "example",
		category = "lantern",
		cosmetic = "aurora_flame",
	},
	{
		key = "cos_cloak_dawn",
		id = 0,
		name = "새벽 파랑 망토",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 20,
		priceStatus = "example",
		category = "cloak",
		cosmetic = "dawn_cloak",
	},
	{
		key = "cos_cloak_forest",
		id = 0,
		name = "숲 초록 망토",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 20,
		priceStatus = "example",
		category = "cloak",
		cosmetic = "forest_cloak",
	},
	{
		key = "cos_cloak_sunset",
		id = 0,
		name = "노을 주황 망토",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 20,
		priceStatus = "example",
		category = "cloak",
		cosmetic = "sunset_cloak",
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
	BASE_SLOTS = 1,
	EXTRA_SLOTS = 3,
	PRICE_NOTE = "가격은 예시 데이터예요.",
	-- 화면에 보여 줄 가격 상태 문구 키
	PRICE_STATUS_KEY = { example = "ui.price_example", final = "ui.price_final" },
})
