--!strict
--[[
	레벨 난이도 점수(예시 계산식, 플레이테스트 후 가중치 조정). 솔버 없이 레벨 데이터만으로 계산한다.

	  점수 = 실루엣 칸 수
	       + 2 × 최소 조각 수(= 3별 조각 수)
	       + 0.5 × 함정 칸 수(지급 칸 - 실루엣 칸)
	       + 1 × 경사 칸 수
	       + 1 × (높이 - 1)
	       + 6 (회전이 꼭 필요한 단계)

	난이도 곡선 규칙(tests/levels.spec.luau 가 검사)
	  - 첫 10분: 1~10번(기초) 점수 ≤ TUTORIAL_MAX, 기준 시간 합 ≤ 600초
	  - 단계 평균 점수: 기초 < 회전 < 함정 < 마스터
	  - 한 레벨에서 다음 레벨로 갈 때 점수가 MAX_JUMP 넘게 뛰지 않는다(막힘 방지).
	    단계가 바뀌는 첫 레벨만 STAGE_JUMP 까지 허용.
]]

local Pieces = require(script.Parent.Parent.Puzzle.Pieces)
local Shape = require(script.Parent.Parent.Puzzle.Shape)

local Difficulty = {}

-- 곡선 기준값은 Game/Config/Balance.DIFFICULTY 에 모았다.
local Balance = require(script.Parent.Parent.Game.Config.Balance)
Difficulty.TUTORIAL_MAX = Balance.DIFFICULTY.TUTORIAL_MAX
Difficulty.FIRST_TEN_MINUTES = Balance.DIFFICULTY.FIRST_TEN_MINUTES
Difficulty.MAX_JUMP = Balance.DIFFICULTY.MAX_JUMP
Difficulty.STAGE_JUMP = Balance.DIFFICULTY.STAGE_JUMP
Difficulty.EARLY_MAX_JUMP = Balance.DIFFICULTY.EARLY_MAX_JUMP

Difficulty.ROTATION_STAGES = table.freeze({ rotation = true, master = true })

export type Breakdown = {
	cells: number,
	pieces: number,
	trapCells: number,
	wedges: number,
	height: number,
	rotation: boolean,
	score: number,
}

function Difficulty.breakdown(level: any, target: Shape.Target): Breakdown
	local inventory = 0
	for key, count in level.pieces do
		inventory += Pieces.size(key) * count
	end
	local wedges = 0
	for _, cell in target.cells do
		if cell.kind == "wedge" then
			wedges += 1
		end
	end
	local trapCells = math.max(0, inventory - target.count)
	local rotation = Difficulty.ROTATION_STAGES[level.stage] == true
	local score = target.count
		+ 2 * level.stars.pieces
		+ 0.5 * trapCells
		+ wedges
		+ (target.size.y - 1)
		+ (if rotation then 6 else 0)
	return {
		cells = target.count,
		pieces = level.stars.pieces,
		trapCells = trapCells,
		wedges = wedges,
		height = target.size.y,
		rotation = rotation,
		score = score,
	}
end

function Difficulty.score(level: any, target: Shape.Target): number
	return Difficulty.breakdown(level, target).score
end

return Difficulty
