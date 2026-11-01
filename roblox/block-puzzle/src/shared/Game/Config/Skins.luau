--!strict
--[[
	조각 색상·재질 스킨(순수 데이터 — Roblox 타입 없이 RGB 숫자와 재질 이름만 둔다).
	모든 스킨은 외형만 바꾼다. 색 14개는 조각 종류별(Pieces.colorIndex).
	색약 사용자를 위해 조각 이름표·모양 차이도 함께 쓴다.
	"basic"·"pastel" 은 무료, "friend"(우정 무지개)는 친구 초대 보너스, 나머지는 스킨 팩 패스.
]]

export type RGB = { number }

export type Skin = {
	key: string,
	name: string,
	material: string,
	transparency: number,
	palette: { RGB },
	pass: string?,
	unlock: string?, -- "invite": 친구 초대 보너스, "login": 출석 달력 7일째, "premium": Roblox Premium 회원(외형만, 우리가 파는 상품 아님)
}

local basicPalette: { RGB } = {
	{ 242, 201, 76 }, -- 정육면체
	{ 235, 87, 87 }, -- 짧은 막대
	{ 47, 128, 237 }, -- 막대
	{ 39, 174, 96 }, -- 긴 막대
	{ 155, 81, 224 }, -- 꺾쇠
	{ 242, 153, 74 }, -- L자
	{ 86, 204, 242 }, -- T자
	{ 219, 112, 199 }, -- 번개
	{ 111, 207, 151 }, -- 네모판
	{ 130, 130, 230 }, -- 세 갈래
	{ 200, 160, 110 }, -- 아치
	{ 250, 120, 110 }, -- 경사
	{ 120, 190, 120 }, -- 비탈
	{ 170, 110, 80 }, -- 지붕마루
}

local function lerpPalette(palette: { RGB }, toward: RGB, t: number): { RGB }
	local out = {}
	for i, c in palette do
		out[i] = {
			math.floor(c[1] + (toward[1] - c[1]) * t),
			math.floor(c[2] + (toward[2] - c[2]) * t),
			math.floor(c[3] + (toward[3] - c[3]) * t),
		}
	end
	return out
end

local skins: { Skin } = {
	{ key = "basic", name = "기본", material = "SmoothPlastic", transparency = 0, palette = basicPalette },
	{
		key = "pastel",
		name = "파스텔",
		material = "SmoothPlastic",
		transparency = 0,
		palette = lerpPalette(basicPalette, { 255, 255, 255 }, 0.45),
	},
	{
		key = "glass",
		name = "유리",
		material = "Glass",
		transparency = 0.35,
		palette = basicPalette,
		pass = "skin_pack",
	},
	{
		key = "neon",
		name = "네온",
		material = "Neon",
		transparency = 0,
		palette = basicPalette,
		pass = "skin_pack",
	},
	{
		key = "friend",
		name = "우정 무지개",
		material = "SmoothPlastic",
		transparency = 0,
		-- 조각 순서대로 무지개 색을 도는 프로시저럴 팔레트
		palette = (function()
			local out = {}
			for i = 1, #basicPalette do
				local h = (i - 1) / #basicPalette
				local r = math.floor(255 * (0.5 + 0.5 * math.cos(2 * math.pi * h)))
				local g = math.floor(255 * (0.5 + 0.5 * math.cos(2 * math.pi * (h - 1 / 3))))
				local b = math.floor(255 * (0.5 + 0.5 * math.cos(2 * math.pi * (h - 2 / 3))))
				out[i] = { math.max(60, r), math.max(60, g), math.max(60, b) }
			end
			return out
		end)(),
		unlock = "invite",
	},
	{
		key = "wood",
		name = "나무결",
		material = "Wood",
		transparency = 0,
		palette = lerpPalette(basicPalette, { 160, 110, 60 }, 0.55),
		pass = "skin_pack",
	},
}

table.insert(skins, {
	key = "gold",
	name = "황금",
	material = "SmoothPlastic",
	transparency = 0,
	palette = lerpPalette(basicPalette, { 240, 190, 70 }, 0.6),
	pass = "vip_style",
})
table.insert(skins, {
	key = "aurora",
	name = "오로라",
	material = "Neon",
	transparency = 0.1,
	palette = lerpPalette(basicPalette, { 120, 220, 255 }, 0.5),
	unlock = "premium", -- Roblox Premium 회원 전용 외형(Monetization.PREMIUM, 파는 상품이 아님)
})
table.insert(skins, {
	key = "sunset",
	name = "노을빛",
	material = "SmoothPlastic",
	transparency = 0,
	palette = lerpPalette(basicPalette, { 255, 150, 90 }, 0.35),
	unlock = "login",
})

local byKey: { [string]: Skin } = {}
for _, skin in skins do
	byKey[skin.key] = skin
end

return table.freeze({
	list = skins,
	byKey = byKey,
	DEFAULT = "basic",
	SILHOUETTE = { 120, 200, 255 },
	WRONG = { 255, 70, 70 },
	HINT = { 255, 240, 120 },
	FLOOR = { 236, 228, 210 },
	BLUEPRINT = { 70, 120, 200 },
})
