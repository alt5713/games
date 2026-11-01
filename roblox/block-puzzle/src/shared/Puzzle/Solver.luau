--!strict
--[[
	정확 덮기(exact cover) 솔버: 24방향 회전 × 평행이동 백트래킹.

	목표 실루엣의 모든 칸을 지급 조각으로 한 번씩, 칸 종류(꽉 참/경사 방향)까지 맞게 덮는다.
	지급 조각을 다 쓸 필요는 없다(함정 조각은 남겨도 됨).

	탐색(DLX 의 "가장 후보가 적은 열 먼저" 규칙을 배열로 구현):
	  1. 조각 × 서로 다른 방향 × 평행이동 중 실루엣 안에 딱 맞는 배치를 모두 미리 만든다.
	     (방향마다 첫 칸을 실루엣 칸 위에 놓는 방식이라 같은 배치가 두 번 나오지 않는다.)
	  2. 덮이지 않은 칸 중 "지금 가능한 배치"가 가장 적은 칸을 고르고 그 배치들을 차례로 시도한다.
	     가능한 배치가 0 인 칸이 생기면 즉시 되돌아간다.
	  3. minimize=true 면 해답을 찾은 뒤에도 계속 찾으며, "쓴 조각 + 남은 칸 / 가장 큰 남은 조각"
	     하한으로 가지치기해 최소 조각 수 해답을 돌려준다.
	maxNodes 를 넘으면 탐색을 멈추고 exhausted=true 를 돌려준다(서버 힌트가 멈추지 않게).
]]

local Pieces = require(script.Parent.Pieces)
local Shape = require(script.Parent.Shape)

export type Placement = { piece: string, rot: number, x: number, y: number, z: number }

export type Options = {
	minimize: boolean?,
	identityOnly: boolean?,
	fixed: { Placement }?,
	maxNodes: number?,
}

export type Result = {
	solved: boolean,
	pieces: number,
	placements: { Placement },
	nodes: number,
	exhausted: boolean,
	optimal: boolean,
}

type Candidate = {
	piece: number,
	rot: number,
	x: number,
	y: number,
	z: number,
	cells: { number },
	size: number,
}

local Solver = {}

Solver.DEFAULT_MAX_NODES = 3000000

-- 배치가 차지하는 칸(세계 좌표)
function Solver.placementCells(placement: Placement): { Pieces.Cell }
	local out = {}
	for _, c in Pieces.oriented(placement.piece, placement.rot) do
		table.insert(out, {
			x = c.x + placement.x,
			y = c.y + placement.y,
			z = c.z + placement.z,
			kind = c.kind,
			a = c.a,
			b = c.b,
		})
	end
	return out
end

