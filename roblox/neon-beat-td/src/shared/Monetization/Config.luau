--!strict
-- 수익화 구성. 가격은 모두 Robux 기준 "예시 데이터"이며 Creator Hub 에서 실제 가격을 정한다.
-- ID 는 Creator Hub 에서 패스/상품을 만든 뒤 입력한다. 0 = 아직 미설정 (구매 버튼 비활성).
-- 구독형 상품은 사용하지 않는다 (일회성 구매만).

local Config = {}

export type PassKey = "speed2x" | "extraSlots" | "gems2x"
export type Pass = { key: PassKey, id: number, price: number, nameKey: string, descKey: string }
export type Grant = { gems: number?, reviveTokens: number?, summonTickets: number? }
export type Product = { key: string, id: number, price: number, nameKey: string, grant: Grant }

Config.EXAMPLE_DATA_LABEL = "예시 데이터"

-- 게임 패스 (일회성 영구)
Config.passes = {
	{
		key = "speed2x",
		id = 0, -- TODO(제환): ID 입력
		price = 199, -- 예시 데이터
		nameKey = "pass.speed2x",
		descKey = "pass.speed2x.desc",
	},
	{
		key = "extraSlots",
		id = 0, -- TODO(제환): ID 입력
		price = 249, -- 예시 데이터
		nameKey = "pass.extraSlots",
		descKey = "pass.extraSlots.desc",
	},
	{
		key = "gems2x",
		id = 0, -- TODO(제환): ID 입력
		price = 399, -- 예시 데이터
		nameKey = "pass.gems2x",
		descKey = "pass.gems2x.desc",
	},
} :: { Pass }

-- 개발자 상품 (반복 구매 소모품)
Config.products = {
	{ key = "gems_small", id = 0, price = 49, nameKey = "product.gems_small", grant = { gems = 100 } }, -- TODO(제환): ID 입력 / 가격 예시 데이터
	{ key = "gems_medium", id = 0, price = 199, nameKey = "product.gems_medium", grant = { gems = 450 } }, -- TODO(제환): ID 입력 / 가격 예시 데이터
	{ key = "gems_large", id = 0, price = 499, nameKey = "product.gems_large", grant = { gems = 1250 } }, -- TODO(제환): ID 입력 / 가격 예시 데이터
	{
		key = "revive_token",
		id = 0,
		price = 39,
		nameKey = "product.revive_token",
		grant = { reviveTokens = 1 },
	}, -- TODO(제환): ID 입력 / 가격 예시 데이터
	{
		key = "summon_ticket_1",
		id = 0,
		price = 59,
		nameKey = "product.summon_ticket_1",
		grant = { summonTickets = 1 },
	}, -- TODO(제환): ID 입력 / 가격 예시 데이터
	{
		key = "summon_ticket_10",
		id = 0,
		price = 499,
		nameKey = "product.summon_ticket_10",
		grant = { summonTickets = 10 },
	}, -- TODO(제환): ID 입력 / 가격 예시 데이터
} :: { Product }

-- Premium 회원 소소한 혜택 (페이투윈 아님: 보석 획득량만 +10%)
Config.PREMIUM_GEM_BONUS = 0.10
Config.GEMS2X_MULTIPLIER = 2

function Config.passByKey(key: string): Pass?
	for _, p in Config.passes do
		if p.key == key then
			return p
		end
	end
	return nil
end

function Config.passById(id: number): Pass?
	if id == 0 then
		return nil
	end
	for _, p in Config.passes do
		if p.id == id then
			return p
		end
	end
	return nil
end

function Config.productByKey(key: string): Product?
	for _, p in Config.products do
		if p.key == key then
			return p
		end
	end
	return nil
end

function Config.productById(id: number): Product?
	if id == 0 then
		return nil
	end
	for _, p in Config.products do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- 최종 보석 = 기본 × (2배 보석 패스) × (Premium +10%), 내림
function Config.applyGemBonuses(base: number, hasGems2x: boolean, isPremium: boolean): number
	local mult = (if hasGems2x then Config.GEMS2X_MULTIPLIER else 1)
		* (if isPremium then 1 + Config.PREMIUM_GEM_BONUS else 1)
	return math.floor(base * mult + 1e-9)
end

return Config
