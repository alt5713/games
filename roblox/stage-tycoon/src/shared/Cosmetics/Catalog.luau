--!strict
--[[
	꾸미기 아이템 (능력치 없음 — 외형 전용). 장착하면 무대 조명·응원봉 색만 바뀐다.
	source: 얻는 방법
	  invite : 친구 초대 보너스 (초대한 사람·초대받은 사람 모두)
	  pass   : 게임 패스 (Phase 5)
	  free   : 기본
]]

export type Item = { id: string, nameKey: string, source: string, color: Color3 }

local CosmeticCatalog = {}

-- stylua: ignore
CosmeticCatalog.list = table.freeze({
	{ id = "default", nameKey = "cos.default", source = "free", color = Color3.fromRGB(255, 120, 190) },
	{ id = "friend_lightstick", nameKey = "cos.friend_lightstick", source = "invite", color = Color3.fromRGB(120, 230, 255) },
}) :: { Item }

local byId: { [string]: Item } = {}
for _, item in CosmeticCatalog.list do
	byId[item.id] = item
end
CosmeticCatalog.byId = byId

function CosmeticCatalog.get(id: string): Item?
	return byId[id]
end

-- 보유 목록에 추가. 반환: 새로 얻었는지
function CosmeticCatalog.grant(
	cosmetics: { owned: { [string]: boolean }, equipped: string },
	id: string
): boolean
	if byId[id] == nil or cosmetics.owned[id] then
		return false
	end
	cosmetics.owned[id] = true
	return true
end

-- 장착. 보유한 아이템(또는 기본)만 가능
function CosmeticCatalog.equip(
	cosmetics: { owned: { [string]: boolean }, equipped: string },
	id: string
): boolean
	local item = byId[id]
	if item == nil then
		return false
	end
	if item.source ~= "free" and not cosmetics.owned[id] then
		return false
	end
	cosmetics.equipped = id
	return true
end

return CosmeticCatalog
