--!strict
--[[
	짧은 성채 구간 배치(회색 상자 프로토타입). 서버 WorldService 가 이 숫자대로 맵을 만들고,
	몹·보스 위치와 바닥 높이 계산도 이 파일을 쓴다(헤드리스 테스트 가능).

	  성문 안뜰(등불) ─ 무너진 회랑(허수아비 병사·녹슨 창병) ─ 종탑 계단(불씨 나방)
	        │                         └─ 옆 통로 ─ [지름길 문: 안쪽에서만 열림]
	        └──────────── 지름길 통로 ───────────────┘
	  계단 위 층계참(녹슨 창병) ─ 태엽 문 ─ 대기실 ─ 빛의 장막 ─ 태엽 홀(보스 아레나)

	좌표: +Z 가 성채 안쪽. 바닥 높이 y. 단위 스터드.
]]

export type Box = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Spawn = { id: string, kind: string, x: number, z: number, yaw: number, bounds: Box }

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
Layout.bridge = { minX = -6, maxX = 6, minZ = 192, maxZ = 198 }

Layout.STAIR_STEPS = 20

-- 등불(체크포인트): 하나뿐
Layout.lantern = { id = "gate_lantern", x = 0, y = 0, z = -14 }
Layout.respawn = { x = 0, y = 0, z = -8 }
Layout.rankingBoard = { x = 20, y = 0, z = -24 }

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

Layout.mobs = {
	{ id = "m1", kind = "straw_soldier", x = -3, z = 52, yaw = 0, bounds = corridorRoom },
	{ id = "m2", kind = "straw_soldier", x = 4, z = 68, yaw = 0, bounds = corridorRoom },
	{ id = "m3", kind = "rust_pikeman", x = 0, z = 92, yaw = 0, bounds = corridorRoom },
	{ id = "m4", kind = "ember_moth", x = -3, z = 126, yaw = 0, bounds = stairRoom },
	{ id = "m5", kind = "ember_moth", x = 3, z = 142, yaw = 0, bounds = stairRoom },
	{ id = "m6", kind = "rust_pikeman", x = 6, z = 164, yaw = 0, bounds = landingRoom },
} :: { Spawn }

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

-- 등불 주변은 안전 지대(PvP 설계 문서와 같은 규칙: 쉬는 곳은 늘 안전)
Layout.SAFE_RADIUS = 18
function Layout.inSafeZone(x: number, z: number): boolean
	local dx, dz = x - Layout.lantern.x, z - Layout.lantern.z
	return dx * dx + dz * dz <= Layout.SAFE_RADIUS * Layout.SAFE_RADIUS
end

return Layout
