--!strict
--[[
	블록 조각 정의(오리지널 형태, 돌기 없는 매끈한 정육면체·경사 칸의 조합).

	칸(Cell)은 두 종류다.
	  - "full"  : 꽉 찬 정육면체
	  - "wedge" : 대각선으로 반 자른 경사 칸. 꽉 찬 두 면의 방향(a, b)으로 모양이 정해진다.
	              두 면은 순서가 없으므로 항상 a < b 로 정규화한다(Rotation.AXIS 번호).
	기본 방향은 "회전 없이 놓았을 때" 모양이다. 튜토리얼 레벨은 기본 방향만으로 풀린다.

	Pieces.orientations(key) 는 24회전 중 모양이 서로 다른 것만 돌려준다(정규화된 칸, 첫 칸 = 기준 칸).
]]

local Rotation = require(script.Parent.Rotation)

export type Cell = { x: number, y: number, z: number, kind: string, a: number?, b: number? }

export type PieceDef = {
	key: string,
	name: string,
	cells: { Cell },
	colorIndex: number,
	starter: boolean?,
}

export type Orientation = { rot: number, cells: { Cell }, signature: string }

local A = Rotation.AXIS

local function full(x: number, y: number, z: number): Cell
	return { x = x, y = y, z = z, kind = "full" }
end

local function wedge(x: number, y: number, z: number, faceA: number, faceB: number): Cell
	local a, b = math.min(faceA, faceB), math.max(faceA, faceB)
	return { x = x, y = y, z = z, kind = "wedge", a = a, b = b }
end

local Pieces = {}

-- 경사 칸 단축: 내려가는 방향 기준(> : +X 쪽으로 내려감 → 꽉 찬 면 -X, 바닥 -Y)
Pieces.wedge = wedge
Pieces.full = full

local defs: { PieceDef } = {
	{ key = "cube", name = "정육면체", colorIndex = 1, starter = true, cells = { full(0, 0, 0) } },
	{
		key = "bar2",
		name = "짧은 막대",
		colorIndex = 2,
		starter = true,
		cells = { full(0, 0, 0), full(1, 0, 0) },
	},
	{
		key = "bar3",
		name = "막대",
		colorIndex = 3,
		cells = { full(0, 0, 0), full(1, 0, 0), full(2, 0, 0) },
	},
	{
		key = "bar4",
		name = "긴 막대",
		colorIndex = 4,
		cells = { full(0, 0, 0), full(1, 0, 0), full(2, 0, 0), full(3, 0, 0) },
	},
	{
		key = "corner3",
		name = "꺾쇠",
		colorIndex = 5,
		cells = { full(0, 0, 0), full(1, 0, 0), full(0, 0, 1) },
	},
	{
		key = "ell4",
		name = "L자",
		colorIndex = 6,
		cells = { full(0, 0, 0), full(1, 0, 0), full(2, 0, 0), full(0, 0, 1) },
	},
	{
		key = "tee4",
		name = "T자",
		colorIndex = 7,
		cells = { full(0, 0, 0), full(1, 0, 0), full(2, 0, 0), full(1, 0, 1) },
	},
	{
		key = "zig4",
		name = "번개",
		colorIndex = 8,
		cells = { full(0, 0, 0), full(1, 0, 0), full(1, 0, 1), full(2, 0, 1) },
	},
	{
		key = "square4",
		name = "네모판",
		colorIndex = 9,
		cells = { full(0, 0, 0), full(1, 0, 0), full(0, 0, 1), full(1, 0, 1) },
	},
	{
		key = "tripod4",
		name = "세 갈래",
		colorIndex = 10,
		cells = { full(0, 0, 0), full(1, 0, 0), full(0, 1, 0), full(0, 0, 1) },
	},
	{
		key = "arch5",
		name = "아치",
		colorIndex = 11,
		cells = { full(0, 0, 0), full(2, 0, 0), full(0, 1, 0), full(1, 1, 0), full(2, 1, 0) },
	},
	{ key = "wedge1", name = "경사", colorIndex = 12, cells = { wedge(0, 0, 0, A.NY, A.NX) } },
	{
		key = "ramp2",
		name = "비탈",
		colorIndex = 13,
		cells = { full(0, 0, 0), wedge(1, 0, 0, A.NY, A.NX) },
	},
	{
		key = "roof2",
		name = "지붕마루",
		colorIndex = 14,
		cells = { wedge(0, 0, 0, A.NY, A.PX), wedge(1, 0, 0, A.NY, A.NX) },
	},
}

