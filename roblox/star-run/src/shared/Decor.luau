--[[
	별길 달리기 꾸밈(장식) 배치 데이터. 순수 계산만 한다(Roblox API 없음) → Lune 으로 검사 가능.

	원칙
	- 모든 꾸밈 파트는 부딪히지 않는다(collide = false). 서버가 CanCollide/CanQuery/CanTouch 를 끈다.
	- 발판 윗면 위 머리 공간(윗면 ~ 윗면+CLEARANCE)과, 이어지는 두 발판 사이 점프 통로를 침범하지 않는다.
	  (광장 위 꾸밈만 예외: 대신 "출발 길"과 스폰 주변은 비워 둔다.)
	- 발판 테두리(skirt)는 발판보다 살짝 넓고, 윗면보다 SKIRT_DROP 만큼 아래에 있다 → 윗면·옆면이 구분돼 보인다.

	반환: Decor.build(data) → { parts = { DecorPart... }, startLane = Box }
	  DecorPart = { name, role, cx, cy, cz, sx, sy, sz, color = {r,g,b}, material, shape?, transparency?, owner? }
	  role: "skirt" | "flag" | "finish" | "plaza" | "sky"
]]

local StageData = require(script and script.Parent and script.Parent:FindFirstChild("StageData") or "./StageData")

local Decor = {}

Decor.SKIRT_DROP = 0.3 -- 테두리 윗면이 발판 윗면보다 이만큼 낮다
Decor.SKIRT_GROW = 0.3 -- 테두리가 발판보다 한쪽으로 이만큼 넓다
Decor.SKIRT_HEIGHT = 1.2

-- 스테이지별 윗면 색(별밭 밤하늘 파스텔). 체크포인트는 금색으로 따로.
Decor.STAGE_COLORS = {
	{ 150, 230, 190 }, -- 1 민트
	{ 140, 205, 240 }, -- 2 하늘
	{ 185, 168, 240 }, -- 3 라벤더
	{ 245, 172, 205 }, -- 4 분홍
	{ 250, 196, 150 }, -- 5 살구
	{ 120, 222, 214 }, -- 6 청록
	{ 208, 162, 236 }, -- 7 연보라
	{ 152, 172, 246 }, -- 8 청보라
	{ 242, 152, 182 }, -- 9 장미
	{ 232, 232, 252 }, -- 10 진주
}
Decor.CHECKPOINT_COLOR = { 255, 206, 84 }
Decor.CHECKPOINT_SKIRT = { 255, 160, 60 }
Decor.FINISH_COLOR = { 255, 226, 120 }
Decor.PLAZA_COLOR = { 112, 104, 184 }
Decor.PLAZA_SKIRT = { 70, 62, 130 }
Decor.SPAWN_COLOR = { 255, 236, 170 }
Decor.STAR_COLOR = { 255, 240, 170 }

local HEADINGS = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } -- StageData 와 같은 순서(동, 북, 서, 남)

function Decor.heading(stage: number): (number, number)
	local h = HEADINGS[(stage - 1) % 4 + 1]
	return h[1], h[2]
end

local function shade(c, k: number)
	return { math.floor(c[1] * k + 0.5), math.floor(c[2] * k + 0.5), math.floor(c[3] * k + 0.5) }
end

local function tint(c, t: number) -- 흰색 쪽으로 t 만큼
	return {
		math.floor(c[1] + (255 - c[1]) * t + 0.5),
		math.floor(c[2] + (255 - c[2]) * t + 0.5),
		math.floor(c[3] + (255 - c[3]) * t + 0.5),
	}
end

-- 발판 윗면 색(스테이지 색, 한 칸씩 조금 밝게/어둡게)
function Decor.topColor(info, order: number)
	if info.kind == "plaza" then
		return Decor.PLAZA_COLOR
	elseif info.kind == "checkpoint" then
		return if info.index == StageData.STAGE_COUNT then Decor.FINISH_COLOR else Decor.CHECKPOINT_COLOR
	end
	local base = Decor.STAGE_COLORS[info.stage] or Decor.STAGE_COLORS[1]
	return if order % 2 == 0 then tint(base, 0.22) else base
end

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
	return {
		cx = (x0 + x1) / 2,
		cy = (y0 + y1) / 2,
		cz = (z0 + z1) / 2,
		sx = x1 - x0,
		sy = y1 - y0,
		sz = z1 - z0,
	}
end

