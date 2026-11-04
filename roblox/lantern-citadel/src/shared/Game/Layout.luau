--!strict
--[[
	짧은 성채 구간 배치(회색 상자 프로토타입). 서버 WorldService 가 이 숫자대로 맵을 만들고,
	몹·보스 위치와 바닥 높이 계산도 이 파일을 쓴다(헤드리스 테스트 가능).

	  성문 안뜰(등불) ─ 무너진 회랑(허수아비 병사·녹슨 창병) ─ 종탑 계단(불씨 나방)
	        │                         └─ 옆 통로 ─ [지름길 문: 안쪽에서만 열림]
	        └──────────── 지름길 통로 ───────────────┘
	  계단 위 층계참(녹슨 창병) ─ 태엽 문 ─ 대기실(등불) ─ 빛의 장막 ─ 태엽 홀(보스 아레나)
	  (폴리싱 Phase 4) 안뜰 서쪽 ─ 등나무 회랑(등불 · 잡몹 2 · 중간 보스 풍향계 기사)

	좌표: +Z 가 성채 안쪽. 바닥 높이 y. 단위 스터드.
]]

export type Box = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Spawn = { id: string, kind: string, x: number, z: number, yaw: number, bounds: Box }
export type Point = { x: number, y: number, z: number }
export type LanternSpot = {
	id: string,
	x: number,
	y: number,
	z: number,
	respawn: Point, -- 쓰러지거나 다시 접속하면 깨어나는 자리
	zone: string, -- 화면에 보일 구역 이름 키(zone.*)
	order: number, -- 진행 순서(등불 메뉴 정렬·분석 이벤트)
}

local STAIRS_START_Z = 112
local STAIRS_END_Z = 152
local UPPER_Y = 24

local Layout = {}

Layout.UPPER_Y = UPPER_Y
Layout.WALL_HEIGHT = 22

Layout.courtyard = { minX = -32, maxX = 32, minZ = -32, maxZ = 32 }
Layout.corridor = { minX = -9, maxX = 9, minZ = 32, maxZ = STAIRS_START_Z }
Layout.crossPassage = { minX = 9, maxX = 20, minZ = 102, maxZ = STAIRS_START_Z }
Layout.shortcut = { minX = 20, maxX = 30, minZ = 32, maxZ = STAIRS_START_Z }
Layout.stairs = { minX = -8, maxX = 8, minZ = STAIRS_START_Z, maxZ = STAIRS_END_Z }
Layout.landing = { minX = -14, maxX = 14, minZ = STAIRS_END_Z, maxZ = 172 }
Layout.antechamber = { minX = -12, maxX = 12, minZ = 172, maxZ = 192 }
-- 등나무 회랑(안뜰 서쪽 문으로 들어감)
Layout.cloisterPassage = { minX = -40, maxX = -32, minZ = -5, maxZ = 5 }
Layout.cloister = { minX = -96, maxX = -40, minZ = -24, maxZ = 24 }
Layout.bridge = { minX = -6, maxX = 6, minZ = 192, maxZ = 198 }

Layout.STAIR_STEPS = 20

-- 등불(체크포인트). 쉰 등불이 그 슬롯의 "마지막 등불"이 되고, 쓰러지거나 다시 접속하면 거기서 깨어난다.
Layout.lanterns = {
	{
		id = "gate_lantern",
		x = 0,
		y = 0,
		z = -14,
		respawn = { x = 0, y = 0, z = -8 },
		zone = "zone.courtyard",
		order = 1,
	},
	{
		id = "cloister_lantern",
		x = -48,
		y = 0,
		z = -16,
		respawn = { x = -48, y = 0, z = -10 },
		zone = "zone.cloister",
		order = 2,
	},
	{
		id = "ante_lantern",
		x = -6,
		y = UPPER_Y,
		z = 186,
		respawn = { x = -2, y = UPPER_Y, z = 188 },
		zone = "zone.antechamber",
		order = 3,
	},
} :: { LanternSpot }
Layout.DEFAULT_LANTERN = "gate_lantern"
Layout.LANTERN_REACH = 16 -- 등불 메뉴·협동 표식을 쓸 수 있는 거리

local lanternById: { [string]: LanternSpot } = {}
for _, spot in Layout.lanterns do
	lanternById[spot.id] = spot
