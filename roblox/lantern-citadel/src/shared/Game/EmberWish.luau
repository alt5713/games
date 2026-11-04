--!strict
--[[
	불씨 소원(품질 Phase 6) — 게임 재화(불씨)로만 하는 외형 뽑기. 기본 꺼짐(Config/Monetization.EMBER_WISH.enabled).
	  - 로블록스 결제(R$)와 연결되지 않는다: 불씨를 파는 상품이 없고(MonetizationPolicy 가 검사), 소원 외형은 판매하지 않는다.
	  - 나오는 것은 외형뿐(source = "wish"). 능력치·불씨·물약 없음.
	  - 남은 외형 중 모두 같은 확률(화면에 1/남은 개수로 보임). 이미 가진 것은 안 나온다(중복 없음 — 헛돈 없음).
	  - 다 모으면 더 못 뽑는다(불씨를 쓰지 않음).
	서버만 뽑는다(난수·불씨 차감·지급 모두 서버). 클라이언트는 "뽑기" 요청만 보낸다.
]]

local Cosmetics = require(script.Parent.Config.Cosmetics)
local Embers = require(script.Parent.Embers)
local Hash = require(script.Parent.Parent.Engine.Util.Hash)
local Monetization = require(script.Parent.Config.Monetization)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

local EmberWish = {}

-- 소원에서 나올 수 있는 외형 전부
function EmberWish.pool(): { Cosmetics.Cosmetic }
	local out: { Cosmetics.Cosmetic } = {}
	for _, item in Cosmetics.list do
		if item.source == Monetization.EMBER_WISH.source then
			table.insert(out, item)
		end
	end
	return out
end

-- 아직 안 가진 소원 외형
function EmberWish.remaining(owned: { [string]: boolean }): { Cosmetics.Cosmetic }
	local out: { Cosmetics.Cosmetic } = {}
	for _, item in EmberWish.pool() do
		if owned[Cosmetics.id(item.category, item.key)] ~= true then
			table.insert(out, item)
		end
	end
	return out
end

-- 화면에 보일 확률(남은 것 하나하나가 같은 확률). 다 모았으면 0
function EmberWish.odds(owned: { [string]: boolean }): number
	local n = #EmberWish.remaining(owned)
	return if n > 0 then 1 / n else 0
end

--[[
	한 번 뽑는다. 반환: 받은 외형(못 뽑으면 nil), 이유("off" | "all_owned" | "embers")
	enabled 를 넘기면 그 값을 쓴다(테스트). rng 는 서버 난수.
]]
function EmberWish.pull(
	profile: ProfileTemplate.Profile,
	slot: ProfileTemplate.Slot,
	rng: Hash.Rng,
	enabled: boolean?
): (Cosmetics.Cosmetic?, string?)
	local on = if enabled == nil then Monetization.EMBER_WISH.enabled else enabled
	if not on then
		return nil, "off"
	end
	local left = EmberWish.remaining(profile.cosmetics.owned)
	if #left == 0 then
		return nil, "all_owned"
	end
	if not Embers.spend(slot, Monetization.EMBER_WISH.cost) then
		return nil, "embers"
	end
	local item = left[math.clamp(Hash.int(rng, #left), 1, #left)]
	profile.cosmetics.owned[Cosmetics.id(item.category, item.key)] = true
	return item, nil
end

return EmberWish
