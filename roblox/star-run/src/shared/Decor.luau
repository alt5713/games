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

	-- 3) 하늘의 별(코스 공간은 피한다)
	local x0, x1, z0, z1, y1 = Decor.courseBounds(data)
	local nextRandom = rng(7)
	local stars, tries = 0, 0
	while stars < 60 and tries < 4000 do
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
