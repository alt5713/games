--!strict
--[[
	계정 단위 규칙: 저장 슬롯, 꾸미기 장착, 개발자 상품 지급, 보스 처치 보상.
	지급 함수는 프로필 "사본"에 적용되고(ReceiptProcessor), 성공해야 원본에 반영된다.
]]

local Cosmetics = require(script.Parent.Config.Cosmetics)
local Monetization = require(script.Parent.Config.Monetization)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

local Account = {}

function Account.maxSlots(passes: { [string]: boolean }): number
	return if passes.extra_save_slots then Monetization.EXTRA_SLOTS else Monetization.BASE_SLOTS
end

function Account.activeSlot(profile: ProfileTemplate.Profile): ProfileTemplate.Slot
	local slot = profile.slots[profile.activeSlot]
	if slot == nil then
		profile.activeSlot = 1
		slot = profile.slots[1]
	end
	return slot
end

--[[
	슬롯 고르기(없으면 새로 만든다). 반환: 성공 여부, 이유("locked" | "range")
	패스가 없어진 경우(환불 등)에도 이미 만든 슬롯 데이터는 지우지 않고 1번만 쓰게 한다.
]]
function Account.selectSlot(
	profile: ProfileTemplate.Profile,
	index: number,
	passes: { [string]: boolean },
	now: number
): (boolean, string?)
	if index < 1 or index > Monetization.EXTRA_SLOTS or index % 1 ~= 0 then
		return false, "range"
	end
	if index > Account.maxSlots(passes) then
		return false, "locked"
	end
	for i = #profile.slots + 1, index do
		local slot = ProfileTemplate.newSlot()
		slot.createdAt = now
		profile.slots[i] = slot
	end
	profile.activeSlot = index
	return true, nil
end

-- 꾸미기 장착. 반환: 성공 여부, 이유("unknown" | "not_owned")
function Account.equip(
	profile: ProfileTemplate.Profile,
	passes: { [string]: boolean },
	category: string,
	key: string
): (boolean, string?)
	if Cosmetics.get(category, key) == nil then
		return false, "unknown"
	end
	if not Cosmetics.owns(profile.cosmetics.owned, passes, category, key) then
		return false, "not_owned"
	end
	(profile.cosmetics :: any)[category] = key
	return true, nil
end

-- 개발자 상품 지급(정해진 꾸미기 하나). 이미 있으면 그대로 성공(같은 영수증 재시도 대비).
function Account.grantProduct(profile: ProfileTemplate.Profile, productKey: string): boolean
	local product = Monetization.productByKey[productKey]
	if product == nil then
		return false
	end
	if Cosmetics.get(product.category, product.cosmetic) == nil then
		return false
	end
	profile.cosmetics.owned[Cosmetics.id(product.category, product.cosmetic)] = true
	return true
end

function Account.ownsProductItem(profile: ProfileTemplate.Profile, productKey: string): boolean
	local product = Monetization.productByKey[productKey]
	return product ~= nil
		and profile.cosmetics.owned[Cosmetics.id(product.category, product.cosmetic)] == true
end

-- 중간 보스(풍향계 기사) 처치. 반환: 처음 깼는지(보너스 불씨·외형은 처음 한 번만)
function Account.onMidbossCleared(profile: ProfileTemplate.Profile, slot: ProfileTemplate.Slot): boolean
	local first = not slot.midbossCleared
	slot.midbossCleared = true
	slot.midbossKills += 1
	if first then
		for _, item in Cosmetics.rewardsFor("midboss") do
			profile.cosmetics.owned[Cosmetics.id(item.category, item.key)] = true
		end
	end
	return first
end

-- 보스 처치. 반환: 처음 깼는지
function Account.onBossCleared(profile: ProfileTemplate.Profile, slot: ProfileTemplate.Slot): boolean
	local first = not slot.bossCleared
	slot.bossCleared = true
	slot.bossKills += 1
	for _, item in Cosmetics.bossRewards() do
		profile.cosmetics.owned[Cosmetics.id(item.category, item.key)] = true
	end
	return first
end

return Account
