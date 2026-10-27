--!strict
--[[
	수익화 설정. 가격(priceSample)은 모두 예시 데이터이며 실제 가격은 Creator Hub 에서 정한다.
	ID 는 Studio/Creator Hub 에서 상품을 만든 뒤 입력한다. 0 이면 "미설정"으로 취급되어
	구매 버튼이 비활성화되고 서버도 해당 상품을 처리하지 않는다.

	구독형 상품은 두지 않는다(일회성 게임 패스 + 소모성 개발자 상품만).
]]

export type GamePass = {
	key: string,
	id: number,
	priceSample: number,
	nameKey: string,
	descKey: string,
	order: number,
}

export type Product = {
	key: string,
	id: number,
	priceSample: number,
	nameKey: string,
	descKey: string,
	order: number,
}

local Config = {}

-- stylua: ignore
Config.GamePasses = {
	double_fans = { key = "double_fans", id = 0, priceSample = 199, nameKey = "shop.pass.double_fans", descKey = "shop.pass.double_fans.desc", order = 1 }, -- TODO(제환): ID 입력
	auto_collect = { key = "auto_collect", id = 0, priceSample = 149, nameKey = "shop.pass.auto_collect", descKey = "shop.pass.auto_collect.desc", order = 2 }, -- TODO(제환): ID 입력
	vip_skin = { key = "vip_skin", id = 0, priceSample = 99, nameKey = "shop.pass.vip_skin", descKey = "shop.pass.vip_skin.desc", order = 3 }, -- TODO(제환): ID 입력
} :: { [string]: GamePass }

-- stylua: ignore
Config.Products = {
	fans_small = { key = "fans_small", id = 0, priceSample = 49, nameKey = "shop.product.fans_small", descKey = "shop.product.fans_small.desc", order = 1 }, -- TODO(제환): ID 입력
	fans_large = { key = "fans_large", id = 0, priceSample = 249, nameKey = "shop.product.fans_large", descKey = "shop.product.fans_large.desc", order = 2 }, -- TODO(제환): ID 입력
	build_boost = { key = "build_boost", id = 0, priceSample = 25, nameKey = "shop.product.build_boost", descKey = "shop.product.build_boost.desc", order = 3 }, -- TODO(제환): ID 입력
	lucky_draw = { key = "lucky_draw", id = 0, priceSample = 79, nameKey = "shop.product.lucky_draw", descKey = "shop.product.lucky_draw.desc", order = 4 }, -- TODO(제환): ID 입력
} :: { [string]: Product }

-- 팬 묶음: 현재 초당 팬 × seconds, 최소 minimum (예시 데이터)
Config.FanPacks = {
	fans_small = { seconds = 10 * 60, minimum = 500 },
	fans_large = { seconds = 60 * 60, minimum = 5000 },
}

-- 효과 (예시 데이터)
Config.DOUBLE_FANS_MULTIPLIER = 2
Config.PREMIUM_FAN_BONUS = 0.10 -- Premium 회원 +10% (편의 보너스, 페이투윈 아님)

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
