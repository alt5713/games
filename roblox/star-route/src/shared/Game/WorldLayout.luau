--!strict
--[[
	월드 장식 배치(순수, Quality Phase 9). WorldService 는 이 목록을 그대로 부품으로 만든다(World.spec 이 규칙 검사).
	규칙
	  - 원시 도형만: Ball·Cylinder·Block·Wedge 모양의 Part. 메시·유니언·트러스·돌기 있는 블록 모양 없음.
	  - 재질은 Neon(빛나는 것) 또는 SmoothPlastic(매끈한 것)만.
	  - 모두 자체 창작 모양(정거장 등대·안테나·태양판·안전 부표·행성 띠·성운). 다른 게임·실존 건물 모방 없음.
	  - 날 길을 막지 않게: 정거장 정박 고리 안 비행면(±6 스터드)에는 장식을 두지 않는다.
	  - 성계마다 장식 수 상한(MAX_PER_SYSTEM)으로 모바일 프레임을 지킨다.
	  - 같은 성계는 언제나 같은 배치(날짜·서버와 무관한 고정 시드).
	좌표: 성계 origin 기준 오프셋(스터드). rotation 은 도(degree) 단위 X·Y·Z.
]]

local Engine = script.Parent.Parent.Engine
local Hash = require(Engine.Util.Hash)

local Config = script.Parent.Config
local Raid = require(Config.Raid)
local Sites = require(Config.Sites)
local Systems = require(Config.Systems)
local Tuning = require(Config.Tuning)

export type Shape = "Ball" | "Cylinder" | "Block" | "Wedge"
export type Material = "Neon" | "SmoothPlastic"

export type Piece = {
	name: string,
	shape: Shape,
	size: { number },
	offset: { number },
	rotation: { number },
	color: { number },
	material: Material,
	transparency: number,
	light: number?, -- PointLight 범위(없으면 빛 없음)
}

local WorldLayout = {}

WorldLayout.MAX_PER_SYSTEM = 160
WorldLayout.SHAPES = table.freeze({ Ball = true, Cylinder = true, Block = true, Wedge = true })
WorldLayout.MATERIALS = table.freeze({ Neon = true, SmoothPlastic = true })
WorldLayout.CLEAR_LANE = 6 -- 정박 고리 안 비행면 위아래 이만큼은 비운다

local function piece(
	name: string,
	shape: Shape,
	size: { number },
	offset: { number },
	color: { number },
	material: Material,
	rotation: { number }?,
	transparency: number?,
	light: number?
): Piece
	return {
		name = name,
		shape = shape,
		size = size,
		offset = offset,
		rotation = rotation or { 0, 0, 0 },
		color = color,
		material = material,
		transparency = transparency or 0,
		light = light,
	}
end

-- 고정 시드 난수(0~1): 같은 성계는 언제나 같은 배치
local function roller(key: string): () -> number
	local r = Hash.rng(Hash.string(key))
	return function(): number
		return Hash.next(r)
	end
end

local function lerp(a: { number }, b: { number }, t: number): { number }
	return {
		math.floor(a[1] + (b[1] - a[1]) * t + 0.5),
		math.floor(a[2] + (b[2] - a[2]) * t + 0.5),
		math.floor(a[3] + (b[3] - a[3]) * t + 0.5),
	}
end

-- 정거장 둘레 장식: 갑판 가장자리 불빛, 안테나 팔 4개 + 끝 불빛, 태양판(쐐기) 2쌍, 정박 길 안내등
local function station(systemId: string, out: { Piece })
	local info = Systems.info[systemId]
	local accent = info.starColor
	local deckR = 28
	for i = 1, 16 do
		local a = (i / 16) * math.pi * 2
		table.insert(
			out,
			piece(
				"DeckLight",
				"Ball",
				{ 1.4, 1.4, 1.4 },
				{ math.cos(a) * (deckR - 1), 0.4, math.sin(a) * (deckR - 1) },
				if i % 2 == 0 then accent else { 255, 255, 255 },
				"Neon"
			)
		)
	end
	for i = 1, 4 do
		local a = (i / 4) * math.pi * 2 + math.pi / 4
		local len = 18
		local cx, cz = math.cos(a) * (deckR + len / 2), math.sin(a) * (deckR + len / 2)
		table.insert(
			out,
			piece(
				"Antenna",
				"Cylinder",
				{ len, 1.2, 1.2 },
				{ cx, -2, cz },
				{ 200, 205, 225 },
				"SmoothPlastic",
				{ 0, -math.deg(a), 0 }
			)
		)
		table.insert(
			out,
			piece(
				"AntennaTip",
				"Ball",
				{ 2.4, 2.4, 2.4 },
				{ math.cos(a) * (deckR + len), -2, math.sin(a) * (deckR + len) },
				accent,
				"Neon",
				nil,
				0,
				18
			)
		)
	end
	for _, side in { -1, 1 } do
		for k = 0, 1 do
			table.insert(
				out,
				piece(
					"SolarPanel",
					"Wedge",
					{ 0.4, 6, 14 },
					{ side * (deckR + 10 + k * 15), -6, -6 },
					lerp({ 70, 110, 200 }, accent, 0.25),
					"SmoothPlastic",
					{ 0, 0, side * 90 }
				)
			)
		end
	end
	-- 정박 자리까지 안내등(비행면 아래로 내려 둠: 날 길을 막지 않게)
	for i = 1, 5 do
		table.insert(
			out,
			piece(
				"GuideLight",
				"Cylinder",
				{ 0.4, 2.2, 2.2 },
				{ 0, Tuning.PLANE_HEIGHT - WorldLayout.CLEAR_LANE - 2, 40 + i * 14 },
				{ 255, 220, 110 },
				"Neon",
				{ 0, 0, 90 },
				0.2
			)
		)
	end
