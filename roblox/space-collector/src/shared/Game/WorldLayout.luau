--!strict
--[[
	행성 장식 배치(순수, 시드 고정). WorldService 가 이 목록대로 원시 도형만 만든다.
	규칙(World.spec 이 검사)
	  - 모양: Part(Block·Ball·Cylinder)와 WedgePart 만. 재질: Neon·SmoothPlastic 만.
	    돌기 있는 블록 모양·다른 회사 IP·실존 인물 모습은 만들지 않는다.
	  - 자리: 행성 지면 안(가장자리 여유), 정거장 패드·워프 게이트 주변은 비워 둔다(비행·판매 방해 금지),
	    장식끼리 너무 붙지 않게.
	  - 개수: 행성마다 상한(성능). 빛나는 등(PointLight)은 더 적게.
	종류
	  crystal  쐐기 2개를 맞댄 수정 기둥(Neon)
	  lamp     원기둥 기둥 + Neon 공 머리(PointLight)
	  ring     떠 있는 얇은 원기둥 고리(Neon, 반투명)
	  rock     반쯤 묻힌 납작한 공(SmoothPlastic)
	  path     패드 → 게이트 사이 바닥 점등(Neon 납작한 원기둥)
]]

local Hash = require(script.Parent.Parent.Engine.Util.Hash)
local Zones = require(script.Parent.Config.Zones)

export type Kind = "crystal" | "lamp" | "ring" | "rock" | "path"

export type Piece = {
	kind: Kind,
	x: number, -- 행성 중심 기준 오프셋(스터드)
	z: number,
	size: number,
	rotation: number, -- 라디안(Y축)
	color: { number },
	light: boolean,
}

local WorldLayout = {}

WorldLayout.PAD_CLEAR = 60 -- 패드 중심에서 이 반경 안은 비움(판매 거리 34 + 여유)
WorldLayout.GATE_CLEAR = 24 -- 게이트 주변 비움
WorldLayout.EDGE_MARGIN = 24 -- 지면 가장자리에서 안쪽으로
WorldLayout.MIN_SPACING = 14 -- 장식끼리 최소 거리(통로 장식 제외)
WorldLayout.MAX_PIECES = 60 -- 행성당 상한(성능)
WorldLayout.MAX_LIGHTS = 8 -- 행성당 PointLight 상한
WorldLayout.GATE_OFFSET = { x = 0, z = 45 } -- WorldService.GATE_OFFSET 과 같은 자리

WorldLayout.COUNTS = table.freeze({ crystal = 14, lamp = 8, ring = 5, rock = 18 })
WorldLayout.PATH_DOTS = 6
WorldLayout.ALLOWED_MATERIALS = table.freeze({ "Neon", "SmoothPlastic" })
WorldLayout.ALLOWED_CLASSES = table.freeze({ "Part", "WedgePart" })

-- 행성 색 → 장식 색(밝게·어둡게)
local function shade(c: { number }, k: number): { number }
	return {
		math.clamp(math.floor(c[1] * k + 0.5), 0, 255),
		math.clamp(math.floor(c[2] * k + 0.5), 0, 255),
		math.clamp(math.floor(c[3] * k + 0.5), 0, 255),
	}
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

function WorldLayout.isClear(x: number, z: number, radius: number): boolean
	if dist(x, z, 0, 0) < WorldLayout.PAD_CLEAR then
		return false
	end
	if dist(x, z, WorldLayout.GATE_OFFSET.x, WorldLayout.GATE_OFFSET.z) < WorldLayout.GATE_CLEAR then
		return false
	end
	return dist(x, z, 0, 0) <= radius - WorldLayout.EDGE_MARGIN
end

function WorldLayout.build(zoneId: string): { Piece }
	local zone = Zones.byId[zoneId]
	local visual = Zones.visuals[zoneId]
	assert(zone and visual, "unknown zone " .. tostring(zoneId))
	local radius = visual.radius
	local state = Hash.rng(zone.order * 7907 + Hash.string(zoneId))
	local function rng(): number
		return Hash.next(state)
	end
	local pieces: { Piece } = {}
	local lights = 0

	-- 패드 → 게이트 통로 불빛(비움 영역 안이라 따로 둔다)
	for i = 1, WorldLayout.PATH_DOTS do
		local t = i / (WorldLayout.PATH_DOTS + 1)
		table.insert(pieces, {
			kind = "path",
			x = WorldLayout.GATE_OFFSET.x * t,
			z = 18 + (WorldLayout.GATE_OFFSET.z - 18) * t,
			size = 2.4,
			rotation = 0,
			color = shade(visual.skyTint, 1.1),
			light = false,
		})
	end

	local placed: { Piece } = {}
	local function tryPlace(kind: Kind, size: number, color: { number }, wantLight: boolean): boolean
		for _ = 1, 40 do
			local angle = rng() * math.pi * 2
			local r = math.sqrt(rng()) * (radius - WorldLayout.EDGE_MARGIN)
			local x, z = math.cos(angle) * r, math.sin(angle) * r
			if WorldLayout.isClear(x, z, radius) then
				local ok = true
				for _, other in placed do
					if dist(x, z, other.x, other.z) < WorldLayout.MIN_SPACING then
						ok = false
						break
					end
				end
				if ok then
					local light = wantLight and lights < WorldLayout.MAX_LIGHTS
					if light then
						lights += 1
					end
					local piece: Piece = {
						kind = kind,
						x = x,
						z = z,
						size = size,
						rotation = rng() * math.pi * 2,
						color = color,
						light = light,
					}
					table.insert(placed, piece)
					table.insert(pieces, piece)
					return true
				end
			end
		end
		return false
	end

	for _ = 1, WorldLayout.COUNTS.lamp do
		tryPlace("lamp", 1.4, shade(visual.skyTint, 1.15), true)
	end
	for _ = 1, WorldLayout.COUNTS.crystal do
		tryPlace("crystal", 3 + rng() * 4, shade(visual.skyTint, 0.95), false)
	end
	for _ = 1, WorldLayout.COUNTS.ring do
		tryPlace("ring", 10 + rng() * 6, shade(visual.skyTint, 1.2), false)
	end
	for _ = 1, WorldLayout.COUNTS.rock do
		tryPlace("rock", 5 + rng() * 7, shade(visual.groundColor, 0.8), false)
	end
	while #pieces > WorldLayout.MAX_PIECES do
		table.remove(pieces)
	end
	return pieces
end

return table.freeze(WorldLayout)
