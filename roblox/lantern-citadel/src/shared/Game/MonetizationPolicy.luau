--!strict
--[[
	수익화 규칙 검사기(폴리싱 Phase 6). 상점 목록(Config/Monetization)이 아래 원칙을 지키는지 검사해
	어긋난 점을 문장 목록으로 돌려준다. tests/monetization.spec 이 "목록이 비어 있어야 한다"를 검사한다.

	원칙
	  1. 게임 패스는 "외형(cosmetic)" 또는 "편의(convenience)"만. 편의 패스는 허용 목록에 있는 것만
	     (전투·진행에 이점이 없는 것: 추가 저장 슬롯 = 새 등불지기를 처음부터 따로 키움).
	  2. 외형 패스는 그 패스 이름이 붙은 외형만 연다.
	  3. 개발자 상품은 플레이어가 고른 외형 하나만 준다(쌓이는 재화·수량 없음).
	  4. 유료 랜덤 금지: 확률·뽑기·상자 같은 필드나 이름이 없다.
	  5. 페이투윈 금지: 불씨·물약·능력치·부활·건너뛰기·경험치·레벨 같은 것을 팔지 않는다(키·이름 검사).
	  6. 보상 외형(reward:*)은 팔지 않는다.
	  7. 가격이 정해지지 않았으면 priceStatus = "example"(화면에 "예시 가격"으로 보임). 가격은 0 보다 크다.
	  (품질 Phase 6)
	  8. 꺼 둔 상품(enabled = false)은 DECISIONS 에 이유가 있어야 한다(소유자 결정 목록).
	  9. Premium 전용 외형(source = "premium")·뽑기 외형(source = "wish")은 팔지 않는다.
	 10. 뽑기는 게임 재화(불씨)로만: EMBER_WISH.currency == "embers", 비용 > 0, 뽑을 외형이 있다.
	     유료 상품 이름·키에 소원·뽑기 단어가 없다(4번과 같이 검사).
]]

local Policy = {}

Policy.KINDS = { cosmetic = true, convenience = true }

-- 허용하는 편의 패스와 이유(이유는 README 수익 구조 표에도 쓴다)
Policy.CONVENIENCE_ALLOWED = {
	extra_save_slots = "새 등불지기를 처음부터 따로 키움(능력치·불씨·진행 이점 없음)",
	outfit_presets = "외형 조합 저장·한 번에 갈아입기(전투·진행과 무관, 기본 꺼짐)",
}

Policy.PRICE_STATUSES = { example = true, final = true }

local RANDOM_WORDS = {
	"랜덤",
	"뽑기",
	"상자",
	"확률",
	"가챠",
	"소원",
	"random",
	"gacha",
	"loot",
	"crate",
	"box",
	"odds",
	"wish",
}
local P2W_WORDS = {
	"불씨",
	"물약",
	"능력치",
	"공격력",
	"부활",
	"건너뛰",
	"경험치",
	"레벨",
	"ember",
	"flask",
	"potion",
	"revive",
	"skip",
	"boost",
	"xp",
	"level",
	"damage",
	"power",
	"stat",
}
local FORBIDDEN_FIELDS = { "odds", "pool", "chance", "amount", "grants", "stats", "embers" }

local function containsAny(text: string, words: { string }): string?
	local lower = text:lower()
	for _, word in words do
		if lower:find(word, 1, true) then
			return word
		end
	end
	return nil
end

