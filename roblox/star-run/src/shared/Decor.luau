--[[
	별길 달리기 꾸밈(장식) 배치 데이터. 순수 계산만 한다(Roblox API 없음) → Lune 으로 검사 가능.

	원칙
	- 모든 꾸밈 파트는 부딪히지 않는다(collide = false). 빌더가 CanCollide/CanQuery/CanTouch 를 끈다.
	- 플레이어가 지나다니는 공간(Decor.playVolumes)을 침범하지 않는다. 광장 꾸밈은 "출발 길"만 비워 둔다.

	반환: Decor.build(data) → { parts = { DecorPart... }, startLane = Box }
	  DecorPart = { name, role, cx, cy, cz, sx, sy, sz, color = {r,g,b}, material, shape?, transparency?, yaw?, zone? }
]]

local Course = require(script and script.Parent and script.Parent:FindFirstChild("Course") or "./Course")
local Theme = require(script and script.Parent and script.Parent:FindFirstChild("Theme") or "./Theme")

local Decor = {}

Decor.MAX_PARTS = 900 -- 꾸밈 파트 상한(전체 파트 상한은 1,500)
Decor.TRIM_DROP = 0.08 -- 테두리 윗면이 발판 윗면보다 이만큼 낮다(밟는 높이 그대로)
Decor.TRIM_GROW = 0.12 -- 테두리가 발판보다 한쪽으로 이만큼 넓다(얇은 선)
Decor.TRIM_HEIGHT = 0.25

local function box(list, part)
	table.insert(list, part)
	return part
end

-- 축 정렬 상자(중심·크기) 겹침
function Decor.overlaps(a, b): boolean
	return math.abs(a.cx - b.cx) * 2 < a.sx + b.sx
		and math.abs(a.cy - b.cy) * 2 < a.sy + b.sy
		and math.abs(a.cz - b.cz) * 2 < a.sz + b.sz
end

-- 꾸밈 파트 하나가 차지하는 축 정렬 상자(돌린 파트는 넉넉하게)
function Decor.boundsOf(p)
	if p.tilt then
		local m = math.max(p.sx, p.sy, p.sz)
		return { cx = p.cx, cy = p.cy, cz = p.cz, sx = m, sy = m, sz = m }
	elseif p.yaw then
		local c, s = math.abs(math.cos(p.yaw)), math.abs(math.sin(p.yaw))
		return { cx = p.cx, cy = p.cy, cz = p.cz, sx = c * p.sx + s * p.sz, sy = p.sy, sz = s * p.sx + c * p.sz }
	end
	return p
end

local function fromRange(x0, x1, y0, y1, z0, z1)
	return { cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, cz = (z0 + z1) / 2, sx = x1 - x0, sy = y1 - y0, sz = z1 - z0 }
end
Decor.fromRange = fromRange

--[[
	플레이어가 지나다니는 공간(꾸밈 금지 구역):
	  - 밟는 조각마다: 윗면 바로 위 ~ CLEARANCE 높이(움직이는 범위 포함)
	  - 이어지는 두 조각마다: 둘을 감싸는 넓이, 낮은 쪽 윗면 ~ 높은 쪽 윗면 + CLEARANCE
	  - 회전 막대가 도는 원(상자로), 사다리 앞
	광장(plaza)은 includePlaza 일 때만 넣는다.
]]
function Decor.playVolumes(data, includePlaza: boolean)
	local volumes = {}
	local h = Course.CLEARANCE
	for _, p in data.path do
		if p.kind ~= "plaza" or includePlaza then
			local b = Course.bounds(p)
			local low = if p.shape == "wedge" then p.low else b.y1 - (if p.move then p.move.dy else 0)
			local v = fromRange(b.x0, b.x1, math.min(low, b.y1) + 0.05, b.y1 + h, b.z0, b.z1)
			v.label = string.format("조각 %d 머리 위", p.id)
			table.insert(volumes, v)
		end
	end
	for _, l in data.links do
		local a, b = l.from, l.to
		local ba, bb = Course.bounds(a), Course.bounds(b)
		if a.kind == "plaza" then
			-- 광장→첫 발판 통로는 광장 전체가 아니라 첫 발판 폭만큼
			ba = { x0 = bb.x0 - 8, x1 = bb.x0, z0 = bb.z0, z1 = bb.z1, y0 = 0, y1 = 0 }
		end
		local lowTop = math.min(a.top, (if b.shape == "wedge" then b.low else b.top))
		local highTop = math.max(ba.y1, bb.y1)
		local v = fromRange(
			math.min(ba.x0, bb.x0),
			math.max(ba.x1, bb.x1),
			lowTop + 0.05,
			highTop + h,
			math.min(ba.z0, bb.z0),
			math.max(ba.z1, bb.z1)
		)
		v.label = string.format("조각 %d→%d 통로", a.id, b.id)
		table.insert(volumes, v)
	end
	for _, p in data.pieces do
		if p.kind == "truss" then
			local b = Course.bounds(p)
			local v = fromRange(b.x0 - 3, b.x1 + 3, b.y0, b.y1 + h, b.z0 - 3, b.z1 + 3)
			v.label = string.format("사다리 %d", p.id)
			table.insert(volumes, v)
		end
	end
	return volumes