--[[
	플레이어가 지나다니는 공간(꾸밈 금지 구역):
	  - 발판마다: 윗면 바로 위 ~ CLEARANCE 높이, 발판 넓이만큼
	  - 이어지는 두 발판마다: 둘을 감싸는 넓이, 높은 쪽 윗면 바로 위 ~ CLEARANCE
	광장(stage 0)은 includePlaza 일 때만 넣는다.
]]
function Decor.playVolumes(data, includePlaza: boolean)
	local volumes = {}
	local list = data.platforms
	local h = StageData.CLEARANCE
	for i, p in list do
		if p.kind ~= "plaza" or includePlaza then
			local half = p.size / 2
			local v = fromRange(p.x - half, p.x + half, p.y + 0.05, p.y + h, p.z - half, p.z + half)
			v.label = string.format("발판 %d 머리 위", i)
			table.insert(volumes, v)
		end
		if i > 1 then
			local a = list[i - 1]
			local ha, hb = a.size / 2, p.size / 2
			local top = math.max(a.y, p.y)
			local v = fromRange(
				math.min(a.x - ha, p.x - hb),
				math.max(a.x + ha, p.x + hb),
				top + 0.05,
				top + h,
				math.min(a.z - ha, p.z - hb),
				math.max(a.z + ha, p.z + hb)
			)
			if a.kind == "plaza" then
				-- 광장→첫 발판 통로는 광장 전체가 아니라 첫 발판 폭만큼만 본다
				v = fromRange(p.x - hb - 8, p.x + hb, top + 0.05, top + h, p.z - hb, p.z + hb)
			end
			v.label = string.format("발판 %d→%d 통로", i - 1, i)
			table.insert(volumes, v)
		end
	end
	return volumes
end

-- 아주 작은 결정적 난수(LCG) — Roblox 와 Lune 에서 같은 결과
local function rng(seed: number)
	local state = seed
	return function(lo: number, hi: number): number
		state = (state * 1103515245 + 12345) % 2147483648
		return lo + (hi - lo) * (state / 2147483648)
	end
end