--[[
	catalog: { passes, products } (Config/Monetization 과 같은 모양)
	cosmetics: Config/Cosmetics (list 필드)
	반환: 어긋난 점 목록(문장). 비어 있으면 통과.
]]
function Policy.validate(catalog: any, cosmetics: any): { string }
	local problems: { string } = {}
	local function report(text: string)
		table.insert(problems, text)
	end

	local soldCosmetics: { [string]: string } = {}
	local function checkCommon(def: any, label: string)
		for _, field in FORBIDDEN_FIELDS do
			if def[field] ~= nil then
				report(("%s %s: 금지된 필드 %s"):format(label, def.key, field))
			end
		end
		local text = tostring(def.key) .. " " .. tostring(def.name)
		local randomWord = containsAny(text, RANDOM_WORDS)
		if randomWord then
			report(("%s %s: 유료 랜덤으로 보이는 이름(%s)"):format(label, def.key, randomWord))
		end
		local p2w = containsAny(text, P2W_WORDS)
		if p2w then
			report(("%s %s: 페이투윈으로 보이는 이름(%s)"):format(label, def.key, p2w))
		end
		if not Policy.PRICE_STATUSES[def.priceStatus] then
			report(("%s %s: priceStatus 가 example/final 이 아님"):format(label, def.key))
		end
		if type(def.examplePriceRobux) ~= "number" or def.examplePriceRobux <= 0 then
			report(("%s %s: 가격이 0 이하"):format(label, def.key))
		end
		if type(def.desc) ~= "string" or #def.desc == 0 then
			report(("%s %s: 설명 없음"):format(label, def.key))
		end
	end

	for _, pass in catalog.passes do
		checkCommon(pass, "게임 패스")
		if not Policy.KINDS[pass.kind] then
			report(
				("게임 패스 %s: 종류가 외형/편의가 아님(%s)"):format(
					pass.key,
					tostring(pass.kind)
				)
			)
		elseif pass.kind == "convenience" then
			if Policy.CONVENIENCE_ALLOWED[pass.key] == nil then
				report(("게임 패스 %s: 허용 목록에 없는 편의 패스"):format(pass.key))
			end
		else
			local unlocks = 0
			for _, item in cosmetics.list do
				if item.source == "pass:" .. pass.key then
					unlocks += 1
					soldCosmetics[item.category .. ":" .. item.key] = pass.key
				end
			end
			if unlocks == 0 then
				report(("게임 패스 %s: 여는 외형이 없음"):format(pass.key))
			end
		end
	end

	for _, product in catalog.products do
		checkCommon(product, "개발자 상품")
		local found = nil
		for _, item in cosmetics.list do
			if item.category == product.category and item.key == product.cosmetic then
				found = item
			end
		end
		if found == nil then
			report(("개발자 상품 %s: 주는 외형이 없음"):format(product.key))
		elseif found.source:sub(1, 7) == "reward:" then
			report(("보상 외형 %s 을(를) 팔고 있음(상품 %s)"):format(found.key, product.key))
		elseif found.source ~= "product:" .. product.key then
			report(
				("개발자 상품 %s: 외형 %s 의 출처가 이 상품이 아님(%s)"):format(
					product.key,
					found.key,
					found.source
				)
			)
		else
			soldCosmetics[found.category .. ":" .. found.key] = product.key
		end
	end

	for _, item in cosmetics.list do
		local id = item.category .. ":" .. item.key
		if item.source:sub(1, 7) == "reward:" and soldCosmetics[id] then
			report(("보상 외형 %s 을(를) 팔고 있음"):format(item.key))
		end
		if (item.source == "premium" or item.source == "wish") and soldCosmetics[id] then
			report(("%s 외형 %s 을(를) 팔고 있음"):format(item.source, item.key))
		end
	end

	-- 8. 꺼 둔 상품·후보는 결정 목록에 이유가 있어야 한다(후보도 같은 규칙으로 검사)
	local decisions = catalog.DECISIONS or {}
	for _, candidate in catalog.candidates or {} do
		checkCommon(candidate, "후보 상품")
		if candidate.enabled ~= false then
			report(("후보 상품 %s: 결정 전에는 enabled = false 여야 함"):format(candidate.key))
		end
		if candidate.kind == "convenience" and Policy.CONVENIENCE_ALLOWED[candidate.key] == nil then
			report(("후보 상품 %s: 허용 목록에 없는 편의"):format(candidate.key))
		elseif not Policy.KINDS[candidate.kind] then
			report(("후보 상품 %s: 종류가 외형/편의가 아님"):format(candidate.key))
		end
	end
	for _, group in { catalog.passes, catalog.products, catalog.candidates or {} } do
		for _, def in group do
			if def.enabled == false and decisions[def.key] == nil then
				report(
					("%s: 꺼 둔 상품인데 결정 목록(DECISIONS)에 이유가 없음"):format(def.key)
				)
			end
		end
	end

	-- 10. 뽑기는 게임 재화로만
	local wish = catalog.EMBER_WISH
	if wish ~= nil then
		if wish.currency ~= "embers" then
			report(
				"뽑기가 게임 재화(불씨)가 아닌 것으로 되어 있음: "
					.. tostring(wish.currency)
			)
		end
		if type(wish.cost) ~= "number" or wish.cost <= 0 then
			report("뽑기 비용이 0 이하")
		end
		local poolSize = 0
		for _, item in cosmetics.list do
			if item.source == wish.source then
				poolSize += 1
			end
		end
		if poolSize == 0 then
			report("뽑기에서 나올 외형이 없음")
		end
		if wish.enabled == false and decisions.ember_wish == nil then
			report("꺼 둔 뽑기인데 결정 목록에 이유가 없음")
		end
	end
	local premium = catalog.PREMIUM
	if
		premium ~= nil
		and premium.convenience ~= nil
		and Policy.CONVENIENCE_ALLOWED[premium.convenience] == nil
	then
		report("Premium 편의가 허용 목록에 없음: " .. tostring(premium.convenience))
	end
	return problems
end

return Policy
