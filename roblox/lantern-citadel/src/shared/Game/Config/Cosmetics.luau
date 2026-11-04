--!strict
--[[
	꾸미기 목록(외형만, 능력치 없음). 색은 RGB 숫자 배열이라 헤드리스 테스트에서도 읽을 수 있다.
	source:
	  default        : 처음부터
	  pass:<key>     : 게임 패스 묶음
	  product:<key>  : 개발자 상품 — 플레이어가 "이것"을 직접 골라 산다(상자·랜덤 없음)
	  reward:boss    : 보스를 처음 쓰러뜨리면(판매하지 않음)
	  reward:midboss : 중간 보스(풍향계 기사)를 처음 쓰러뜨리면(판매하지 않음)
	  reward:daily   : 등불 출석 7번째 도장(판매하지 않음)
	  reward:friend  : 친구와 같은 서버에서 함께 놀면(판매하지 않음, 초대 보상은 외형만)
	  premium        : (품질 Phase 6) Roblox Premium 회원이면(판매하지 않음)
	  wish           : (품질 Phase 6) 불씨 소원 — 게임 재화 불씨로만 뽑음, 모두 같은 확률, 가진 것은 안 나옴(판매하지 않음)
]]

export type Category = "weapon" | "lantern" | "cloak"

export type Cosmetic = {
	key: string,
	category: Category,
	name: string,
	color: { number },
	source: string,
}

local list: { Cosmetic } = {
	-- 무기 빛
	{
		key = "default",
		category = "weapon",
		name = "등불지기 검",
		color = { 200, 200, 210 },
		source = "default",
	},
	{
		key = "brass_blade",
		category = "weapon",
		name = "놋쇠 검",
		color = { 214, 170, 80 },
		source = "pass:weapon_skin_pack",
	},
	{
		key = "moon_blade",
		category = "weapon",
		name = "달빛 검",
		color = { 170, 200, 255 },
		source = "pass:weapon_skin_pack",
	},
	{
		key = "coral_blade",
		category = "weapon",
		name = "산호 검",
		color = { 255, 140, 130 },
		source = "pass:weapon_skin_pack",
	},
	{
		key = "starlight_blade",
		category = "weapon",
		name = "별가루 검",
		color = { 255, 240, 150 },
		source = "product:cos_weapon_starlight",
	},

	-- 허리 등불 불꽃
	{
		key = "default",
		category = "lantern",
		name = "호박색 불꽃",
		color = { 255, 180, 70 },
		source = "default",
	},
	{
		key = "mint_flame",
		category = "lantern",
		name = "박하색 불꽃",
		color = { 120, 240, 200 },
		source = "pass:lantern_skin_pack",
	},
	{
		key = "violet_flame",
		category = "lantern",
		name = "보랏빛 불꽃",
		color = { 180, 130, 255 },
		source = "pass:lantern_skin_pack",
	},
	{
		key = "rose_flame",
		category = "lantern",
		name = "장밋빛 불꽃",
		color = { 255, 130, 180 },
		source = "pass:lantern_skin_pack",
	},
	{
		key = "wind_flame",
		category = "lantern",
		name = "바람결 불꽃",
		color = { 200, 235, 255 },
		source = "reward:midboss",
	},
	{
		key = "aurora_flame",
		category = "lantern",
		name = "오로라 불꽃",
		color = { 140, 255, 160 },
		source = "product:cos_lantern_aurora",
	},

	-- 망토
	{
		key = "default",
		category = "cloak",
		name = "회색 망토",
		color = { 120, 120, 130 },
		source = "default",
	},
	{
		key = "dawn_cloak",
		category = "cloak",
		name = "새벽 파랑 망토",
		color = { 90, 140, 230 },
		source = "product:cos_cloak_dawn",
	},
	{
		key = "forest_cloak",
		category = "cloak",
		name = "숲 초록 망토",
		color = { 80, 170, 110 },
		source = "product:cos_cloak_forest",
	},
	{
		key = "sunset_cloak",
		category = "cloak",
		name = "노을 주황 망토",
		color = { 240, 130, 70 },
		source = "product:cos_cloak_sunset",
	},
	{
		key = "lantern_stamp_cloak",
		category = "cloak",
		name = "등불 도장 망토",
		color = { 250, 210, 120 },
		source = "reward:daily",
	},
	{
		key = "friendship_cloak",
		category = "cloak",
		name = "우정 별빛 망토",
		color = { 150, 200, 255 },
		source = "reward:friend",
	},
	{
		key = "warden_cloak",
		category = "cloak",
		name = "태엽 망토",
		color = { 180, 140, 90 },
		source = "reward:boss",
	},

	-- 품질 Phase 6: VIP 외형 팩(게임 패스, 외형만)
	{
		key = "vip_gold_blade",
		category = "weapon",
		name = "VIP 금빛 검",
		color = { 255, 210, 90 },
		source = "pass:vip_cosmetics",
	},
	{
		key = "vip_sun_flame",
		category = "lantern",
		name = "VIP 햇살 불꽃",
		color = { 255, 230, 140 },
		source = "pass:vip_cosmetics",
	},
	{
		key = "vip_star_cloak",
		category = "cloak",
		name = "VIP 별빛 망토",
		color = { 250, 220, 120 },
		source = "pass:vip_cosmetics",
	},
	-- Premium 회원 전용(판매 안 함): Roblox Premium 회원이면 열림
	{
		key = "premium_aurora_cloak",
		category = "cloak",
		name = "오로라 회원 망토",
		color = { 140, 230, 220 },
		source = "premium",
	},
	-- 불씨 소원(게임 재화 뽑기, 기본 꺼짐)에서만 나오는 외형(판매 안 함)
	{
		key = "wish_ice_flame",
		category = "lantern",
		name = "얼음꽃 불꽃",
		color = { 170, 230, 255 },
		source = "wish",
	},
	{
		key = "wish_peach_flame",
		category = "lantern",
		name = "복숭아 불꽃",
		color = { 255, 190, 170 },
		source = "wish",
	},
	{
		key = "wish_cloud_cloak",
		category = "cloak",
		name = "구름 망토",
		color = { 235, 240, 250 },
		source = "wish",
	},
}