function Solver.solve(target: Shape.Target, inventory: { [string]: number }, options: Options?): Result
	local opts: Options = options or {}
	local minimize = opts.minimize ~= false
	local maxNodes = opts.maxNodes or Solver.DEFAULT_MAX_NODES

	-- 칸 번호
	local cellIndex: { [number]: number } = {}
	local cellList = target.cells
	for i, c in cellList do
		cellIndex[Shape.key(c.x, c.y, c.z)] = i
	end
	local n = #cellList
	local covered: { boolean } = table.create(n, false)
	local uncovered = n

	local result: Result = {
		solved = false,
		pieces = 0,
		placements = {},
		nodes = 0,
		exhausted = false,
		optimal = false,
	}

	-- 고정 배치(힌트: 이미 맞게 놓인 조각)
	local fixed: { Placement } = opts.fixed or {}
	for _, placement in fixed do
		for _, c in Solver.placementCells(placement) do
			local idx = cellIndex[Shape.key(c.x, c.y, c.z)]
			if idx == nil or covered[idx] or not Shape.sameKind(c, cellList[idx]) then
				return result
			end
			covered[idx] = true
			uncovered -= 1
		end
	end

	-- 조각 종류
	local pieceKeys: { string } = {}
	local remaining: { number } = {}
	local pieceSize: { number } = {}
	for _, def in Pieces.list do
		local count = inventory[def.key] or 0
		if count > 0 then
			table.insert(pieceKeys, def.key)
			table.insert(remaining, count)
			table.insert(pieceSize, #def.cells)
		end
	end

	-- 후보 배치 생성
	local candidates: { Candidate } = {}
	local cellCands: { { number } } = {}
	for i = 1, n do
		cellCands[i] = {}
	end
	for p, key in pieceKeys do
		local orientations
		if opts.identityOnly then
			orientations = { { rot = 1, cells = Pieces.oriented(key, 1) } }
		else
			orientations = Pieces.orientations(key)
		end
		for _, orientation in orientations do
			local first = orientation.cells[1]
			for _, anchor in cellList do
				local ox, oy, oz = anchor.x - first.x, anchor.y - first.y, anchor.z - first.z
				local idxs = {}
				local ok = true
				for _, c in orientation.cells do
					local idx = cellIndex[Shape.key(c.x + ox, c.y + oy, c.z + oz)]
					if idx == nil or covered[idx] then
						ok = false
						break
					end
					local tc = cellList[idx]
					if c.kind ~= tc.kind or (c.kind == "wedge" and (c.a ~= tc.a or c.b ~= tc.b)) then
						ok = false
						break
					end
					table.insert(idxs, idx)
				end
				if ok then
					table.insert(candidates, {
						piece = p,
						rot = orientation.rot,
						x = ox,
						y = oy,
						z = oz,
						cells = idxs,
						size = #idxs,
					})
					local id = #candidates
					for _, idx in idxs do
						table.insert(cellCands[idx], id)
					end
				end
			end
		end
	end
	-- 큰 조각부터 시도(최소 해를 빨리 찾아 가지치기를 강하게)
	for i = 1, n do
		table.sort(cellCands[i], function(a, b)
			local ca, cb = candidates[a], candidates[b]
			if ca.size ~= cb.size then
				return ca.size > cb.size
			end
			return a < b
		end)
	end

	local stack: { number } = {}
	local best: { number }? = nil
	local bestCount = math.huge
	local nodes = 0
	local stop = false

	local function maxRemainingSize(): number
		local m = 0
		for p, count in remaining do
			if count > 0 and pieceSize[p] > m then
				m = pieceSize[p]
			end
		end
		return m
	end

	local function valid(cand: Candidate): boolean
		if remaining[cand.piece] <= 0 then
			return false
		end
		for _, idx in cand.cells do
			if covered[idx] then
				return false
			end
		end
		return true
	end

	local function search()
		if stop then
			return
		end
		nodes += 1
		if nodes > maxNodes then
			stop = true
			result.exhausted = true
			return
		end
		if uncovered == 0 then
			if #stack < bestCount then
				bestCount = #stack
				best = table.clone(stack)
			end
			if not minimize then
				stop = true
			end
			return
		end
		if best ~= nil then
			local m = maxRemainingSize()
			if m == 0 or #stack + math.ceil(uncovered / m) >= bestCount then
				return
			end
		end

		-- 가능한 배치가 가장 적은 칸 고르기
		local chosen = 0
		local chosenCount = math.huge
		for i = 1, n do
			if not covered[i] then
				local count = 0
				for _, id in cellCands[i] do
					if valid(candidates[id]) then
						count += 1
						if count >= chosenCount then
							break
						end
					end
				end
				if count < chosenCount then
					chosenCount = count
					chosen = i
					if count == 0 then
						return
					end
				end
			end
		end

		for _, id in cellCands[chosen] do
			local cand = candidates[id]
			if valid(cand) then
				for _, idx in cand.cells do
					covered[idx] = true
				end
				uncovered -= cand.size
				remaining[cand.piece] -= 1
				table.insert(stack, id)

				search()

				table.remove(stack)
				remaining[cand.piece] += 1
				uncovered += cand.size
				for _, idx in cand.cells do
					covered[idx] = false
				end
				if stop then
					return
				end
			end
		end
	end

	if uncovered == 0 then
		result.solved = true
		result.optimal = true
		return result
	end

	search()

	result.nodes = nodes
	if best then
		result.solved = true
		result.pieces = #best
		for _, id in best do
			local cand = candidates[id]
			table.insert(result.placements, {
				piece = pieceKeys[cand.piece],
				rot = cand.rot,
				x = cand.x,
				y = cand.y,
				z = cand.z,
			})
		end
	end
	result.optimal = result.solved and minimize and not result.exhausted
	return result
end

return Solver
