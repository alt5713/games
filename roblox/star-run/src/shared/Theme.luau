--[[
	구역별 테마: 색 팔레트, 재질, 조명 프리셋. 순수 데이터(Roblox API 없음).
	재질은 Enum.Material 이름 문자열로 둔다(WorldBuilder 가 바꾼다).
]]

local Theme = {}

Theme.ZONES = {
	-- 1구역 별밭: 해 질 녘, 보랏빛·분홍 파스텔
	{
		land = { { 160, 226, 196 }, { 150, 206, 240 }, { 196, 176, 240 }, { 246, 182, 210 } },
		material = { box = "Marble", cyl = "Glass", beam = "Foil", wedge = "Marble", accent = "Neon", truss = "Foil" },
		props = { island = "LeafyGrass", rock = "Slate", glow = "Neon", extra = "Glass" },
		checkpoint = { 255, 208, 92 },
		accent = { 255, 236, 150 },
		trim = { 255, 248, 230 },
		moving = { 140, 210, 255 },
		fading = { 255, 196, 232 },
		lighting = {
			ClockTime = 17.6,
			Brightness = 2,
			Ambient = { 96, 86, 140 },
			OutdoorAmbient = { 150, 138, 190 },
			ExposureCompensation = 0.15,
			atmosphere = { Density = 0.26, Haze = 1.2, Glare = 0.35, Color = { 255, 206, 226 }, Decay = { 122, 108, 196 } },
			color = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.14, TintColor = { 255, 244, 252 } },
			bloom = { Intensity = 0.5, Size = 22, Threshold = 1.4 },
		},
	},
	-- 2구역 구름다리: 맑은 낮, 하늘색·흰색·은색
	{
		land = { { 236, 244, 255 }, { 190, 222, 255 }, { 214, 236, 250 }, { 255, 236, 210 } },
		material = { box = "SmoothPlastic", cyl = "Glass", beam = "Foil", wedge = "SmoothPlastic", accent = "Neon", truss = "Foil" },
		props = { island = "Grass", rock = "Limestone", glow = "Neon", extra = "SmoothPlastic" },
		checkpoint = { 120, 206, 255 },
		accent = { 160, 230, 255 },
		trim = { 255, 255, 255 },
		moving = { 255, 214, 120 },
		fading = { 196, 186, 255 },
		belt = { 120, 140, 170 },
		lighting = {
			ClockTime = 13.2,
			Brightness = 2.6,
			Ambient = { 120, 136, 160 },
			OutdoorAmbient = { 170, 190, 214 },
			ExposureCompensation = 0.05,
			atmosphere = { Density = 0.2, Haze = 0.6, Glare = 0.2, Color = { 214, 234, 255 }, Decay = { 150, 190, 236 } },
			color = { Brightness = 0.03, Contrast = 0.05, Saturation = 0.08, TintColor = { 248, 252, 255 } },
			bloom = { Intensity = 0.35, Size = 18, Threshold = 1.6 },
		},
	},
	-- 3구역 달빛 정원: 밤, 남색·은빛·초록, 따뜻한 등불
	{
		land = { { 132, 150, 196 }, { 112, 170, 150 }, { 176, 168, 214 }, { 200, 186, 150 } },
		material = { box = "Slate", cyl = "Wood", beam = "WoodPlanks", wedge = "Marble", accent = "Neon", truss = "Wood" },
		props = { island = "LeafyGrass", rock = "Basalt", glow = "Neon", extra = "Wood" },
		checkpoint = { 186, 214, 255 },
		accent = { 255, 214, 140 },
		trim = { 220, 230, 255 },
		moving = { 255, 186, 120 },
		fading = { 170, 255, 220 },
		belt = { 80, 90, 120 },
		lighting = {
			ClockTime = 23.6,
			Brightness = 1.6,
			Ambient = { 70, 76, 120 },
			OutdoorAmbient = { 110, 120, 170 },
			ExposureCompensation = 0.35,
			atmosphere = { Density = 0.3, Haze = 1.6, Glare = 0.1, Color = { 150, 160, 220 }, Decay = { 60, 64, 120 } },
			color = { Brightness = 0.04, Contrast = 0.1, Saturation = 0.05, TintColor = { 232, 238, 255 } },
			bloom = { Intensity = 0.7, Size = 24, Threshold = 1.2 },
		},
	},
}

Theme.PLAZA = { 112, 104, 184 }
Theme.SPAWN = { 255, 236, 170 }
Theme.LAVA = { 255, 96, 40 }
Theme.HAZARD = { 255, 120, 90 }
Theme.JUMP_PAD = { 120, 255, 170 }
Theme.SPEED_PAD = { 255, 180, 60 }

-- 밝기(0~255), 테두리가 어둡지 않은지 검사할 때 쓴다
function Theme.luminance(c): number
	return 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
end

function Theme.zone(zone: number)
	return Theme.ZONES[zone] or Theme.ZONES[1]
end

local function tint(c, t: number)
	return {
		math.floor(c[1] + (255 - c[1]) * t + 0.5),
		math.floor(c[2] + (255 - c[2]) * t + 0.5),
		math.floor(c[3] + (255 - c[3]) * t + 0.5),
	}
end
Theme.tint = tint

function Theme.shade(c, k: number)
	return { math.floor(c[1] * k + 0.5), math.floor(c[2] * k + 0.5), math.floor(c[3] * k + 0.5) }
end

-- 조각 하나의 색·재질(문자열)
function Theme.look(p): ({ number }, string)
	local z = Theme.zone(p.zone or 1)
	if p.kind == "plaza" then
		return Theme.PLAZA, "Marble"
	elseif p.kind == "checkpoint" then
		return z.checkpoint, "Marble"
	elseif p.kind == "truss" then
		return z.trim, z.material.truss
	elseif p.kind == "hub" then
		return z.trim, "Foil"
	elseif p.behavior == "lava" then
		return Theme.LAVA, "CrackedLava"
	elseif p.behavior == "spin" then
		return Theme.HAZARD, "Neon"
	elseif p.behavior == "jumppad" then
		return Theme.JUMP_PAD, "Neon"
	elseif p.behavior == "speedpad" then
		return Theme.SPEED_PAD, "Neon"
	end
	if p.move then
		return z.moving, "Glass"
	elseif p.fade then
		return z.fading, "Glass"
	elseif p.belt then
		return z.belt or z.trim, "DiamondPlate"
	end
	local list = z.land
	local color = list[(p.id or 1) % #list + 1]
	return color, z.material[p.shape] or "SmoothPlastic"
end

return Theme