local byCategory: { [string]: { [string]: Cosmetic } } = { weapon = {}, lantern = {}, cloak = {} }
for _, item in list do
	byCategory[item.category][item.key] = table.freeze(item)
end

local function id(category: string, key: string): string
	return category .. ":" .. key
end

local Cosmetics = {}

Cosmetics.list = list
Cosmetics.byCategory = byCategory
Cosmetics.id = id
Cosmetics.CATEGORIES = { weapon = true, lantern = true, cloak = true } :: { [string]: boolean }

function Cosmetics.get(category: string, key: string): Cosmetic?
	local group = byCategory[category]
	return if group then group[key] else nil
end

--[[
	가지고 있는가. owned 는 프로필 cosmetics.owned("category:key" → true), passes 는 보유 게임 패스.
]]
function Cosmetics.owns(
	owned: { [string]: boolean },
	passes: { [string]: boolean },
	category: string,
	key: string
): boolean
	local item = Cosmetics.get(category, key)
	if item == nil then
		return false
	end
	local source = item.source
	if source == "default" then
		return true
	end
	local passKey = source:match("^pass:(.+)$")
	if passKey then
		return passes[passKey] == true
	end
	if source == "premium" then
		-- 서버가 Premium 회원이고 PREMIUM.enabled 일 때만 passes.premium 을 켠다(MonetizationService)
		return passes.premium == true
	end
	return owned[id(category, key)] == true
end

-- 첫 처치 보상 목록(source = "reward:<kind>")
function Cosmetics.rewardsFor(kind: string): { Cosmetic }
	local result = {}
	for _, item in list do
		if item.source == "reward:" .. kind then
			table.insert(result, item)
		end
	end
	return result
end

function Cosmetics.bossRewards(): { Cosmetic }
	return Cosmetics.rewardsFor("boss")
end

-- 판매하지 않는 보상 외형인가
function Cosmetics.isReward(item: Cosmetic): boolean
	return item.source:sub(1, 7) == "reward:"
end

return table.freeze(Cosmetics)
