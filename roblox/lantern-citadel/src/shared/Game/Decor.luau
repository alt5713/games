--!strict
--[[
	성채 장식 배치(품질 Phase 9). 순수 계산 — 서버 WorldService 가 이 목록대로 원시 도형을 만든다(tests/world.spec 검사).
	  - 무너진 회랑: 벽을 따라 기둥 + 기둥 머리 청록 네온
	  - 종탑 계단: 벽 쪽 작은 하늘색 불빛(어두운 계단이 무섭지 않게)
	  - 등나무 회랑: 원기둥 기둥 + 들보 + 쐐기 지붕 + 연보라 네온 꽃송이
	  - 성문 안뜰: 첫 등불 → 등나무 회랑·무너진 회랑으로 이어지는 바닥 안내 불빛(아이가 길을 찾게)
	  - 태엽 홀: 바깥 벽 위 청록 네온 테두리
	  - 등불: 바닥 둘레 따뜻한 흰빛 고리
	장식은 모두 충돌·판정·터치가 없다(CanCollide·CanQuery·CanTouch = false) — 길·전투·벽 가림 판정에 영향 없음.
]]

local Layout = require(script.Parent.Layout)
local WorldStyle = require(script.Parent.Config.WorldStyle)

export type Piece = {
	name: string,
	kind: string, -- "block" | "wedge" | "cylinder" | "ball"
	material: string, -- "SmoothPlastic" | "Neon"
	color: string, -- WorldStyle.COLORS 키
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	yaw: number?, -- 라디안
	roll: number?, -- 원기둥을 세우거나 눕힐 때(라디안, Z 축)
	zone: string,
}

local Decor = {}

local UP = math.pi / 2 -- Roblox 원기둥은 X 축 방향 → Z 축으로 90도 돌리면 선다

