--!strict
-- 수익화 구성 — 편의·외형만 판매한다.
-- 원칙 (테스트로 강제: tests/specs/Monetization.spec.luau "fair monetization"):
--   - 페이투윈 금지: 전투력·재화(보석/볼트)·소환권·부활·유닛 슬롯을 Robux 로 팔지 않는다.
--   - 유료 가챠 금지: 소환은 무료 재화(보석)로만 가능하고, 보석은 판매하지 않는다.
--   - 결정되지 않은 가격은 "예시 데이터" 로 표시한다. 실제 가격은 Creator Hub 에서 정한다.
--   - ID 는 Creator Hub 에서 패스/상품을 만든 뒤 입력한다. 0 = 아직 미설정 (구매 버튼 비활성).
--   - 구독형 상품은 사용하지 않는다 (일회성 구매만).

local Config = {}

export type PassKey = "speed2x" | "neonPack" | "loadoutPresets"
export type Pass = {
	key: PassKey,
	id: number,
	price: number,
	nameKey: string,
	descKey: string,
	category: "convenience" | "cosmetic",
	cosmetics: { string }?, -- 소유 시 잠금 해제되는 외형
}
-- 개발자 상품 지급 내용: 외형 1개 / 외형 이펙트 횟수 / 후원(보상 없음)
export type Grant = { cosmetic: string?, charges: { [string]: number }?, tip: boolean? }
export type Product = {
	key: string,
	id: number,
	price: number,
	nameKey: string,
	category: "cosmetic" | "support",
	grant: Grant,
	oneTime: boolean, -- true: 이미 가진 외형이면 구매 프롬프트를 띄우지 않는다
}

Config.EXAMPLE_DATA_LABEL = "예시 데이터"

-- 게임 패스 (일회성 영구)
Config.passes = {
	{
		key = "speed2x",
		id = 0, -- TODO(제환): ID 입력
		price = 149, -- 예시 데이터
		nameKey = "pass.speed2x",
		descKey = "pass.speed2x.desc",
		category = "convenience", -- 시간 절약만. 협동 매치에서는 투표로 켠다
	},
	{
		key = "loadoutPresets",
		id = 0, -- TODO(제환): ID 입력
		price = 99, -- 예시 데이터
		nameKey = "pass.loadoutPresets",
		descKey = "pass.loadoutPresets.desc",
		category = "convenience", -- 로드아웃 3세트 저장/불러오기 (슬롯 수는 모두 같음)
	},
	{
		key = "neonPack",
		id = 0, -- TODO(제환): ID 입력
		price = 199, -- 예시 데이터
		nameKey = "pass.neonPack",
		descKey = "pass.neonPack.desc",
		category = "cosmetic",
		cosmetics = { "glow_sunset", "trail_aurora", "tag_neon" },
	},
} :: { Pass }

-- 개발자 상품
Config.products = {
	{
		key = "glow_mint",
		id = 0, -- TODO(제환): ID 입력
		price = 49, -- 예시 데이터
		nameKey = "product.glow_mint",
		category = "cosmetic",
		grant = { cosmetic = "glow_mint" },
		oneTime = true,
	},
	{
		key = "glow_ice",
		id = 0, -- TODO(제환): ID 입력
		price = 49, -- 예시 데이터
		nameKey = "product.glow_ice",
		category = "cosmetic",
		grant = { cosmetic = "glow_ice" },
		oneTime = true,
	},
	{
		key = "confetti_10",
		id = 0, -- TODO(제환): ID 입력
		price = 25, -- 예시 데이터
		nameKey = "product.confetti_10",
		category = "cosmetic",
		grant = { charges = { confetti = 10 } }, -- 웨이브 클리어 축하 폭죽 이펙트 10회 (보기만 함)
		oneTime = false,
	},
	{
		key = "tip_small",
		id = 0, -- TODO(제환): ID 입력
		price = 25, -- 예시 데이터
		nameKey = "product.tip_small",
		category = "support",
		grant = { tip = true }, -- 개발 후원. 감사 메시지 외 보상 없음
		oneTime = false,
	},
} :: { Product }

-- Roblox Premium 회원: 전투·재화 혜택 없음, Premium 전용 이름표 색만 (외형)
Config.PREMIUM_PERK = "nameTagColor"

-- 판매 금지 항목 (정적 검사 테스트가 사용)
Config.FORBIDDEN_GRANTS = { "gems", "volts", "summonTickets", "reviveTokens", "units", "slots", "damage" }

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

return Config
