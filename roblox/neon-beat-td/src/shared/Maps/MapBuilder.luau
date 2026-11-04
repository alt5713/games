--!strict
-- 맵 정의 → 파트 사양 목록 (순수 함수). 서버 MapService 가 이 목록으로 기본 파트를 만든다.
-- 모든 아트는 기본 도형(Part 블록·원기둥·구, WedgePart)으로 프로시저럴 생성 (외부 에셋 없음).
-- 재질은 Neon · SmoothPlastic 두 가지만, 표면은 모두 매끈하게(돌기 없는 면) — MapService 가 Smooth 로 설정.
-- 장식(Deco*)은 모두 배치 영역 밖에 둔다 (배치·경로와 겹치지 않음, 스펙이 검사).

local Rng = require(script.Parent.Parent.Util.Rng)

local MapBuilder = {}

export type Shape = "Block" | "Cylinder" | "Ball" | "Wedge"
export type PartSpec = {
	name: string,
	shape: Shape, -- "Wedge" 는 WedgePart 로 만든다
	className: "Part" | "WedgePart",
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: string, -- Enum.Material 이름
	transparency: number,
	canCollide: boolean,
}

MapBuilder.MATERIALS = { "Neon", "SmoothPlastic" }
MapBuilder.PART_BUDGET = 160 -- 맵 하나의 파트 상한 (모바일 성능)

