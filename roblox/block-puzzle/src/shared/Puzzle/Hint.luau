--!strict
--[[
	힌트: 솔버 해답에서 조각 하나의 자리를 알려 준다.

	1. 실루엣 밖으로 나가거나 종류가 안 맞는 조각이 있으면 → 그 조각을 빼라고 알려 준다.
	2. 지금 맞게 놓인 조각을 그대로 두고 남은 조각으로 풀리면 → 그 해답의 조각 하나(가장 낮은 것).
	3. 지금 배치로는 막혔으면(맞는 자리처럼 보이지만 해답이 없음) → 기준 해답에 없는 조각을 빼라고 알려 준다.
	솔버 노드 상한을 둬서 서버가 오래 멈추지 않는다.
]]

local Board = require(script.Parent.Board)
local Solver = require(script.Parent.Solver)

export type HintResult = {
	kind: string, -- "place" | "remove"
	placement: Solver.Placement?,
	removeId: number?,
}

local Hint = {}

Hint.MAX_NODES = 200000

local function lowest(placements: { Solver.Placement }): Solver.Placement?
	local best: Solver.Placement? = nil
	local bestScore = math.huge
	for _, p in placements do
		local score = p.y * 10000 + p.z * 100 + p.x
		if score < bestScore then
			bestScore = score
			best = p
		end
	end
	return best
end

-- reference: 레벨의 기준 해답(처음부터 푼 해답). 없으면 여기서 푼다.
function Hint.next(board: Board.Board, reference: { Solver.Placement }?): HintResult?
	local target = board.target
	if target == nil or Board.isComplete(board) then
		return nil
	end
	local good, bad = Board.split(board)
	if #bad > 0 then
		return { kind = "remove", removeId = bad[#bad].id }
	end

	local fixed = {}
	for _, placed in good do
		table.insert(
			fixed,
			{ piece = placed.piece, rot = placed.rot, x = placed.x, y = placed.y, z = placed.z }
		)
	end
	local result =
		Solver.solve(target, board.inventory, { minimize = false, fixed = fixed, maxNodes = Hint.MAX_NODES })
	if result.solved then
		local pick = lowest(result.placements)
		if pick then
			return { kind = "place", placement = pick }
		end
	end

	-- 막힘: 기준 해답과 다른 조각을 빼라고 한다.
	local solution = reference
	if solution == nil then
		local inventory = table.clone(board.inventory)
		for _, placed in good do
			inventory[placed.piece] = (inventory[placed.piece] or 0) + 1
		end
		local fresh = Solver.solve(target, inventory, { minimize = false, maxNodes = Hint.MAX_NODES })
		if not fresh.solved then
			return nil
		end
		solution = fresh.placements
	end
	for _, placed in good do
		local inSolution = false
		for _, p in solution :: { Solver.Placement } do
			if p.piece == placed.piece and Board.sameCells(Solver.placementCells(p), placed.cells) then
				inSolution = true
				break
			end
		end
		if not inSolution then
			return { kind = "remove", removeId = placed.id }
		end
	end
	-- 놓인 조각이 모두 기준 해답 안에 있다(탐색 상한에 걸린 경우): 기준 해답의 다음 조각.
	local missing = {}
	for _, p in solution :: { Solver.Placement } do
		local placedAlready = false
		for _, placed in good do
			if p.piece == placed.piece and Board.sameCells(Solver.placementCells(p), placed.cells) then
				placedAlready = true
				break
			end
		end
		if not placedAlready then
			table.insert(missing, p)
		end
	end
	local pick = lowest(missing)
	if pick then
		return { kind = "place", placement = pick }
	end
	return nil
end

return Hint