end
Layout.lanternById = lanternById

-- 첫 등불(성문 안뜰). 예전 코드·문서와 같은 이름으로도 쓴다.
Layout.lantern = lanternById[Layout.DEFAULT_LANTERN]
Layout.respawn = Layout.lantern.respawn
Layout.rankingBoard = { x = 20, y = 0, z = -24 }

-- PvP 동의 구역(결투장): 안뜰 동쪽의 둥근 자리. 등불 안전 지대와 겹치지 않는다(테스트가 검사).
Layout.duelRing = { x = 18, y = 0, z = 16, radius = 9 }

-- 문
Layout.clockDoor = { x = 0, y = UPPER_Y, z = 172, width = 12, height = 16 }
-- 지름길 문: 북쪽(z 가 큰 쪽)에서만 열 수 있다.
Layout.shortcutGate = { x = 25, y = 0, z = 98, width = 10, height = 14, openSideMinZ = 98 }

-- 보스 아레나
Layout.arena = { x = 0, y = UPPER_Y, z = 234, radius = 36 }
Layout.fogGate = { x = 0, y = UPPER_Y, z = 197, width = 12, height = 16 }
Layout.arenaExit = { x = 0, y = UPPER_Y, z = 201 }
Layout.antechamberReturn = { x = 0, y = UPPER_Y, z = 186 }
Layout.arenaEntry = { x = 0, y = UPPER_Y, z = 206 }
Layout.bossHome = { x = 0, z = 246, yaw = 0 }

local corridorRoom: Box = { minX = -8, maxX = 8, minZ = 34, maxZ = 110 }
local stairRoom: Box = { minX = -7, maxX = 7, minZ = 113, maxZ = 168 }
local landingRoom: Box = { minX = -13, maxX = 13, minZ = 153, maxZ = 171 }
local cloisterFront: Box = { minX = -76, maxX = -52, minZ = -22, maxZ = 22 }
local cloisterGarden: Box = { minX = -94, maxX = -60, minZ = -22, maxZ = 22 }

Layout.mobs = {
	{ id = "m1", kind = "straw_soldier", x = -3, z = 52, yaw = 0, bounds = corridorRoom },
	{ id = "m2", kind = "straw_soldier", x = 4, z = 68, yaw = 0, bounds = corridorRoom },
	{ id = "m3", kind = "rust_pikeman", x = 0, z = 92, yaw = 0, bounds = corridorRoom },
	{ id = "m4", kind = "ember_moth", x = -3, z = 126, yaw = 0, bounds = stairRoom },
	{ id = "m5", kind = "ember_moth", x = 3, z = 142, yaw = 0, bounds = stairRoom },
	{ id = "m6", kind = "rust_pikeman", x = 6, z = 164, yaw = 0, bounds = landingRoom },
	{ id = "m7", kind = "straw_soldier", x = -64, z = 12, yaw = math.pi / 2, bounds = cloisterFront },
	{ id = "m8", kind = "rust_pikeman", x = -64, z = -12, yaw = math.pi / 2, bounds = cloisterFront },
	-- 반복 등장 중간 보스: 등불에서 쉴 때마다 다시 나타난다
	{ id = "mb1", kind = "weathervane_knight", x = -84, z = 0, yaw = math.pi / 2, bounds = cloisterGarden },
} :: { Spawn }

-- 처음 플레이할 때 지나가는 순서(구역 이름·분석 이벤트·진행 시뮬레이션이 같이 쓴다)
-- branch: 옆길(등나무 회랑). 그 뒤 구간에서 쓰러져 옆길 등불에서 깨어나면 옆길을 다시 지나지 않는다.
export type RouteStep = { kind: string, id: string, zone: string?, x: number?, z: number?, branch: string? }
Layout.route = {
	{ kind = "lantern", id = "gate_lantern" },
	{ kind = "lantern", id = "cloister_lantern", branch = "cloister" },
	{ kind = "mob", id = "m7", zone = "zone.cloister", branch = "cloister" },
	{ kind = "mob", id = "m8", zone = "zone.cloister", branch = "cloister" },
	{ kind = "mob", id = "mb1", zone = "zone.cloister", branch = "cloister" },
	{ kind = "mob", id = "m1", zone = "zone.corridor" },
	{ kind = "mob", id = "m2", zone = "zone.corridor" },
	{ kind = "mob", id = "m3", zone = "zone.corridor" },
	{ kind = "mob", id = "m4", zone = "zone.stairs" },
	{ kind = "mob", id = "m5", zone = "zone.stairs" },
	{ kind = "mob", id = "m6", zone = "zone.landing" },
	{ kind = "door", id = "clock_door", zone = "zone.landing", x = 0, z = 172 },
	{ kind = "lantern", id = "ante_lantern" },
	{ kind = "boss", id = "boss", zone = "zone.arena" },
} :: { RouteStep }

