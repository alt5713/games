--!strict
--[[
	수익화 설정 — 편의(convenience)·외형(cosmetic)만 판다. 페이투윈·유료 뽑기·재화 판매는 두지 않는다.
	  - 재화(팬)를 직접 주거나 생산 배수를 올리는 상품은 금지(Monetization.spec 이 category 로 검사).
	  - 가격(priceSample)은 모두 예시 데이터이며, 실제 가격이 정해질 때까지 상점에 "(예시)"로 표시된다.
	  - ID 는 Creator Hub 에서 상품을 만든 뒤 입력한다. 0 이면 "미설정"이라 구매 버튼이 비활성화되고 서버도 처리하지 않는다.
	구독형 상품은 두지 않는다(일회성 게임 패스 + 소모성 개발자 상품만).
]]

export type Category = "convenience" | "cosmetic"

export type GamePass = {
	key: string,
	id: number,
	priceSample: number,
	category: Category,
	nameKey: string,
	descKey: string,
	order: number,
}

export type Product = GamePass

local Config = {}

Config.ALLOWED_CATEGORIES = table.freeze({ convenience = true, cosmetic = true })

-- stylua: ignore
Config.GamePasses = {
	auto_collect = { key = "auto_collect", id = 0, priceSample = 149, category = "convenience", nameKey = "shop.pass.auto_collect", descKey = "shop.pass.auto_collect.desc", order = 1 }, -- TODO(제환): ID 입력
	vip_lights = { key = "vip_lights", id = 0, priceSample = 99, category = "cosmetic", nameKey = "shop.pass.vip_lights", descKey = "shop.pass.vip_lights.desc", order = 2 }, -- TODO(제환): ID 입력
	neon_pack = { key = "neon_pack", id = 0, priceSample = 129, category = "cosmetic", nameKey = "shop.pass.neon_pack", descKey = "shop.pass.neon_pack.desc", order = 3 }, -- TODO(제환): ID 입력
} :: { [string]: GamePass }

-- stylua: ignore
Config.Products = {
	build_boost = { key = "build_boost", id = 0, priceSample = 25, category = "convenience", nameKey = "shop.product.build_boost", descKey = "shop.product.build_boost.desc", order = 1 }, -- TODO(제환): ID 입력
	cheer_fireworks = { key = "cheer_fireworks", id = 0, priceSample = 15, category = "cosmetic", nameKey = "shop.product.cheer_fireworks", descKey = "shop.product.cheer_fireworks.desc", order = 2 }, -- TODO(제환): ID 입력
} :: { [string]: Product }

-- Premium 혜택(편의·외형): 수집기 보관 한도 배수 + 전용 조명 꾸미기. 생산량·재화는 같다.
Config.PREMIUM_COLLECTOR_CAP_MULTIPLIER = 2

-- 영수증 중복 방지 기록 개수 (프로필 안에 최근 N 개)
Config.MAX_RECEIPTS = 100

function Config.isConfigured(id: number): boolean
	return id > 0
end

function Config.sorted(map: { [string]: any }): { any }
	local list = {}
	for _, item in map do
		table.insert(list, item)
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

function Config.productKeyForId(productId: number): string?
	if productId <= 0 then
		return nil
	end
	for key, product in Config.Products do
		if product.id == productId then
			return key
		end
	end
	return nil
end

function Config.passKeyForId(passId: number): string?
	if passId <= 0 then
		return nil
	end
	for key, pass in Config.GamePasses do
		if pass.id == passId then
			return key
		end
	end
	return nil
end

return Config
