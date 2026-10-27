--!nonstrict
--[[
	레벨 설계 도우미: 모든 레벨을 솔버로 풀어 최소 조각 수·회전 필요 여부·함정 조각 여부를 표로 찍는다.
	사용: lune run scripts/level_report.luau [레벨 번호]
	레벨 데이터의 stars.pieces 를 정할 때 이 표의 min 값을 쓴다.
]]

local process = require("@lune/process")
local VirtualGame = require("../tests/lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json")
local Shared = game:GetService("ReplicatedStorage").Shared
local Levels = virtualRequire(Shared.Levels)
local Solver = virtualRequire(Shared.Puzzle.Solver)
local Pieces = virtualRequire(Shared.Puzzle.Pieces)
local Difficulty = virtualRequire(Shared.Levels.Difficulty)

local only = tonumber(process.args[1])
local bad = 0
print("no  id                     cells inv  min star ident  nodes  ms  diff moves time  sumTime")
local sumTime = 0
for _, level in Levels.list do
	if only == nil or only == level.number then
		local target = Levels.target(level)
		local inv = 0
		for key, count in level.pieces do
			inv += Pieces.size(key) * count
		end
		local t0 = os.clock()
		local res = Solver.solve(target, level.pieces, { minimize = true })
		local ms = (os.clock() - t0) * 1000
		local ident = Solver.solve(target, level.pieces, { minimize = false, identityOnly = true })
		local flag = ""
		if not res.solved then
			flag = " UNSOLVED"
		elseif res.pieces ~= level.stars.pieces then
			flag = " STAR-MISMATCH"
		end
		if res.exhausted then
			flag ..= " EXHAUSTED"
		end
		if flag ~= "" then
			bad += 1
		end
		sumTime += level.stars.time
		print(
			("%2d  %-22s %5d %4d %4d %4d %5s %7d %4.0f %5.1f %5d %4d %8d%s"):format(
				level.number,
				level.id,
				target.count,
				inv,
				res.pieces,
				level.stars.pieces,
				tostring(ident.solved),
				res.nodes,
				ms,
				Difficulty.score(level, target),
				level.stars.moves,
				level.stars.time,
				sumTime,
				flag
			)
		)
	end
end
process.exit(if bad > 0 then 1 else 0)
