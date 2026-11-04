--!strict
--[[
	꾸미기 아이템 (능력치 없음 — 외형 전용). 장착하면 무대 배경 조명 색만 바뀐다.
	source: 얻는 방법
	  invite : 친구 초대 보너스 (초대한 사람·초대받은 사람 모두) — 프로필에 저장
	  pass   : 게임 패스 보유 시 (passKey)
	  premium: Roblox Premium 회원 전용
	  free   : 기본
]]

export type Item = { id: string, nameKey: string, source: string, color: Color3, passKey: string? }
export type Cosmetics = { owned: { [string]: boolean }, equipped: string }
-- 프로필에 저장되지 않는 보유 근거(게임 패스·Premium) — 서버가 매번 계산해 넘긴다.
export type Entitlements = { passes: { [string]: boolean }, premium: boolean }

local CosmeticCatalog = {}

-- stylua: ignore
CosmeticCatalog.list = table.freeze({
	{ id = "default", nameKey = "cos.default", source = "free", color = Color3.fromRGB(255, 120, 190) },
	{ id = "friend_lightstick", nameKey = "cos.friend_lightstick", source = "invite", color = Color3.fromRGB(120, 230, 255) },
	{ id = "vip_gold", nameKey = "cos.vip_gold", source = "pass", passKey = "vip_lights", color = Color3.fromRGB(255, 205, 60) },
	{ id = "neon_blue", nameKey = "cos.neon_blue", source = "pass", passKey = "neon_pack", color = Color3.fromRGB(60, 120, 255) },
	{ id = "neon_green", nameKey = "cos.neon_green", source = "pass", passKey = "neon_pack", color = Color3.fromRGB(70, 240, 140) },
	{ id = "neon_violet", nameKey = "cos.neon_violet", source = "pass", passKey = "neon_pack", color = Color3.fromRGB(170, 90, 255) },
	{ id = "premium_aurora", nameKey = "cos.premium_aurora", source = "premium", color = Color3.fromRGB(120, 255, 220) },
}) :: { Item }

local byId: { [string]: Item } = {}
for _, item in CosmeticCatalog.list do
	byId[item.id] = item
end
CosmeticCatalog.byId = byId

function CosmeticCatalog.get(id: string): Item?
	return byId[id]
end

-- 보유 목록에 추가(초대 보너스 등 저장형만). 반환: 새로 얻었는지
function CosmeticCatalog.grant(cosmetics: Cosmetics, id: string): boolean
	local item = byId[id]
	if item == nil or item.source ~= "invite" or cosmetics.owned[id] then
		return false
	end
	cosmetics.owned[id] = true
	return true
end

function CosmeticCatalog.isOwned(cosmetics: Cosmetics, id: string, entitlements: Entitlements?): boolean
	local item = byId[id]
	if item == nil then
		return false
	end
	if item.source == "free" then
		return true
	elseif item.source == "pass" then
		return entitlements ~= nil and item.passKey ~= nil and entitlements.passes[item.passKey] == true
	elseif item.source == "premium" then
		return entitlements ~= nil and entitlements.premium
	end
	return cosmetics.owned[id] == true
end

-- 보유한 아이템 id 목록(표시용)
function CosmeticCatalog.ownedIds(cosmetics: Cosmetics, entitlements: Entitlements?): { string }
	local ids = {}
	for _, item in CosmeticCatalog.list do
		if CosmeticCatalog.isOwned(cosmetics, item.id, entitlements) then
			table.insert(ids, item.id)
		end
	end
	return ids
end

-- 장착. 보유한 아이템만 가능
function CosmeticCatalog.equip(cosmetics: Cosmetics, id: string, entitlements: Entitlements?): boolean
	if not CosmeticCatalog.isOwned(cosmetics, id, entitlements) then
		return false
	end
	cosmetics.equipped = id
	return true
end

-- 실제로 보여 줄 조명 색. 장착한 아이템을 더 이상 보유하지 않으면(패스 환불·Premium 해지) 기본(nil).
function CosmeticCatalog.activeColor(cosmetics: Cosmetics, entitlements: Entitlements?): Color3?
	local id = cosmetics.equipped
	if id == nil or id == "default" or not CosmeticCatalog.isOwned(cosmetics, id, entitlements) then
		return nil
	end
	local item = byId[id]
	return item and item.color
end

return CosmeticCatalog