function Layout.inBox(box: Box, x: number, z: number): boolean
	return x >= box.minX and x <= box.maxX and z >= box.minZ and z <= box.maxZ
end

-- 계단 칸 하나의 높이·깊이
function Layout.stepSize(): (number, number)
	return UPPER_Y / Layout.STAIR_STEPS, (STAIRS_END_Z - STAIRS_START_Z) / Layout.STAIR_STEPS
end

-- (x, z) 의 바닥 높이. 계단은 칸 단위, 계단 위쪽은 UPPER_Y.
function Layout.floorY(_x: number, z: number): number
	if z < STAIRS_START_Z then
		return 0
	elseif z >= STAIRS_END_Z then
		return UPPER_Y
	end
	local rise, run = Layout.stepSize()
	local index = math.floor((z - STAIRS_START_Z) / run) + 1
	return math.min(UPPER_Y, index * rise)
end

function Layout.inArena(x: number, z: number): boolean
	local dx, dz = x - Layout.arena.x, z - Layout.arena.z
	return dx * dx + dz * dz <= Layout.arena.radius * Layout.arena.radius
end

-- 모든 등불 주변은 안전 지대(PvP 설계 문서와 같은 규칙: 쉬는 곳은 늘 안전)
Layout.SAFE_RADIUS = 18
function Layout.inSafeZone(x: number, z: number): boolean
	for _, spot in Layout.lanterns do
		local dx, dz = x - spot.x, z - spot.z
		if dx * dx + dz * dz <= Layout.SAFE_RADIUS * Layout.SAFE_RADIUS then
			return true
		end
	end
	return false
end

function Layout.inDuelRing(x: number, z: number): boolean
	local ring = Layout.duelRing
	local dx, dz = x - ring.x, z - ring.z
	return dx * dx + dz * dz <= ring.radius * ring.radius
end

-- (x, y, z) 가까이에 있는 등불(LANTERN_REACH 안, 높이 차 10 미만). 없으면 nil
function Layout.nearestLantern(x: number, y: number, z: number, reach: number?): LanternSpot?
	local limit = reach or Layout.LANTERN_REACH
	local best: LanternSpot? = nil
	local bestDist = limit * limit
	for _, spot in Layout.lanterns do
		local dx, dz = x - spot.x, z - spot.z
		local d = dx * dx + dz * dz
		if d <= bestDist and math.abs(y - spot.y) < 10 then
			best, bestDist = spot, d
		end
	end
	return best
end

-- 슬롯의 마지막 등불 id → 깨어날 자리(모르는 id 면 첫 등불)
-- 위치 → 구역 키(zone.*). 등불의 응원(같은 구역에서 몇 번 잠들었나)에 쓴다(품질 Phase 4).
function Layout.zoneAt(x: number, z: number): string
	if Layout.inArena(x, z) then
		return "zone.arena"
	elseif Layout.inBox(Layout.cloister, x, z) or Layout.inBox(Layout.cloisterPassage, x, z) then
		return "zone.cloister"
	elseif Layout.inBox(Layout.antechamber, x, z) or Layout.inBox(Layout.bridge, x, z) then
		return "zone.antechamber"
	elseif Layout.inBox(Layout.landing, x, z) then
		return "zone.landing"
	elseif Layout.inBox(Layout.stairs, x, z) then
		return "zone.stairs"
	elseif
		Layout.inBox(Layout.corridor, x, z)
		or Layout.inBox(Layout.crossPassage, x, z)
		or Layout.inBox(Layout.shortcut, x, z)
	then
		return "zone.corridor"
	end
	return "zone.courtyard"
end

function Layout.respawnFor(lanternId: string?): Point
	local spot = if lanternId then lanternById[lanternId] else nil
	return (spot or Layout.lantern).respawn
end

return Layout