end

local function free(probe, volumes): boolean
	for _, v in volumes do
		if Decor.overlaps(probe, v) then
			return false
		end
	end
	return true
end
Decor.free = free

-- 아주 작은 결정적 난수(LCG) — Roblox 와 Lune 에서 같은 결과
local function rng(seed: number)
	local state = seed
	return function(lo: number, hi: number): number
		state = (state * 1103515245 + 12345) % 2147483648
		return lo + (hi - lo) * (state / 2147483648)
	end
end
Decor.rng = rng

-- 코스 전체를 감싸는 범위
function Decor.courseBounds(data)
	local x0, x1, z0, z1, y1 = math.huge, -math.huge, math.huge, -math.huge, -math.huge
	for _, p in data.pieces do
		local b = Course.bounds(p)
		x0, x1 = math.min(x0, b.x0), math.max(x1, b.x1)
		z0, z1 = math.min(z0, b.z0), math.max(z1, b.z1)
		y1 = math.max(y1, b.y1)
	end
	return x0, x1, z0, z1, y1
end

function Decor.build(data)
	local parts = {}
	local volumes = Decor.playVolumes(data, true)
	local laneVolumes = Decor.playVolumes(data, false)

	-- 1) 체크포인트 깃발: 체크포인트 옆(좌우 중 길을 막지 않는 쪽)
	for index = 1, Course.STAGE_COUNT do
		local cp = data.checkpoints[index]
		local stage = data.stages[index]
		local fx, fz = math.cos(stage.heading), math.sin(stage.heading)
		local rx, rz = -fz, fx
		local zone = Theme.zone(cp.zone)
		local poleHeight = if cp.gate then 14 else 10
		local placed = false
		for _, side in { 1, -1 } do
			for _, back in { 0, -3, 3 } do
				if not placed then
					local out = cp.len / 2 + 1.6
					local px = cp.x + rx * side * out + fx * back
					local pz = cp.z + rz * side * out + fz * back
					local pole = {
						name = "FlagPole",
						role = "flag",
						index = index,
						cx = px,
						cy = cp.top - 1 + poleHeight / 2,
						cz = pz,
						sx = 0.5,
						sy = poleHeight,
						sz = 0.5,
						color = { 245, 245, 255 },
						material = "Foil",
					}
					-- 깃발 천은 기둥에서 바깥쪽으로
					local clothW, clothH = 3.6, 2.4
					local cloth = {
						name = "Flag",
						role = "flag",
						index = index,
						cx = px + rx * side * (clothW / 2 + 0.25),
						cy = cp.top - 1 + poleHeight - clothH / 2 - 0.2,
						cz = pz + rz * side * (clothW / 2 + 0.25),
						sx = clothW,
						sy = clothH,
						sz = 0.2,
						yaw = math.atan2(rz * side, rx * side),
						color = zone.checkpoint,
						material = "Neon",
						billboard = string.format("★ %d", index),
					}
					local clothBox = {
						cx = cloth.cx,
						cy = cloth.cy,
						cz = cloth.cz,
						sx = math.abs(rx) * clothW + 0.4,
						sy = clothH,
						sz = math.abs(rz) * clothW + 0.4,
					}
					if free(pole, laneVolumes) and free(clothBox, laneVolumes) then
						box(parts, pole)
						box(parts, cloth)
						placed = true
					end
				end
			end
		end
	end

	-- 2) 광장: 출발 문, 제목 판, 모서리 등불
	local plaza = data.checkpoints[0]
	local edge = plaza.x + plaza.len / 2
	local archX = edge - 2.5
	local archHalf = 7.5
	local archHeight = Course.CLEARANCE + 3
	for _, side in { -1, 1 } do
		box(parts, {
			name = "StartPost",
			role = "plaza",
			cx = archX,
			cy = plaza.top + archHeight / 2,
			cz = plaza.z + side * archHalf,
			sx = 1.2,
			sy = archHeight,
			sz = 1.2,
			color = Theme.SPAWN,
			material = "Neon",
		})
	end
	box(parts, {
		name = "StartBeam",
		role = "plaza",
		cx = archX,
		cy = plaza.top + archHeight + 1,
		cz = plaza.z,
		sx = 1.4,
		sy = 2.6,
		sz = archHalf * 2 + 1.2,
		color = { 70, 62, 140 },
		material = "SmoothPlastic",
		surfaceText = "출발!",
		surfaceFace = "Left",
	})
	box(parts, {
		name = "TitleBoard",
		role = "plaza",
		cx = plaza.x + 16,
		cy = plaza.top + 7.5,
		cz = plaza.z - 22,
		sx = 1,
		sy = 8,
		sz = 22,
		color = { 52, 46, 110 },
		material = "SmoothPlastic",
		surfaceText = "별길 달리기",
		surfaceSub = "별밭 · 구름다리 · 달빛 정원 — 24 스테이지",
		surfaceFace = "Left",
	})
	for _, c in { { -1, -1 }, { -1, 1 }, { 1, 1 } } do
		local lx = plaza.x + c[1] * (plaza.len / 2 - 3)
		local lz = plaza.z + c[2] * (plaza.len / 2 - 3)
		box(parts, {
			name = "LampPost",
			role = "plaza",
			cx = lx,
			cy = plaza.top + 2.5,
			cz = lz,
			sx = 0.6,
			sy = 5,
			sz = 0.6,
			color = { 230, 228, 250 },
			material = "Foil",
		})
		box(parts, {
			name = "Lamp",
			role = "plaza",
			shape = "Ball",
			cx = lx,
			cy = plaza.top + 5.8,
			cz = lz,
			sx = 1.6,
			sy = 1.6,
			sz = 1.6,
			color = Theme.SPAWN,
			material = "Neon",
		})
	end


	-- 2.5) 발판 테두리: 얇고 밝은 선(윗면보다 살짝 아래, 아주 조금 넓게). 움직이는 조각에는 없음.
	for _, p in data.path do
		if p.kind ~= "plaza" and not p.move and not p.fade and p.shape ~= "wedge" then
			local color = Theme.look(p)
			local trimColor = Theme.tint(color, 0.45)
			local top = p.top - Decor.TRIM_DROP
			local grow = Decor.TRIM_GROW
			local trim = {
				name = "Trim",
				role = "trim",
				owner = p.id,
				cx = p.x,
				cy = top - Decor.TRIM_HEIGHT / 2,
				cz = p.z,
				sy = Decor.TRIM_HEIGHT,
				color = trimColor,
				material = "SmoothPlastic",
				transparency = 0.2,
				zone = p.zone,
			}
			if p.shape == "cyl" then
				trim.shape = "Cylinder"
				trim.sx, trim.sz = p.len + grow * 2, p.len + grow * 2
			else
				trim.sx, trim.sz = p.len + grow * 2, p.wid + grow * 2
				trim.yaw = p.yaw
			end
			if p.kind == "checkpoint" then
				trim.material = "Neon"
				trim.color = Theme.tint(Theme.zone(p.zone).checkpoint, 0.5)
				trim.transparency = 0.1
			end
			box(parts, trim)
		end
	end

	-- 2.6) 체크포인트 둘레 빛 고리(바닥 아래쪽, 은은하게)와 구역 문(구역 끝)
	for index = 1, Course.STAGE_COUNT do
		local cp = data.checkpoints[index]
		local zone = Theme.zone(cp.zone)
		box(parts, {
			name = "CheckpointGlow",
			role = "checkpoint",
			shape = "Cylinder",
			cx = cp.x,
			cy = cp.top - cp.thick - 0.4,
			cz = cp.z,
			sx = cp.len * 0.7,
			sy = 0.6,
			sz = cp.len * 0.7,
			color = zone.accent,
			material = "Neon",
			transparency = 0.35,
			zone = cp.zone,
		})
		if cp.gate then
			local stage = data.stages[index]
			local fx, fz = math.cos(stage.heading), math.sin(stage.heading)
			local rx, rz = -fz, fx
			local pillarH = Course.CLEARANCE + 5
			local isFinish = index == Course.STAGE_COUNT
			local nextZone = Course.ZONES[cp.zone + 1]
			local done = false
			-- 후보: 들어오는 길 양옆에 기둥(back = 0) → 안 되면 체크포인트 뒤쪽 바깥에 나란히(구역이 꺾이는 곳)
			local candidates = {}
			for _, extra in { 1.2, 3, 5 } do
				table.insert(candidates, { half = cp.len / 2 + extra, back = 0 })
			end
			for _, back in { 2, 4 } do
				table.insert(candidates, { half = cp.len / 2 - 1, back = cp.len / 2 + back })
			end
			for _, cand in candidates do
				if not done then
					local half = cand.half
					local bx, bz = cp.x + fx * cand.back, cp.z + fz * cand.back
					local pillars = {}
					for _, side in { -1, 1 } do
						table.insert(pillars, {
							name = "GatePillar",
							role = "gate",
							cx = bx + rx * side * half,
							cy = cp.top - 1 + pillarH / 2,
							cz = bz + rz * side * half,
							sx = 1.4,
							sy = pillarH,
							sz = 1.4,
							color = zone.accent,
							material = "Neon",
							zone = cp.zone,
						})
					end
					local beam = {
						name = "GateBeam",
						role = "gate",
						cx = bx,
						cy = cp.top + pillarH - 0.2,
						cz = bz,
						sx = 1.6,
						sy = 2.4,
						sz = half * 2 + 1.4,
						yaw = stage.heading,
						color = zone.trim,
						material = "Marble",
						surfaceText = if isFinish then "★ 도착! ★" else string.format("%d구역 %s", nextZone.id, nextZone.name),
						surfaceFace = "Left", -- 다가오는 쪽(-진행 방향)
						surfaceFace2 = "Right",
						zone = cp.zone,
					}
					if free(pillars[1], laneVolumes) and free(pillars[2], laneVolumes) and free(Decor.boundsOf(beam), laneVolumes) then
						box(parts, pillars[1])
						box(parts, pillars[2])
						box(parts, beam)
						done = true
					end
				end
			end
		end
	end

	-- 2.7) 구역 소품: 길 옆(옆으로 14~45, 위아래 -25~+12)에 흩어 놓는다. 길 공간과 겹치면 건너뛴다.
	local zoneLands = { {}, {}, {} }
	for _, p in data.path do
		if p.kind == "land" or p.kind == "checkpoint" then
			table.insert(zoneLands[p.zone], p)
		end
	end
	local function pad(b, m: number)
		local q = Decor.boundsOf(b)
		return { cx = q.cx, cy = q.cy, cz = q.cz, sx = q.sx + m, sy = q.sy + m, sz = q.sz + m }
	end
	local function groupFree(group): boolean
		for _, g in group do
			if not free(pad(g, 3), volumes) then
				return false
			end
		end
		return true
	end
	local function scatter(zone: number, count: number, seed: number, near: number, far: number, make)
		local random = rng(seed)
		local lands = zoneLands[zone]
		local placed, tries = 0, 0
		while placed < count and tries < count * 60 do
			tries += 1
			local anchor = lands[math.floor(random(1, #lands + 0.999))]
			local heading = data.stages[anchor.stage].heading
			local side = if random(0, 1) < 0.5 then -1 else 1
			local d = random(near, far)
			local along = random(-8, 8)
			local x = anchor.x - math.sin(heading) * side * d + math.cos(heading) * along
			local z = anchor.z + math.cos(heading) * side * d + math.sin(heading) * along
			local y = anchor.top + random(-25, 12)
			local group = make(x, y, z, random)
			if groupFree(group) then
				for _, g in group do
					g.zone = zone
					box(parts, g)
				end
				placed += 1
			end
		end
	end

	local function island(x, y, z, size, theme, random)
		local group = {
			{
				name = "IslandTop",
				role = "prop",
				shape = "Cylinder",
				cx = x,
				cy = y,
				cz = z,
				sx = size,
				sy = 1.4,
				sz = size,
				color = theme.islandColor,
				material = theme.props.island,
			},
			{
				name = "IslandRock",
				role = "prop",
				shape = "Cylinder",
				cx = x,
				cy = y - 2.2,
				cz = z,
				sx = size * 0.78,
				sy = 3,
				sz = size * 0.78,
				color = theme.rockColor,
				material = theme.props.rock,
			},
			{
				name = "IslandRoot",
				role = "prop",
				shape = "Cylinder",
				cx = x,
				cy = y - 5,
				cz = z,
				sx = size * 0.45,
				sy = 2.6,
				sz = size * 0.45,
				color = Theme.shade(theme.rockColor, 0.85),
				material = theme.props.rock,
			},
		}
		return group
	end

	-- 1구역 별밭: 떠 있는 풀섬 + 반짝이는 별 조각
	local z1 = Theme.zone(1)
	z1.islandColor = { 150, 214, 160 }
	z1.rockColor = { 150, 130, 176 }
	scatter(1, 12, 101, 16, 45, function(x, y, z, random)
		local group = island(x, y, z, random(8, 14), z1, random)
		table.insert(group, {
			name = "StarFlower",
			role = "prop",
			shape = "Ball",
			cx = x + random(-2, 2),
			cy = y + 1.4,
			cz = z + random(-2, 2),
			sx = 1.2,
			sy = 1.2,
			sz = 1.2,
			color = z1.accent,
			material = "Neon",
		})
		return group
	end)
	scatter(1, 36, 102, 12, 40, function(x, y, z, random)
		local spin = random(0, math.pi)
		local color = if random(0, 1) < 0.5 then { 255, 236, 150 } else { 255, 190, 230 }
		return {
			{ name = "StarShard", role = "prop", cx = x, cy = y, cz = z, sx = 2.6, sy = 0.5, sz = 0.5, yaw = spin, tilt = math.rad(45), color = color, material = "Neon" },
			{ name = "StarShard", role = "prop", cx = x, cy = y, cz = z, sx = 2.6, sy = 0.5, sz = 0.5, yaw = spin, tilt = math.rad(-45), color = color, material = "Neon" },
		}
	end)

	-- 2구역 구름다리: 뭉게구름 덩어리 + 무지개 조각 + 작은 섬
	local z2 = Theme.zone(2)
	z2.islandColor = { 170, 226, 150 }
	z2.rockColor = { 214, 210, 200 }
	scatter(2, 18, 201, 14, 45, function(x, y, z, random)
		local group = {}
		local n = 4
		for i = 1, n do
			local s = random(5, 11)
			table.insert(group, {
				name = "CloudPuff",
				role = "prop",
				shape = "Ball",
				cx = x + (i - n / 2) * 3.4,
				cy = y + random(-1, 1.5),
				cz = z + random(-2, 2),
				sx = s,
				sy = s,
				sz = s,
				color = { 250, 252, 255 },
				material = z2.props.extra,
				transparency = 0.05,
			})
		end
		return group
	end)
	scatter(2, 6, 202, 18, 40, function(x, y, z, random)
		return island(x, y, z, random(9, 13), z2, random)
	end)
	scatter(2, 3, 203, 50, 70, function(x, y, z, random)
		local group = {}
		local colors = { { 255, 140, 150 }, { 255, 196, 120 }, { 255, 240, 140 }, { 150, 230, 160 }, { 140, 200, 255 }, { 190, 160, 255 } }
		local radius = 22
		local face = random(0, math.pi)
		for i = 0, 8 do
			local a = math.pi * i / 8
			local cx = x + math.cos(face) * math.cos(a) * radius
			local cz = z + math.sin(face) * math.cos(a) * radius
			table.insert(group, {
				name = "Rainbow",
				role = "prop",
				cx = cx,
				cy = y + math.sin(a) * radius,
				cz = cz,
				sx = 8,
				sy = 1.4,
				sz = 1.4,
				yaw = face + math.pi / 2,
				tilt = a + math.pi / 2,
				color = colors[i % #colors + 1],
				material = "Neon",
				transparency = 0.25,
			})
		end
		return group
	end)

	-- 3구역 달빛 정원: 등불 섬(빛 12개까지) + 나무 섬 + 큰 달
	local z3 = Theme.zone(3)
	z3.islandColor = { 90, 140, 120 }
	z3.rockColor = { 90, 96, 130 }
	local lights = 0
	scatter(3, 16, 301, 10, 22, function(x, y, z, random)
		local group = {
			{ name = "LanternBase", role = "prop", shape = "Cylinder", cx = x, cy = y, cz = z, sx = 3.4, sy = 1, sz = 3.4, color = z3.rockColor, material = z3.props.rock },
			{ name = "LanternPost", role = "prop", cx = x, cy = y + 3.5, cz = z, sx = 0.5, sy = 6, sz = 0.5, color = { 120, 90, 70 }, material = "Wood" },
			{ name = "LanternRoof", role = "prop", cx = x, cy = y + 7.4, cz = z, sx = 2, sy = 0.4, sz = 2, color = { 90, 70, 60 }, material = "Wood" },
			{ name = "Lantern", role = "prop", shape = "Ball", cx = x, cy = y + 6.4, cz = z, sx = 1.6, sy = 1.6, sz = 1.6, color = z3.accent, material = "Neon" },
		}
		return group
	end)
	for _, p in parts do
		if p.name == "Lantern" and lights < 12 then
			lights += 1
			p.light = { range = 14, brightness = 1.2, color = z3.accent }
		end
	end
	scatter(3, 10, 302, 16, 40, function(x, y, z, random)
		local group = island(x, y, z, random(9, 13), z3, random)
		table.insert(group, { name = "TreeTrunk", role = "prop", cx = x, cy = y + 3, cz = z, sx = 1.2, sy = 5, sz = 1.2, color = { 110, 84, 70 }, material = "Wood" })
		table.insert(group, { name = "TreeLeaves", role = "prop", shape = "Ball", cx = x, cy = y + 7, cz = z, sx = 6, sy = 6, sz = 6, color = { 70, 150, 130 }, material = "LeafyGrass" })
		table.insert(group, { name = "TreeLeaves", role = "prop", shape = "Ball", cx = x + 1.5, cy = y + 9, cz = z - 1, sx = 4, sy = 4, sz = 4, color = { 90, 176, 150 }, material = "LeafyGrass" })
		return group
	end)
	do
		local finish = data.checkpoints[Course.STAGE_COUNT]
		box(parts, {
			name = "Moon",
			role = "sky",
			shape = "Ball",
			cx = finish.x - 160,
			cy = finish.top + 90,
			cz = finish.z + 120,
			sx = 48,
			sy = 48,
			sz = 48,
			color = { 240, 244, 255 },
			material = "Neon",
			zone = 3,
		})
	end

	-- 3) 하늘의 별(코스 공간은 피한다)
	local x0, x1, z0, z1, y1 = Decor.courseBounds(data)
	local nextRandom = rng(7)
	local stars, tries = 0, 0
	while stars < 40 and tries < 4000 do
		tries += 1
		local s = nextRandom(0.8, 2.2)
		local star = {
			name = "Star",
			role = "sky",
			shape = "Ball",
			cx = nextRandom(x0 - 40, x1 + 40),
			cy = nextRandom(-10, y1 + 40),
			cz = nextRandom(z0 - 40, z1 + 40),
			sx = s,
			sy = s,
			sz = s,
			color = { 255, 240, 170 },
			material = "Neon",
		}
		local probe = { cx = star.cx, cy = star.cy, cz = star.cz, sx = s + 6, sy = s + 6, sz = s + 6 }
		if free(probe, volumes) then
			stars += 1
			box(parts, star)
		end
	end

	-- 4) 아래 구름 바다
	box(parts, {
		name = "CloudSea",
		role = "sky",
		cx = (x0 + x1) / 2,
		cy = -46,
		cz = (z0 + z1) / 2,
		sx = math.min(2048, x1 - x0 + 600),
		sy = 1,
		sz = math.min(2048, z1 - z0 + 600),
		color = { 150, 130, 205 },
		material = "SmoothPlastic",
		transparency = 0.15,
	})

	-- 출발 길: 스폰에서 광장 동쪽 끝까지 — 광장 꾸밈은 여기에 들어오면 안 된다
	local startLane = fromRange(plaza.x - 7, edge, plaza.top + 0.05, plaza.top + Course.CLEARANCE, plaza.z - 6, plaza.z + 6)
	return { parts = parts, startLane = startLane }
end

return Decor
