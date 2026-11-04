--!strict
--[[
	작업대 상태(퍼즐·자유 모드 공용). 서버가 진짜 상태를 갖고, 클라이언트는 같은 모듈로 미리보기만 검사한다.

	- 퍼즐 판: 목표 실루엣 + 남은 지급 조각. 실루엣 주변 여유 칸(MARGIN)까지 놓을 수 있다.
	- 자유 판: 실루엣 없음. 크기·허용 조각·최대 조각 수만 있다.
	- 놓기/빼기마다 moves 가 1 늘어난다(이동 수 별점 기준).
	- 완성 = 실루엣 칸이 전부, 같은 종류(꽉 참/경사 방향)로 채워지고 실루엣 밖 칸이 없다.
]]

local Pieces = require(script.Parent.Pieces)
local Rotation = require(script.Parent.Rotation)
local Shape = require(script.Parent.Shape)

export type Cell = Pieces.Cell

export type Placed = {
	id: number,
	piece: string,
	rot: number,
	x: number,
	y: number,
	z: number,
	cells: { Cell },
	keys: { number },
}

export type Bounds = { minX: number, minY: number, minZ: number, maxX: number, maxY: number, maxZ: number }

export type Board = {
	target: Shape.Target?,
	bounds: Bounds,
	inventory: { [string]: number },
	unlimited: boolean,
	allowed: { [string]: boolean }?,
	maxPieces: number,
	placements: { [number]: Placed },
	order: { number },
	occupied: { [number]: number },
	nextId: number,
	moves: number,
	placedCount: number,
}

export type PlacementData = { piece: string, rot: number, x: number, y: number, z: number }

local Board = {}

Board.MARGIN = 2
Board.MAX_COORD = 30

function Board.newPuzzle(target: Shape.Target, inventory: { [string]: number }): Board
	local m = Board.MARGIN
	return {
		target = target,
		bounds = {
			minX = -m,
			minY = 0,
			minZ = -m,
			maxX = target.size.x - 1 + m,
			maxY = target.size.y,
			maxZ = target.size.z - 1 + m,
		},
		inventory = table.clone(inventory),
		unlimited = false,
		allowed = nil,
		maxPieces = 200,
		placements = {},
		order = {},
		occupied = {},
		nextId = 1,
		moves = 0,
		placedCount = 0,
	}
end

function Board.newSandbox(
	size: { x: number, y: number, z: number },
	allowed: { [string]: boolean },
	maxPieces: number
): Board
	return {
		target = nil,
		bounds = { minX = 0, minY = 0, minZ = 0, maxX = size.x - 1, maxY = size.y - 1, maxZ = size.z - 1 },
		inventory = {},
		unlimited = true,
		allowed = allowed,
		maxPieces = maxPieces,
		placements = {},
		order = {},
		occupied = {},
		nextId = 1,
		moves = 0,
		placedCount = 0,
	}
end

function Board.inBounds(board: Board, x: number, y: number, z: number): boolean
	local b = board.bounds
	return x >= b.minX and x <= b.maxX and y >= b.minY and y <= b.maxY and z >= b.minZ and z <= b.maxZ
end

-- 반환: 가능 여부, 실패 사유, 칸 목록
function Board.check(
	board: Board,
	piece: string,
	rot: number,
	x: number,
	y: number,
	z: number
): (boolean, string?, { Cell }?)
	if Pieces.byKey[piece] == nil then
		return false, "unknown_piece", nil
	end
	if not Rotation.isValid(rot) then
		return false, "bad_rotation", nil
	end
	for _, v in { x, y, z } do
		if v % 1 ~= 0 or math.abs(v) > Board.MAX_COORD then
			return false, "out_of_bounds", nil
		end
	end
	if board.unlimited then
		if board.allowed and not board.allowed[piece] then
			return false, "locked_piece", nil
		end
		if board.placedCount >= board.maxPieces then
			return false, "too_many", nil
		end
	elseif (board.inventory[piece] or 0) <= 0 then
		return false, "no_piece", nil
	end
	local cells = {}
	for _, c in Pieces.oriented(piece, rot) do
		local cx, cy, cz = c.x + x, c.y + y, c.z + z
		if not Board.inBounds(board, cx, cy, cz) then
			return false, "out_of_bounds", nil
		end
		if board.occupied[Shape.key(cx, cy, cz)] ~= nil then
			return false, "overlap", nil
		end
		table.insert(cells, { x = cx, y = cy, z = cz, kind = c.kind, a = c.a, b = c.b })
	end
	return true, nil, cells
