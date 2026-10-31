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

-- 아래 id = 0 과 priceSample 은 모두 예시 데이터다(실제 상품 미생성, 결제 없음).
-- stylua: ignore
Config.GamePasses = {
	auto_collect = { key = "auto_collect", id = 0, priceSample = 149, category = "convenience", nameKey = "shop.pass.auto_collect", descKey = "shop.pass.auto_collect.desc", order = 1 }, -- 예시 데이터: ID 0·가격 149 / TODO(제환): ID 입력
	vip_lights = { key = "vip_lights", id = 0, priceSample = 99, category = "cosmetic", nameKey = "shop.pass.vip_lights", descKey = "shop.pass.vip_lights.desc", order = 2 }, -- 예시 데이터: ID 0·가격 99 / TODO(제환): ID 입력
	neon_pack = { key = "neon_pack", id = 0, priceSample = 129, category = "cosmetic", nameKey = "shop.pass.neon_pack", descKey = "shop.pass.neon_pack.desc", order = 3 }, -- 예시 데이터: ID 0·가격 129 / TODO(제환): ID 입력
} :: { [string]: GamePass }

-- stylua: ignore
Config.Products = {
	build_boost = { key = "build_boost", id = 0, priceSample = 25, category = "convenience", nameKey = "shop.product.build_boost", descKey = "shop.product.build_boost.desc", order = 1 }, -- 예시 데이터: ID 0·가격 25 / TODO(제환): ID 입력
	cheer_fireworks = { key = "cheer_fireworks", id = 0, priceSample = 15, category = "cosmetic", nameKey = "shop.product.cheer_fireworks", descKey = "shop.product.cheer_fireworks.desc", order = 2 }, -- 예시 데이터: ID 0·가격 15 / TODO(제환): ID 입력
} :: { [string]: Product }

--[[
	검토 중(제안) 상품 — 상점·서버 어디에도 연결되지 않는다(품질 Phase 6).
	요청된 "팬 2배" 패스는 생산 배수라 Phase 5 정책(편의·외형만)상 페이투윈으로 제거됐다. 결정 전까지
	설계만 남겨 두며, FeatureFlags.doubleFansPass 가 false 인 한(기본값) 상점에 보이지 않고 배수도 적용되지 않는다.
	켜려면 소유자 결정 + 이 플래그 + Creator Hub ID 가 모두 필요하다(README 결정 목록).
]]
export type ProposedPass = GamePass & { multiplier: number, decisionKey: string }

-- stylua: ignore
Config.ProposedPasses = {
	double_fans = { key = "double_fans", id = 0, priceSample = 199, category = "boost" :: any, multiplier = 2, nameKey = "shop.pass.double_fans", descKey = "shop.pass.double_fans.desc", order = 99, decisionKey = "pay_to_win" }, -- 예시 데이터: ID 0·가격 199 (비활성)
} :: { [string]: ProposedPass }

-- 기능 플래그 (모두 기본 비활성). 서버·클라이언트 공용 읽기 전용.
Config.FeatureFlags = table.freeze({
	doubleFansPass = false, -- 팬 2배 패스(페이투윈 — 소유자 결정 전 금지)
})

-- 제안 상품이 실제로 켜져 있는지: 플래그 + ID 가 모두 있어야 한다.
function Config.isProposedEnabled(key: string, flags: { [string]: boolean }?): boolean
	local pass = Config.ProposedPasses[key]
	local active = flags or Config.FeatureFlags
	if pass == nil then
		return false
	end
	if key == "double_fans" then
		return active.doubleFansPass == true and pass.id > 0
	end
	return false
end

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
