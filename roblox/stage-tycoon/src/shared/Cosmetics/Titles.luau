--!strict
--[[
	머리 위 이름표 (외형 전용, 품질 Phase 6). 능력치 없음.
	  vip     : VIP 골드 조명 패스(vip_lights) 보유자 — VIP 외형
	  premium : Roblox Premium 회원 — Premium 전용 외형
	  friend  : 친구 초대 보너스(우정 응원봉)를 받은 유저
	여러 개면 우선순위가 높은 하나만 보인다. 서버가 캐릭터 머리 위에 붙이고, 각 클라이언트가 자기 언어로 바꾼다(WorldText).
]]

local CosmeticCatalog = require(script.Parent.Catalog)

local Titles = {}

export type Title = { id: string, textKey: string, color: { number }, priority: number }

-- stylua: ignore
Titles.list = table.freeze({
	{ id = "vip", textKey = "title.vip", color = { 255, 205, 60 }, priority = 3 },
	{ id = "premium", textKey = "title.premium", color = { 120, 255, 220 }, priority = 2 },
	{ id = "friend", textKey = "title.friend", color = { 120, 230, 255 }, priority = 1 },
}) :: { Title }

local byId: { [string]: Title } = {}
for _, title in Titles.list do
	byId[title.id] = title
end
Titles.byId = byId

-- 보여 줄 이름표 (없으면 nil)
function Titles.forPlayer(
	cosmetics: CosmeticCatalog.Cosmetics,
	entitlements: CosmeticCatalog.Entitlements
): Title?
	local best: Title? = nil
	local function consider(id: string, owned: boolean)
		local title = byId[id]
		if owned and title and (best == nil or title.priority > (best :: Title).priority) then
			best = title
		end
	end
	consider("vip", entitlements.passes.vip_lights == true)
	consider("premium", entitlements.premium == true)
	consider("friend", cosmetics.owned.friend_lightstick == true)
	return best
end

return Titles
