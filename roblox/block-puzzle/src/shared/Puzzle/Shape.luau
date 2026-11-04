--!strict
--[[
	목표 실루엣(복셀) 표현과 글자 그림 파서.

	레벨 데이터의 layers 는 아래층(y=0)부터 위로 쌓은 글자 그림이다.
	한 층은 문자열 배열이고, 줄 번호가 z(0부터), 글자 위치가 x(0부터)다.
	  .  빈칸
	  #  꽉 찬 칸
	  >  +X 쪽으로 내려가는 경사 칸(꽉 찬 면: 바닥, -X)
	  <  -X 쪽으로 내려가는 경사 칸(꽉 찬 면: 바닥, +X)
	  v  +Z 쪽으로 내려가는 경사 칸(꽉 찬 면: 바닥, -Z)
	  ^  -Z 쪽으로 내려가는 경사 칸(꽉 찬 면: 바닥, +Z)
]]

local Pieces = require(script.Parent.Pieces)
local Rotation = require(script.Parent.Rotation)

export type Cell = Pieces.Cell

export type Target = {
	cells: { Cell },
	byKey: { [number]: Cell },
	count: number,
	size: { x: number, y: number, z: number },
}

local Shape = {}

local A = Rotation.AXIS

Shape.WEDGE_CHARS = table.freeze({
	[">"] = { A.NY, A.NX },
	["<"] = { A.NY, A.PX },
	["v"] = { A.NY, A.NZ },
	["^"] = { A.NY, A.PZ },
})

-- 좌표 범위 -32..31 (축마다 6비트)
function Shape.key(x: number, y: number, z: number): number
	return (x + 32) * 4096 + (y + 32) * 64 + (z + 32)
end

function Shape.unkey(key: number): (number, number, number)
	local x = key // 4096 - 32
	local y = (key // 64) % 64 - 32
	local z = key % 64 - 32
	return x, y, z
end

function Shape.sameKind(p: Cell, q: Cell): boolean
	if p.kind ~= q.kind then
		return false
	end
	if p.kind == "wedge" then
		return p.a == q.a and p.b == q.b
	end
	return true
end

function Shape.fromCells(cells: { Cell }): Target
	local byKey: { [number]: Cell } = {}
	local list: { Cell } = {}
	local sx, sy, sz = 0, 0, 0
	for _, c in cells do
		local key = Shape.key(c.x, c.y, c.z)
		assert(byKey[key] == nil, "duplicate target cell")
		local copy = { x = c.x, y = c.y, z = c.z, kind = c.kind, a = c.a, b = c.b }
		byKey[key] = copy
		table.insert(list, copy)
		sx, sy, sz = math.max(sx, c.x + 1), math.max(sy, c.y + 1), math.max(sz, c.z + 1)
	end
	return { cells = list, byKey = byKey, count = #list, size = { x = sx, y = sy, z = sz } }
end

function Shape.parse(layers: { { string } }): Target
	local cells: { Cell } = {}
	for y, layer in layers do
		for z, row in layer do
			for x = 1, #row do
				local ch = row:sub(x, x)
				if ch == "#" then
					table.insert(cells, Pieces.full(x - 1, y - 1, z - 1))
				elseif Shape.WEDGE_CHARS[ch] then
					local faces = Shape.WEDGE_CHARS[ch]
					table.insert(cells, Pieces.wedge(x - 1, y - 1, z - 1, faces[1], faces[2]))
				elseif ch ~= "." and ch ~= " " then
					error(("bad silhouette char '%s'"):format(ch))
				end
			end
		end
	end
	return Shape.fromCells(cells)
end

return Shape
