--!strict
-- 외형(코스메틱) 카탈로그. 전투력에 영향이 전혀 없다 — 유닛 테두리 빛 색, 트레일, 이름표 장식뿐.
-- 획득 경로: 기본 / 튜토리얼 완료 / 연속 출석 / 친구 초대 / 상점(게임 패스·개발자 상품, Phase 5).
-- 모든 외형은 기본 도형·색으로 프로시저럴하게 그린다 (외부 에셋 없음).

local Cosmetics = {}

export type Kind = "unitGlow" | "trail" | "nameTag"
export type Cosmetic = {
	id: string,
	kind: Kind,
	color: Color3,
	source: string, -- "default" | "tutorial" | "streak7" | "invite1" | "invite3" | "invite5" | "pass:<key>" | "product:<key>"
	name: { ko: string, en: string },
}

Cosmetics.KINDS = { "unitGlow", "trail", "nameTag" } :: { Kind }

Cosmetics.list = {
	{
		id = "glow_cyan",
		kind = "unitGlow",
		color = Color3.fromRGB(70, 220, 255),
		source = "default",
		name = { ko = "시안 글로우", en = "Cyan Glow" },
	},
	{
		id = "glow_magenta",
		kind = "unitGlow",
		color = Color3.fromRGB(255, 70, 200),
		source = "tutorial",
		name = { ko = "마젠타 글로우", en = "Magenta Glow" },
	},
	{
		id = "glow_violet",
		kind = "unitGlow",
		color = Color3.fromRGB(170, 110, 255),
		source = "streak7",
		name = { ko = "바이올렛 글로우", en = "Violet Glow" },
	},
	{
		id = "glow_gold",
		kind = "unitGlow",
		color = Color3.fromRGB(255, 210, 80),
		source = "invite1",
		name = { ko = "프렌드 골드 글로우", en = "Friend Gold Glow" },
	},
	{
		id = "trail_prism",
		kind = "trail",
		color = Color3.fromRGB(120, 255, 230),
		source = "invite3",
		name = { ko = "프리즘 트레일", en = "Prism Trail" },
	},
	{
		id = "tag_star",
		kind = "nameTag",
		color = Color3.fromRGB(255, 240, 150),
		source = "invite5",
		name = { ko = "스타 이름표", en = "Star Name Tag" },
	},
	{
		id = "glow_sunset",
		kind = "unitGlow",
		color = Color3.fromRGB(255, 130, 70),
		source = "pass:neonPack",
		name = { ko = "선셋 글로우", en = "Sunset Glow" },
	},
	{
		id = "trail_aurora",
		kind = "trail",
		color = Color3.fromRGB(110, 255, 160),
		source = "pass:neonPack",
		name = { ko = "오로라 트레일", en = "Aurora Trail" },
	},
	{
		id = "tag_neon",
		kind = "nameTag",
		color = Color3.fromRGB(255, 90, 160),
		source = "pass:neonPack",
		name = { ko = "네온 이름표", en = "Neon Name Tag" },
	},
	{
		id = "tag_premium",
		kind = "nameTag",
		color = Color3.fromRGB(255, 215, 120),
		source = "premium",
		name = { ko = "프리미엄 이름표", en = "Premium Name Tag" },
	},
	{
		id = "glow_mint",
		kind = "unitGlow",
		color = Color3.fromRGB(140, 255, 200),
		source = "product:glow_mint",
		name = { ko = "민트 글로우", en = "Mint Glow" },
	},
	{
		id = "glow_vip",
		kind = "unitGlow",
		color = Color3.fromRGB(255, 196, 60),
		source = "pass:vipLook",
		name = { ko = "VIP 골드 글로우", en = "VIP Gold Glow" },
	},
	{
		id = "trail_vip",
		kind = "trail",
		color = Color3.fromRGB(255, 225, 120),
		source = "pass:vipLook",
		name = { ko = "VIP 트레일", en = "VIP Trail" },
	},
	{
		id = "tag_vip",
		kind = "nameTag",
		color = Color3.fromRGB(255, 205, 90),
		source = "pass:vipLook",
		name = { ko = "VIP 이름표", en = "VIP Name Tag" },
	},
	{
		id = "glow_premium",
		kind = "unitGlow",
		color = Color3.fromRGB(235, 225, 255),
		source = "premium",
		name = { ko = "프리미엄 글로우", en = "Premium Glow" },
	},
	{
		id = "glow_neonfest",
		kind = "unitGlow",
		color = Color3.fromRGB(255, 120, 255),
		source = "product:glow_neonfest",
		name = { ko = "네온 페스트 글로우", en = "Neon Fest Glow" },
	},
	{
		id = "glow_ice",
		kind = "unitGlow",
		color = Color3.fromRGB(190, 230, 255),
		source = "product:glow_ice",
		name = { ko = "아이스 글로우", en = "Ice Glow" },
	},
} :: { Cosmetic }

Cosmetics.byId = {} :: { [string]: Cosmetic }
for _, c in Cosmetics.list do
	Cosmetics.byId[c.id] = c
end

Cosmetics.DEFAULT = { unitGlow = "glow_cyan" } :: { [string]: string }

function Cosmetics.defaultState(): { owned: { [string]: boolean }, equipped: { [string]: string } }
	return { owned = { glow_cyan = true }, equipped = table.clone(Cosmetics.DEFAULT) }
end

function Cosmetics.owns(data: any, id: string): boolean
	return data.cosmetics.owned[id] == true
end

-- 지급. 반환: 새로 얻었는지
function Cosmetics.grant(data: any, id: string): boolean
	if not Cosmetics.byId[id] or data.cosmetics.owned[id] then
		return false
	end
	data.cosmetics.owned[id] = true
	return true
end

-- 장착 (소유한 것만). id=nil 이 아니라 기본값으로 되돌리려면 기본 외형 id 를 보낸다.
function Cosmetics.equip(data: any, id: any): (boolean, string?)
	if type(id) ~= "string" then
		return false, "bad_id"
	end
	local c = Cosmetics.byId[id]
	if not c then
		return false, "bad_id"
	end
	if not Cosmetics.owns(data, id) then
		return false, "not_owned"
	end
	data.cosmetics.equipped[c.kind] = id
	return true, nil
end

-- 장착 중인 외형의 색 (없으면 nil)
function Cosmetics.equippedColor(data: any, kind: Kind): Color3?
	local id = data.cosmetics and data.cosmetics.equipped[kind]
	local c = id and Cosmetics.byId[id]
	return if c then c.color else nil
end

function Cosmetics.bySource(source: string): { Cosmetic }
	local out = {}
	for _, c in Cosmetics.list do
		if c.source == source then
			table.insert(out, c)
		end
	end
	return out
end

return Cosmetics