Pieces.list = defs
Pieces.byKey = {} :: { [string]: PieceDef }
for _, def in defs do
	Pieces.byKey[def.key] = def
end

function Pieces.cellSignature(cell: Cell): string
	if cell.kind == "wedge" then
		return ("%d,%d,%d,w%d%d"):format(cell.x, cell.y, cell.z, cell.a :: number, cell.b :: number)
	end
	return ("%d,%d,%d,f"):format(cell.x, cell.y, cell.z)
end

local function cellLess(p: Cell, q: Cell): boolean
	if p.y ~= q.y then
		return p.y < q.y
	elseif p.z ~= q.z then
		return p.z < q.z
	end
	return p.x < q.x
end

-- 최소 좌표를 0 으로 옮기고 (y, z, x) 순으로 정렬한다.
function Pieces.normalize(cells: { Cell }): { Cell }
	local minX, minY, minZ = math.huge, math.huge, math.huge
	for _, c in cells do
		minX, minY, minZ = math.min(minX, c.x), math.min(minY, c.y), math.min(minZ, c.z)
	end
	local out = {}
	for _, c in cells do
		table.insert(out, { x = c.x - minX, y = c.y - minY, z = c.z - minZ, kind = c.kind, a = c.a, b = c.b })
	end
	table.sort(out, cellLess)
	return out
end

-- 칸 목록을 회전한다(정규화 전).
function Pieces.rotateCells(cells: { Cell }, rot: number): { Cell }
	local out = {}
	for _, c in cells do
		local x, y, z = Rotation.apply(rot, c.x, c.y, c.z)
		if c.kind == "wedge" then
			local fa = Rotation.applyAxis(rot, c.a :: number)
			local fb = Rotation.applyAxis(rot, c.b :: number)
			table.insert(out, wedge(x, y, z, fa, fb))
		else
			table.insert(out, full(x, y, z))
		end
	end
	return out
end

function Pieces.signature(cells: { Cell }): string
	local parts = {}
	for _, c in cells do
		table.insert(parts, Pieces.cellSignature(c))
	end
	return table.concat(parts, ";")
end

-- 회전 rot 을 적용해 정규화한 칸(첫 칸 = 기준 칸)
function Pieces.oriented(key: string, rot: number): { Cell }
	local def = Pieces.byKey[key]
	assert(def, "unknown piece " .. tostring(key))
	return Pieces.normalize(Pieces.rotateCells(def.cells, rot))
end

local orientationCache: { [string]: { Orientation } } = {}

function Pieces.orientations(key: string): { Orientation }
	local cached = orientationCache[key]
	if cached then
		return cached
	end
	local seen: { [string]: boolean } = {}
	local list: { Orientation } = {}
	for rot = 1, Rotation.COUNT do
		local cells = Pieces.oriented(key, rot)
		local sig = Pieces.signature(cells)
		if not seen[sig] then
			seen[sig] = true
			table.insert(list, { rot = rot, cells = cells, signature = sig })
		end
	end
	orientationCache[key] = list
	return list
end

-- 같은 모양이 되는 회전들을 대표 회전 번호로 묶는다(rot → 대표 rot)
function Pieces.canonicalRotation(key: string, rot: number): number
	local sig = Pieces.signature(Pieces.oriented(key, rot))
	for _, o in Pieces.orientations(key) do
		if o.signature == sig then
			return o.rot
		end
	end
	return rot
end

function Pieces.size(key: string): number
	return #Pieces.byKey[key].cells
end

return Pieces