end

-- 노랑 성계: 정거장 둘레 안전 구역(해적 약탈 없음) 경계 부표. 초록 성계는 전체가 안전이라 없음
local function safeBuoys(systemId: string, out: { Piece })
	if Systems.info[systemId].safety ~= "yellow" then
		return
	end
	local count = 20
	for i = 1, count do
		local a = (i / count) * math.pi * 2
		table.insert(
			out,
			piece("SafeBuoy", "Ball", { 2.6, 2.6, 2.6 }, {
				math.cos(a) * Raid.SAFE_RADIUS,
				Tuning.PLANE_HEIGHT - WorldLayout.CLEAR_LANE - 1,
				math.sin(a) * Raid.SAFE_RADIUS,
			}, { 90, 230, 150 }, "Neon", nil, 0.15)
		)
	end
end

-- 채굴 장소 장식: 행성은 기울어진 띠 + 작은 위성, 띠·고리는 비행면 아래 작은 바위(구·쐐기)
local function siteDecor(systemId: string, out: { Piece })
	for _, site in Sites.list do
		if site.system == systemId then
			local rng = roller("decor:" .. site.id)
			local base = { site.offset[1], Tuning.PLANE_HEIGHT, site.offset[3] }
			if site.kind == "planet" then
				local color = site.planetColor or { 150, 150, 160 }
				table.insert(
					out,
					piece(
						"PlanetBand",
						"Cylinder",
						{ 0.6, 170, 170 },
						{ base[1], base[2] - 100, base[3] },
						lerp(color, { 255, 255, 255 }, 0.4),
						"Neon",
						{ 18, 0, 90 },
						0.75
					)
				)
				for m = 1, 2 do
					local a = rng() * math.pi * 2
					local s = 8 + rng() * 6
					table.insert(
						out,
						piece("Moonlet", "Ball", { s, s, s }, {
							base[1] + math.cos(a) * (95 + m * 20),
							base[2] - 60 + m * 10,
							base[3] + math.sin(a) * (95 + m * 20),
						}, lerp(color, { 230, 230, 240 }, 0.5), "SmoothPlastic")
					)
				end
			else
				local icy = site.kind == "ring"
				local color = if icy then { 205, 235, 250 } else { 120, 112, 104 }
				for i = 1, 24 do
					local a = (i / 24) * math.pi * 2 + (rng() - 0.5) * 0.1
					local r = site.radius + (rng() - 0.5) * 24
					local s = 2 + rng() * 3
					table.insert(
						out,
						piece(
							"Pebble",
							if i % 3 == 0 then "Wedge" else "Ball",
							{ s, s * 0.8, s },
							{
								base[1] + math.cos(a) * r,
								base[2] - 14 + (rng() - 0.5) * 6,
								base[3] + math.sin(a) * r,
							},
							color,
							if icy and i % 4 == 0 then "Neon" else "SmoothPlastic",
							{ 0, rng() * 360, 0 },
							if icy and i % 4 == 0 then 0.3 else 0
						)
					)
				end
			end
		end
	end
end

-- 하늘 멀리 성운 구름(아주 큰 투명 빛 구) 3개: 성계마다 색이 달라 어디인지 한눈에
local function nebula(systemId: string, out: { Piece })
	local info = Systems.info[systemId]
	local rng = roller("nebula:" .. systemId)
	for i = 1, 3 do
		local a = rng() * math.pi * 2
		local s = 260 + rng() * 160
		table.insert(
			out,
			piece(
				"Nebula",
				"Ball",
				{ s, s * 0.6, s },
				{ math.cos(a) * 1500, 380 + i * 60, math.sin(a) * 1500 },
				lerp(info.skyColor, info.starColor, i / 4),
				"Neon",
				nil,
				0.85
			)
		)
	end
end

function WorldLayout.forSystem(systemId: string): { Piece }
	local out: { Piece } = {}
	if Systems.info[systemId] == nil then
		return out
	end
	station(systemId, out)
	safeBuoys(systemId, out)
	siteDecor(systemId, out)
	nebula(systemId, out)
	return out
end

-- 정박 고리 안 비행면 근처에 있는지(장식이 날 길을 막는지)
function WorldLayout.blocksDockLane(p: Piece): boolean
	local flat = math.sqrt(p.offset[1] ^ 2 + p.offset[3] ^ 2)
	local horizontalHalf = math.max(p.size[1], p.size[2], p.size[3]) / 2 -- 수평은 넉넉하게(가장 긴 변)
	-- 수직 반높이: 안 돌렸으면 Y 크기, Z 축으로 90도 세웠으면 X 크기, 그 밖에는 가장 긴 변(넉넉하게)
	local rx, rz = p.rotation[1], p.rotation[3]
	local verticalHalf = if rx == 0 and rz == 0
		then p.size[2] / 2
		elseif rx == 0 and math.abs(rz) == 90 then p.size[1] / 2
		else horizontalHalf
	local inDock = flat - horizontalHalf <= Tuning.DOCK_RANGE
	local nearPlane = math.abs(p.offset[2] - Tuning.PLANE_HEIGHT) - verticalHalf < WorldLayout.CLEAR_LANE
	return inDock and nearPlane
end

return table.freeze(WorldLayout)