function Decor.build(data)
	local parts = {}
	local list = data.platforms
	local count = StageData.STAGE_COUNT

	-- 1) 발판 테두리(윗면보다 낮고 조금 넓은 어두운 판)
	for order, p in list do
		local grow = Decor.SKIRT_GROW
		local color, material
		if p.kind == "plaza" then
			color, material, grow = Decor.PLAZA_SKIRT, "SmoothPlastic", 0.6
		elseif p.kind == "checkpoint" then
			color, material = Decor.CHECKPOINT_SKIRT, "Neon"
		else
			color, material = shade(Decor.topColor(p, order), 0.62), "SmoothPlastic"
		end
		local top = p.y - Decor.SKIRT_DROP
		local height = if p.kind == "plaza" then 2.4 else Decor.SKIRT_HEIGHT
		box(parts, {
			name = "Skirt",
			role = "skirt",
			owner = order,
			cx = p.x,
			cy = top - height / 2,
			cz = p.z,
			sx = p.size + grow * 2,
			sy = height,
			sz = p.size + grow * 2,
			color = color,
			material = material,
		})
	end

	-- 2) 체크포인트 깃발(코스 바깥 모서리: 들어오는 방향의 앞쪽, 다음 길의 반대쪽)
	for index = 1, count - 1 do
		local cp = data.checkpoints[index]
		local fx, fz = Decor.heading(index)
		local rx, rz = -fz, fx -- 다음 스테이지가 가는 방향
		local out = cp.size / 2 + 1.4
		local px = cp.x + fx * out - rx * out
		local pz = cp.z + fz * out - rz * out
		local poleHeight = 9
		box(parts, {
			name = "FlagPole",
			role = "flag",
			cx = px,
			cy = cp.y - 1 + poleHeight / 2,
			cz = pz,
			sx = 0.5,
			sy = poleHeight,
			sz = 0.5,
			color = { 245, 245, 255 },
			material = "SmoothPlastic",
			index = index,
		})
		-- 깃발 천: 기둥에서 바깥쪽(-r)으로 뻗는다
		local clothW, clothH = 3.6, 2.4
		local ccx = px - rx * (clothW / 2 + 0.25)
		local ccz = pz - rz * (clothW / 2 + 0.25)
		box(parts, {
			name = "Flag",
			role = "flag",
			cx = ccx,
			cy = cp.y - 1 + poleHeight - clothH / 2 - 0.2,
			cz = ccz,
			sx = if rx ~= 0 then clothW else 0.2,
			sy = clothH,
			sz = if rz ~= 0 then clothW else 0.2,
			color = Decor.CHECKPOINT_COLOR,
			material = "Neon",
			index = index,
			billboard = string.format("★ %d", index),
		})
	end

	-- 3) 정상(10스테이지) 도착 문: 맨 끝 가장자리 바깥에 기둥 두 개 + 머리 위 높이 넘는 가로대
	do
		local cp = data.checkpoints[count]
		local fx, fz = Decor.heading(count)
		local rx, rz = -fz, fx
		local out = cp.size / 2 + 1.5
		local pillarH = StageData.CLEARANCE + 4
		for _, side in { -1, 1 } do
			local px = cp.x + fx * out + rx * side * (cp.size / 2 - 1)
			local pz = cp.z + fz * out + rz * side * (cp.size / 2 - 1)
			box(parts, {
				name = "FinishPillar",
				role = "finish",
				cx = px,
				cy = cp.y - 1 + pillarH / 2,
				cz = pz,
				sx = 1.2,
				sy = pillarH,
				sz = 1.2,
				color = Decor.FINISH_COLOR,
				material = "Neon",
			})
		end
		local beamY = cp.y + StageData.CLEARANCE + 1.5
		box(parts, {
			name = "FinishBeam",
			role = "finish",
			cx = cp.x + fx * out,
			cy = beamY,
			cz = cp.z + fz * out,
			sx = if rx ~= 0 then cp.size else 1.2,
			sy = 1.6,
			sz = if rz ~= 0 then cp.size else 1.2,
			color = { 255, 248, 220 },
			material = "SmoothPlastic",
			surfaceText = "★ 별밭 정상 도착! ★",
		})
	end

	-- 4) 광장: 출발 문, 제목 판, 모서리 등불
	local plaza = list[1]
	local edge = plaza.x + plaza.size / 2
	local archX = edge - 2.5
	local archHalf = 7.5
	local archHeight = StageData.CLEARANCE + 3
	for _, side in { -1, 1 } do
		box(parts, {
			name = "StartPost",
			role = "plaza",
			cx = archX,
			cy = plaza.y + archHeight / 2,
			cz = plaza.z + side * archHalf,
			sx = 1.2,
			sy = archHeight,
			sz = 1.2,
			color = Decor.SPAWN_COLOR,
			material = "Neon",
		})
	end
	box(parts, {
		name = "StartBeam",
		role = "plaza",
		cx = archX,
		cy = plaza.y + archHeight + 1,
		cz = plaza.z,
		sx = 1.4,
		sy = 2.6,
		sz = archHalf * 2 + 1.2,
		color = { 70, 62, 140 },
		material = "SmoothPlastic",
		surfaceText = "출발!",
		surfaceFace = "Left", -- 광장 쪽(-X)을 본다
	})
	box(parts, {
		name = "TitleBoard",
		role = "plaza",
		cx = plaza.x + 16,
		cy = plaza.y + 7.5,
		cz = plaza.z - 22,
		sx = 1,
		sy = 8,
		sz = 22,
		color = { 52, 46, 110 },
		material = "SmoothPlastic",
		surfaceText = "별길 달리기",
		surfaceSub = "1구역 별밭 · 노란 별 깃발을 따라 올라가요",
		surfaceFace = "Left",
	})
	for _, c in { { -1, -1 }, { -1, 1 }, { 1, 1 } } do
		local lx = plaza.x + c[1] * (plaza.size / 2 - 3)
		local lz = plaza.z + c[2] * (plaza.size / 2 - 3)
		box(parts, {
			name = "LampPost",
			role = "plaza",
			cx = lx,
			cy = plaza.y + 2.5,
			cz = lz,
			sx = 0.6,
			sy = 5,
			sz = 0.6,
			color = { 230, 228, 250 },
			material = "SmoothPlastic",
		})
		box(parts, {
			name = "Lamp",
			role = "plaza",
			shape = "Ball",
			cx = lx,
			cy = plaza.y + 5.8,
			cz = lz,
			sx = 1.6,
			sy = 1.6,
			sz = 1.6,
			color = Decor.STAR_COLOR,
			material = "Neon",
		})
	end

	-- 5) 하늘의 별과 아래 구름 바다(코스 공간은 피한다)
	local volumes = Decor.playVolumes(data, true)
	local nextRandom = rng(7)
	local stars = 0
	local tries = 0
	while stars < 40 and tries < 2000 do
		tries += 1
		local s = nextRandom(0.8, 2.2)
		local star = {
			name = "Star",
			role = "sky",
			shape = "Ball",
			cx = nextRandom(-70, 180),
			cy = nextRandom(-8, 100),
			cz = nextRandom(-80, 150),
			sx = s,
			sy = s,
			sz = s,
			color = Decor.STAR_COLOR,
			material = "Neon",
		}
		-- 발판 근처(옆 3, 위아래 3)와 노는 공간에서 멀리
		local ok = true
		local probe = { cx = star.cx, cy = star.cy, cz = star.cz, sx = s + 6, sy = s + 6, sz = s + 6 }
		for _, v in volumes do
			if Decor.overlaps(probe, v) then
				ok = false
				break
			end
		end
		if ok then
			for _, p in list do
				local pv = { cx = p.x, cy = p.y - 1, cz = p.z, sx = p.size, sy = 2, sz = p.size }
				if Decor.overlaps(probe, pv) then
					ok = false
					break
				end
			end
		end
		if ok then
			stars += 1
			box(parts, star)
		end
	end
	box(parts, {
		name = "CloudSea",
		role = "sky",
		cx = 55,
		cy = -46,
		cz = 30,
		sx = 700,
		sy = 1,
		sz = 700,
		color = { 150, 130, 205 },
		material = "SmoothPlastic",
		transparency = 0.15,
	})

	-- 출발 길: 스폰에서 광장 동쪽 끝까지(첫 발판 폭) — 광장 꾸밈은 여기에 들어오면 안 된다
	local startLane = fromRange(plaza.x - 7, edge, plaza.y + 0.05, plaza.y + StageData.CLEARANCE, plaza.z - 6, plaza.z + 6)
	return { parts = parts, startLane = startLane }
end

return Decor