function Decor.list(): { Piece }
	local out: { Piece } = {}
	local function add(p: Piece)
		table.insert(out, p)
	end

	-- 무너진 회랑 기둥(양쪽 벽, 12 스터드마다)
	local c = Layout.corridor
	for z = c.minZ + 8, c.maxZ - 6, 12 do
		for _, side in { -1, 1 } do
			local x = side * (c.maxX - 0.7)
			add({
				name = "CorridorPillar",
				kind = "block",
				material = "SmoothPlastic",
				color = "stoneDark",
				x = x,
				y = 7,
				z = z,
				sx = 1.4,
				sy = 14,
				sz = 1.4,
				zone = "zone.corridor",
			})
			add({
				name = "CorridorTrim",
				kind = "block",
				material = "Neon",
				color = "trim",
				x = x,
				y = 14.2,
				z = z,
				sx = 1.6,
				sy = 0.4,
				sz = 1.6,
				zone = "zone.corridor",
			})
		end
	end

	-- 종탑 계단 벽 불빛
	local s = Layout.stairs
	for z = s.minZ + 4, s.maxZ - 2, 8 do
		local y = Layout.floorY(0, z) + 4
		for _, side in { -1, 1 } do
			add({
				name = "StairGlow",
				kind = "ball",
				material = "Neon",
				color = "guide",
				x = side * (s.maxX - 0.6),
				y = y,
				z = z,
				sx = 0.9,
				sy = 0.9,
				sz = 0.9,
				zone = "zone.stairs",
			})
		end
	end

	-- 등나무 회랑 아치(북·남 가장자리)
	local cl = Layout.cloister
	for x = cl.minX + 6, cl.maxX - 6, 12 do
		for _, side in { -1, 1 } do
			local z = side * (cl.maxZ - 2)
			add({
				name = "WisteriaPost",
				kind = "cylinder",
				material = "SmoothPlastic",
				color = "wood",
				x = x - 3,
				y = 5,
				z = z,
				sx = 10,
				sy = 1,
				sz = 1,
				roll = UP,
				zone = "zone.cloister",
			})
			add({
				name = "WisteriaPost",
				kind = "cylinder",
				material = "SmoothPlastic",
				color = "wood",
				x = x + 3,
				y = 5,
				z = z,
				sx = 10,
				sy = 1,
				sz = 1,
				roll = UP,
				zone = "zone.cloister",
			})
			add({
				name = "WisteriaBeam",
				kind = "block",
				material = "SmoothPlastic",
				color = "wood",
				x = x,
				y = 10.3,
				z = z,
				sx = 7.4,
				sy = 0.6,
				sz = 1.2,
				zone = "zone.cloister",
			})
			add({
				name = "WisteriaRoof",
				kind = "wedge",
				material = "SmoothPlastic",
				color = "wisteriaLeaf",
				x = x,
				y = 11.3,
				z = z,
				sx = 7.6,
				sy = 1.4,
				sz = 2.4,
				yaw = if side > 0 then math.pi else 0,
				zone = "zone.cloister",
			})
			for i = -1, 1 do
				add({
					name = "WisteriaBloom",
					kind = "ball",
					material = "Neon",
					color = "wisteria",
					x = x + i * 2.2,
					y = 9.2 - math.abs(i) * 0.5,
					z = z,
					sx = 1.1,
					sy = 1.6,
					sz = 1.1,
					zone = "zone.cloister",
				})
			end
		end
	end

	-- 성문 안뜰 길 안내 불빛: 첫 등불 → 등나무 회랑 입구, 첫 등불 → 무너진 회랑 입구
	local gate = Layout.lanternById[Layout.DEFAULT_LANTERN]
	local paths = {
		{ from = { gate.x, gate.z + 4 }, to = { Layout.cloisterPassage.maxX + 1, 0 } },
		{ from = { gate.x, gate.z + 6 }, to = { 0, Layout.corridor.minZ - 1 } },
	}
	for _, path in paths do
		local dx, dz = path.to[1] - path.from[1], path.to[2] - path.from[2]
		local length = math.sqrt(dx * dx + dz * dz)
		local steps = math.floor(length / 6)
		for i = 1, steps do
			local a = i / steps
			add({
				name = "GuideLight",
				kind = "cylinder",
				material = "Neon",
				color = "guide",
				x = path.from[1] + dx * a,
				y = 0.08,
				z = path.from[2] + dz * a,
				sx = 0.15,
				sy = 1.2,
				sz = 1.2,
				roll = UP,
				zone = "zone.courtyard",
			})
		end
	end

	-- 태엽 홀 바깥 벽 위 테두리
	local ar = Layout.arena
	for i = 0, 23 do
		local angle = (i + 0.5) / 24 * math.pi * 2
		local x = ar.x + math.sin(angle) * (ar.radius + 1)
		local z = ar.z + math.cos(angle) * (ar.radius + 1)
		-- 입구(다리 쪽)는 벽이 없으니 테두리도 없다(WorldService 의 둥근 벽과 같은 규칙)
		if not (z < ar.z and math.abs(x - ar.x) < Layout.bridge.maxX + 0.5) then
			add({
				name = "ArenaTrim",
				kind = "block",
				material = "Neon",
				color = "trim",
				x = x,
				y = ar.y + 28.2,
				z = z,
				sx = 9.2,
				sy = 0.4,
				sz = 0.6,
				yaw = angle,
				zone = "zone.arena",
			})
		end
	end

	-- 등불 둘레 호박색 고리(바닥)
	for _, spot in Layout.lanterns do
		local r = WorldStyle.LANTERN.haloRadius
		add({
			name = "LanternHalo",
			kind = "cylinder",
			material = "Neon",
			color = "lanternHalo",
			x = spot.x,
			y = spot.y + 0.06,
			z = spot.z,
			sx = 0.12,
			sy = r * 2,
			sz = r * 2,
			roll = UP,
			zone = spot.zone,
		})
	end
	return out
end

return Decor
