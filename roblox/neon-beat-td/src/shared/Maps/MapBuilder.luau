--!strict
-- 맵 정의 → 파트 사양 목록 (순수 함수). 서버 MapService 가 이 목록으로 기본 파트를 만든다.
-- 모든 아트는 기본 도형으로 프로시저럴 생성 (외부 에셋 없음).

local Rng = require(script.Parent.Parent.Util.Rng)

local MapBuilder = {}

export type PartSpec = {
	name: string,
	shape: "Block" | "Cylinder" | "Ball",
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: string, -- Enum.Material 이름
	transparency: number,
	canCollide: boolean,
}

local function spec(
	name: string,
	shape: "Block" | "Cylinder" | "Ball",
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: string,
	transparency: number?,
	canCollide: boolean?
): PartSpec
	return {
		name = name,
		shape = shape,
		size = size,
		cframe = cframe,
		color = color,
		material = material,
		transparency = transparency or 0,
		canCollide = if canCollide == nil then true else canCollide,
	}
end

function MapBuilder.build(def: any): { PartSpec }
	local parts: { PartSpec } = {}
	local b = def.bounds
	local theme = def.theme
	local width = b.maxX - b.minX
	local depth = b.maxZ - b.minZ
	local cx, cz = (b.minX + b.maxX) / 2, (b.minZ + b.maxZ) / 2

	-- 바닥 (배치 가능 영역 + 여백)
	table.insert(
		parts,
		spec(
			"Ground",
			"Block",
			Vector3.new(width + 24, 1, depth + 24),
			CFrame.new(cx, -0.5, cz),
			theme.ground,
			"SmoothPlastic"
		)
	)

	-- 경로: 구간마다 박스 + 모서리 원판, 가장자리 네온 라인
	local pts = def.waypoints
	for i = 1, #pts - 1 do
		local a, c = pts[i], pts[i + 1]
		local mid = (a + c) / 2
		local length = (c - a).Magnitude
		local look = CFrame.lookAt(mid, c)
		table.insert(
			parts,
			spec(
				"Path" .. i,
				"Block",
				Vector3.new(def.pathWidth, 0.2, length),
				look + Vector3.new(0, 0.1, 0),
				theme.path,
				"Slate",
				0,
				false
			)
		)
		local half = def.pathWidth / 2
		for side = -1, 1, 2 do
			local edge = look * CFrame.new(side * (half + 0.15), 0.15, 0)
			table.insert(
				parts,
				spec(
					"PathEdge" .. i .. "_" .. side,
					"Block",
					Vector3.new(0.3, 0.1, length),
					edge,
					theme.accent2,
					"Neon",
					0,
					false
				)
			)
		end
	end
	for i = 2, #pts - 1 do
		table.insert(
			parts,
			spec(
				"Corner" .. i,
				"Cylinder",
				Vector3.new(0.2, def.pathWidth, def.pathWidth),
				CFrame.new(pts[i] + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				theme.path,
				"Slate",
				0,
				false
			)
		)
	end

	-- 시작 게이트(소음 균열)와 도착 코어
	local start, goal = pts[1], pts[#pts]
	table.insert(
		parts,
		spec(
			"SpawnGate",
			"Block",
			Vector3.new(def.pathWidth + 2, 8, 1),
			CFrame.lookAt(start, pts[2]) + Vector3.new(0, 4, 0),
			theme.accent,
			"Neon",
			0.3,
			false
		)
	)
	table.insert(
		parts,
		spec(
			"Core",
			"Ball",
			Vector3.new(6, 6, 6),
			CFrame.new(goal + Vector3.new(0, 3, 0)),
			theme.accent2,
			"Neon",
			0.1,
			false
		)
	)

	-- 금지 구역 장식 (스피커 스택) — 배치 판정의 blocked 와 같은 위치
	for i, zone in def.blocked do
		local r = zone.radius
		table.insert(
			parts,
			spec(
				"Speaker" .. i,
				"Block",
				Vector3.new(r * 1.4, 5, r * 1.4),
				CFrame.new(zone.center + Vector3.new(0, 2.5, 0)),
				Color3.fromRGB(20, 20, 24),
				"SmoothPlastic"
			)
		)
		table.insert(
			parts,
			spec(
				"SpeakerCone" .. i,
				"Cylinder",
				Vector3.new(0.4, r, r),
				CFrame.new(zone.center + Vector3.new(0, 3, r * 0.71)) * CFrame.Angles(0, math.rad(90), 0),
				theme.accent,
				"Neon",
				0,
				false
			)
		)
	end

	-- 외곽 장식: 시드 기반 네온 기둥 (배치 영역 밖에만)
	local rng = Rng.new(def.seed)
	local perimeter = 2 * (width + depth)
	local count = math.floor(perimeter / 14)
	for i = 1, count do
		local t = (i - 1) / count * perimeter
		local x, z
		if t < width then
			x, z = b.minX + t, b.minZ - 6
		elseif t < width + depth then
			x, z = b.maxX + 6, b.minZ + (t - width)
		elseif t < 2 * width + depth then
			x, z = b.maxX - (t - width - depth), b.maxZ + 6
		else
			x, z = b.minX - 6, b.maxZ - (t - 2 * width - depth)
		end
		local h = 4 + rng:next() * 10
		local color = if rng:next() < 0.5 then theme.accent else theme.accent2
		table.insert(
			parts,
			spec(
				"Pillar" .. i,
				"Block",
				Vector3.new(1.2, h, 1.2),
				CFrame.new(x, h / 2, z),
				color,
				"Neon",
				0,
				true
			)
		)
	end

	return parts
end

return MapBuilder