end

-- 반환: 성공 여부, 배치 id 또는 실패 사유
function Board.place(
	board: Board,
	piece: string,
	rot: number,
	x: number,
	y: number,
	z: number
): (boolean, any)
	local ok, reason, cells = Board.check(board, piece, rot, x, y, z)
	if not ok or cells == nil then
		return false, reason
	end
	local id = board.nextId
	board.nextId += 1
	local keys = {}
	for _, c in cells do
		local key = Shape.key(c.x, c.y, c.z)
		board.occupied[key] = id
		table.insert(keys, key)
	end
	board.placements[id] =
		{ id = id, piece = piece, rot = rot, x = x, y = y, z = z, cells = cells, keys = keys }
	table.insert(board.order, id)
	if not board.unlimited then
		board.inventory[piece] -= 1
	end
	board.placedCount += 1
	board.moves += 1
	return true, id
end

function Board.remove(board: Board, id: number): boolean
	local placed = board.placements[id]
	if placed == nil then
		return false
	end
	for _, key in placed.keys do
		board.occupied[key] = nil
	end
	board.placements[id] = nil
	local index = table.find(board.order, id)
	if index then
		table.remove(board.order, index)
	end
	if not board.unlimited then
		board.inventory[placed.piece] = (board.inventory[placed.piece] or 0) + 1
	end
	board.placedCount -= 1
	board.moves += 1
	return true
end

function Board.undo(board: Board): boolean
	local last = board.order[#board.order]
	if last == nil then
		return false
	end
	return Board.remove(board, last)
end

function Board.clear(board: Board)
	for _, id in table.clone(board.order) do
		Board.remove(board, id)
	end
end

function Board.pieceAt(board: Board, x: number, y: number, z: number): number?
	return board.occupied[Shape.key(x, y, z)]
end

-- 배치가 실루엣 안에 종류까지 맞게 들어갔는지
function Board.fitsTarget(board: Board, placed: Placed): boolean
	local target = board.target
	if target == nil then
		return false
	end
	for i, c in placed.cells do
		local t = target.byKey[placed.keys[i]]
		if t == nil or not Shape.sameKind(c, t) then
			return false
		end
	end
	return true
end

function Board.isComplete(board: Board): boolean
	local target = board.target
	if target == nil then
		return false
	end
	local filled = 0
	for _, placed in board.placements do
		if not Board.fitsTarget(board, placed) then
			return false
		end
		filled += #placed.cells
	end
	return filled == target.count
end

function Board.filledCount(board: Board): number
	local filled = 0
	for _, placed in board.placements do
		if Board.fitsTarget(board, placed) then
			filled += #placed.cells
		end
	end
	return filled
end

function Board.split(board: Board): ({ Placed }, { Placed })
	local good, bad = {}, {}
	for _, id in board.order do
		local placed = board.placements[id]
		table.insert(if Board.fitsTarget(board, placed) then good else bad, placed)
	end
	return good, bad
end

function Board.serialize(board: Board): { PlacementData }
	local out = {}
	for _, id in board.order do
		local p = board.placements[id]
		table.insert(out, { piece = p.piece, rot = p.rot, x = p.x, y = p.y, z = p.z })
	end
	return out
end

-- 저장된 자유 작품을 다시 놓는다(잘못된 항목은 건너뜀). 반환: 놓은 개수
function Board.load(board: Board, data: { PlacementData }): number
	local count = 0
	for _, item in data do
		if type(item) == "table" then
			local ok = Board.place(board, item.piece, item.rot, item.x, item.y, item.z)
			if ok then
				count += 1
			end
		end
	end
	board.moves = 0
	return count
end

-- 같은 칸·같은 모양을 차지하는지(회전 번호가 달라도 모양이 같으면 같은 배치)
function Board.sameCells(cellsA: { Cell }, cellsB: { Cell }): boolean
	if #cellsA ~= #cellsB then
		return false
	end
	local function sig(cells: { Cell }): string
		local parts = {}
		for _, c in cells do
			table.insert(parts, Pieces.cellSignature(c))
		end
		table.sort(parts)
		return table.concat(parts, ";")
	end
	return sig(cellsA) == sig(cellsB)
end

return Board
