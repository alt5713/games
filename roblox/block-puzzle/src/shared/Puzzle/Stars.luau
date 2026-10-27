--!strict
--[[
	별점 계산. 완성하면 기본 1개.
	  +1  조각 수 ≤ 3별 기준 조각 수(= 솔버 최소)
	  +1  이동 수 ≤ 기준 그리고 시간 ≤ 기준
	힌트를 한 번이라도 쓰면 최대 2개(유료 힌트로 별을 살 수 없게 — 페이투윈 방지).
]]

export type Criteria = { pieces: number, moves: number, time: number }
export type Run = { pieces: number, moves: number, time: number, hintsUsed: number }
export type Score = {
	stars: number,
	piecesOk: boolean,
	movesOk: boolean,
	timeOk: boolean,
	hintCapped: boolean,
}

local Stars = {}

Stars.MAX = 3

function Stars.compute(criteria: Criteria, run: Run): Score
	local piecesOk = run.pieces <= criteria.pieces
	local movesOk = run.moves <= criteria.moves
	local timeOk = run.time <= criteria.time
	local stars = 1
	if piecesOk then
		stars += 1
	end
	if movesOk and timeOk then
		stars += 1
	end
	local hintCapped = false
	if run.hintsUsed > 0 and stars > 2 then
		stars = 2
		hintCapped = true
	end
	return { stars = stars, piecesOk = piecesOk, movesOk = movesOk, timeOk = timeOk, hintCapped = hintCapped }
end

return Stars