local function spec(
	name: string,
	shape: Shape,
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
		className = if shape == "Wedge" then "WedgePart" else "Part",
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
				"SmoothPlastic",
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
				"SmoothPlastic",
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

	MapBuilder.decorate(parts, def)
	-- 무대·균열 자리와 겹치는 외곽 기둥은 뺀다
	local keepOut = {}
	for _, ps in parts do
		if ps.name == "DecoStage" or ps.name == "DecoRift3" then
			table.insert(keepOut, ps.cframe.Position)
		end
	end
	for i = #parts, 1, -1 do
		local ps = parts[i]
		if string.match(ps.name, "^Pillar") then
			local p = ps.cframe.Position
			for _, k in keepOut do
				local dx, dz = p.X - k.X, p.Z - k.Z
				if dx * dx + dz * dz < 13 * 13 then
					table.remove(parts, i)
					break
				end
			end
		end
	end
	return parts
end

-- 다른 곳(로비)에서 같은 규칙으로 사양을 만들 때 쓰는 도우미
MapBuilder.spec = spec

-- 무대 장식 (모두 배치 영역 밖): 가장자리 네온 띠, 코어 뒤 무대(쐐기 계단·스피커·조명 바),
-- 스폰 쪽 "소음 균열"(뾰족한 쐐기), 반대편 이퀄라이저 막대, 네 모서리 스포트라이트
function MapBuilder.decorate(parts: { PartSpec }, def: any)
	local b = def.bounds
	local theme = def.theme
	local width = b.maxX - b.minX
	local depth = b.maxZ - b.minZ
	local cx, cz = (b.minX + b.maxX) / 2, (b.minZ + b.maxZ) / 2
	local pts = def.waypoints
	local start, goal = pts[1], pts[#pts]

	-- 1) 가장자리 네온 띠 (영역 바로 바깥 3 스터드)
	local strips = {
		{ id = "N", size = Vector3.new(width + 6, 0.3, 0.6), pos = Vector3.new(cx, 0.15, b.maxZ + 3) },
		{ id = "S", size = Vector3.new(width + 6, 0.3, 0.6), pos = Vector3.new(cx, 0.15, b.minZ - 3) },
		{ id = "E", size = Vector3.new(0.6, 0.3, depth + 6), pos = Vector3.new(b.maxX + 3, 0.15, cz) },
		{ id = "W", size = Vector3.new(0.6, 0.3, depth + 6), pos = Vector3.new(b.minX - 3, 0.15, cz) },
	}
	for _, st in strips do
		table.insert(
			parts,
			spec("DecoStrip" .. st.id, "Block", st.size, CFrame.new(st.pos), theme.accent2, "Neon", 0, false)
		)
	end

	-- 가장 가까운 바깥 방향 (점 → 영역 밖으로 나가는 축)
	local function outward(p: Vector3): (Vector3, Vector3)
		local d = {
			{ b.maxX - p.X, Vector3.new(1, 0, 0) },
			{ p.X - b.minX, Vector3.new(-1, 0, 0) },
			{ b.maxZ - p.Z, Vector3.new(0, 0, 1) },
			{ p.Z - b.minZ, Vector3.new(0, 0, -1) },
		}
		table.sort(d, function(x, y)
			return x[1] < y[1]
		end)
		local dir = d[1][2]
		-- 영역 경계 위의 점 (그 축으로 밀어냄)
		local edge = Vector3.new(
			if dir.X > 0 then b.maxX elseif dir.X < 0 then b.minX else math.clamp(p.X, b.minX, b.maxX),
			0,
			if dir.Z > 0 then b.maxZ elseif dir.Z < 0 then b.minZ else math.clamp(p.Z, b.minZ, b.maxZ)
		)
		return edge, dir
	end

	-- 2) 코어 뒤 무대: 바닥판 + 쐐기 계단 + 원기둥 스피커 2개 + 위쪽 조명 바
	do
		local edge, dir = outward(goal)
		local side = Vector3.new(dir.Z, 0, -dir.X) -- 무대 폭 방향
		local center = edge + dir * 9
		local look = CFrame.lookAt(center, center - dir) -- 무대가 맵 쪽을 본다
		table.insert(
			parts,
			spec(
				"DecoStage",
				"Block",
				Vector3.new(18, 1.2, 8),
				look + Vector3.new(0, 0.6, 0),
				Color3.fromRGB(24, 22, 40),
				"SmoothPlastic"
			)
		)
		table.insert(
			parts,
			spec(
				"DecoStageStep",
				"Wedge",
				Vector3.new(18, 1.2, 2.5),
				look * CFrame.new(0, 0.6, -5.25),
				theme.path,
				"SmoothPlastic"
			)
		)
		for i = -1, 1, 2 do
			local pos = center + side * (i * 7.5) + Vector3.new(0, 3.2, 0)
			table.insert(
				parts,
				spec(
					"DecoSpeaker" .. i,
					"Block",
					Vector3.new(3, 5, 3),
					CFrame.new(pos),
					Color3.fromRGB(16, 16, 22),
					"SmoothPlastic"
				)
			)
			table.insert(
				parts,
				spec(
					"DecoSpeakerCone" .. i,
					"Cylinder",
					Vector3.new(0.3, 2.2, 2.2),
					CFrame.lookAt(pos - dir * 1.55, pos - dir * 3) * CFrame.Angles(0, math.rad(90), 0),
					theme.accent,
					"Neon",
					0,
					false
				)
			)
		end
		table.insert(
			parts,
			spec(
				"DecoLightBar",
				"Block",
				Vector3.new(18, 0.5, 0.5),
				look + Vector3.new(0, 7, 0),
				theme.accent2,
				"Neon",
				0,
				false
			)
		)
	end

	-- 3) 스폰 쪽 "소음 균열": 뾰족한 쐐기 5개 (시드로 높이)
	do
		local rng = Rng.new(def.seed + 7)
		local edge, dir = outward(start)
		local side = Vector3.new(dir.Z, 0, -dir.X)
		for i = 1, 5 do
			local h = 3 + rng:next() * 5
			local pos = edge + dir * (4 + rng:next() * 3) + side * ((i - 3) * 3) + Vector3.new(0, h / 2, 0)
			table.insert(
				parts,
				spec(
					"DecoRift" .. i,
					"Wedge",
					Vector3.new(1.6, h, 2.4),
					CFrame.lookAt(pos, pos - dir),
					if i % 2 == 0 then theme.accent else Color3.fromRGB(60, 20, 70),
					if i % 2 == 0 then "Neon" else "SmoothPlastic",
					0,
					false
				)
			)
		end
	end

	-- 4) 이퀄라이저 막대: 북쪽 가장자리 바깥 9 스터드에 12개
	do
		local rng = Rng.new(def.seed + 13)
		for i = 1, 12 do
			local x = b.minX + width * (i - 0.5) / 12
			local h = 2 + rng:next() * 6
			table.insert(
				parts,
				spec(
					"DecoEq" .. i,
					"Block",
					Vector3.new(2, h, 1),
					CFrame.new(x, h / 2, b.maxZ + 9),
					if i % 3 == 0 then theme.accent else theme.accent2,
					"Neon",
					0.1,
					false
				)
			)
		end
	end

	-- 5) 네 모서리 스포트라이트 (원기둥 받침 + 네온 렌즈)
	local corners = {
		Vector3.new(b.minX - 7, 0, b.minZ - 7),
		Vector3.new(b.maxX + 7, 0, b.minZ - 7),
		Vector3.new(b.minX - 7, 0, b.maxZ + 7),
		Vector3.new(b.maxX + 7, 0, b.maxZ + 7),
	}
	for i, c in corners do
		table.insert(
			parts,
			spec(
				"DecoSpotBase" .. i,
				"Cylinder",
				Vector3.new(3, 2.4, 2.4),
				CFrame.new(c + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(30, 28, 44),
				"SmoothPlastic"
			)
		)
		table.insert(
			parts,
			spec(
				"DecoSpotLens" .. i,
				"Cylinder",
				Vector3.new(0.4, 2, 2),
				CFrame.lookAt(c + Vector3.new(0, 3.2, 0), Vector3.new(cx, 0, cz))
					* CFrame.Angles(0, math.rad(90), 0),
				theme.accent,
				"Neon",
				0,
				false
			)
		)
	end
end

return MapBuilder
