--[[
	레벨 증명 테스트: 모든 레벨이 풀리고, 3별 조각 수가 솔버 최소 조각 수와 같은지 검사한다.
	하나라도 못 풀면 실패한다. 난이도 곡선(튜토리얼/회전 필수/함정 조각)과 힌트 연쇄도 검사한다.
]]

return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Shared = ReplicatedStorage.Shared
	local Levels = require(Shared.Levels)
	local Solver = require(Shared.Puzzle.Solver)
	local Board = require(Shared.Puzzle.Board)
	local Hint = require(Shared.Puzzle.Hint)
	local Pieces = require(Shared.Puzzle.Pieces)
	local Strings = require(Shared.Game.Locale.Strings)
	local Difficulty = require(Shared.Levels.Difficulty)
	local Progress = require(Shared.Game.Progress)
	local Tuning = require(Shared.Game.Config.Tuning)

	local solved = {}
	local function solve(level)
		if solved[level.id] == nil then
			solved[level.id] = Solver.solve(Levels.target(level), level.pieces, { minimize = true })
		end
		return solved[level.id]
	end

	local function inventoryCells(level)
		local total = 0
		for key, count in level.pieces do
			total += Pieces.size(key) * count
		end
		return total
	end

	describe("level data", function()
		it("has at least 44 levels with unique ids", function()
			expect(Levels.count >= 44).to.equal(true)
			local seen = {}
			for _, level in Levels.list do
				expect(seen[level.id]).to.equal(nil)
				seen[level.id] = true
			end
		end)

		it("uses only known pieces and sane star criteria", function()
			for _, level in Levels.list do
				for key, count in level.pieces do
					expect(Pieces.byKey[key] ~= nil).to.equal(true)
					expect(count >= 1 and count % 1 == 0).to.equal(true)
				end
				local stars = level.stars
				expect(stars.pieces >= 1).to.equal(true)
				expect(stars.moves >= stars.pieces).to.equal(true)
				expect(stars.time > 0).to.equal(true)
				expect(type(level.name) == "string" and #level.name > 0).to.equal(true)
			end
		end)

		it("has a non-empty silhouette that fits the coordinate range", function()
			for _, level in Levels.list do
				local target = Levels.target(level)
				expect(target.count > 0).to.equal(true)
				expect(target.size.x <= 16 and target.size.y <= 16 and target.size.z <= 16).to.equal(true)
			end
		end)

		it("does not use banned words in names or tips", function()
			local banned =
				{ "le" .. "go", "offi" .. "cial", "공" .. "식", "미니" .. "피규어", "스" .. "터드" }
			local texts = {}
			for _, level in Levels.list do
				table.insert(texts, level.name)
				table.insert(texts, level.tip or "")
			end
			for _, key in Strings.keys() do
				table.insert(texts, Strings.get(key))
			end
			for _, text in texts do
				for _, word in banned do
					expect(text:lower():find(word, 1, true)).to.equal(nil)
				end
			end
		end)
	end)

	describe("every level is solvable", function()
		for _, level in Levels.list do
			it(
				("#%d %s is solvable and 3-star pieces == solver minimum"):format(level.number, level.id),
				function()
					local result = solve(level)
					expect(result.solved).to.equal(true)
					expect(result.exhausted).to.equal(false)
					expect(result.optimal).to.equal(true)
					expect(result.pieces).to.equal(level.stars.pieces)
				end
			)

			it(("#%d %s solution replays on a real board"):format(level.number, level.id), function()
				local result = solve(level)
				local board = Board.newPuzzle(Levels.target(level), level.pieces)
				for _, p in result.placements do
					local ok, err = Board.place(board, p.piece, p.rot, p.x, p.y, p.z)
					expect(ok).to.equal(true)
					expect(type(err)).to.equal("number")
				end
				expect(Board.isComplete(board)).to.equal(true)
				expect(board.placedCount).to.equal(level.stars.pieces)
			end)
		end
	end)

	describe("difficulty curve", function()
		local function stageOf(level)
			return level.stage
		end

		it("levels 1-10 are tutorial and solvable without rotation", function()
			for n = 1, 10 do
				local level = Levels.list[n]
				expect(stageOf(level)).to.equal("tutorial")
				local result = Solver.solve(
					Levels.target(level),
					level.pieces,
					{ minimize = false, identityOnly = true }
				)
				expect(result.solved).to.equal(true)
			end
		end)

		it("levels 11-20 require rotation", function()
			for n = 11, 20 do
				local level = Levels.list[n]
				expect(stageOf(level)).to.equal("rotation")
				local result = Solver.solve(
					Levels.target(level),
					level.pieces,
					{ minimize = false, identityOnly = true }
				)
				expect(result.solved).to.equal(false)
				expect(result.exhausted).to.equal(false)
			end
		end)

		it("levels 21-33 contain trap pieces (more piece cells than silhouette cells)", function()
			for n = 21, 33 do
				local level = Levels.list[n]
				expect(stageOf(level)).to.equal("trap")
				expect(inventoryCells(level) > Levels.target(level).count).to.equal(true)
			end
		end)

		it("levels 34+ (master) need rotation and contain trap pieces", function()
			expect(Levels.count >= 44).to.equal(true)
			for n = 34, Levels.count do
				local level = Levels.list[n]
				expect(stageOf(level)).to.equal("master")
				expect(inventoryCells(level) > Levels.target(level).count).to.equal(true)
				local result = Solver.solve(
					Levels.target(level),
					level.pieces,
					{ minimize = false, identityOnly = true }
				)
				expect(result.solved).to.equal(false)
				expect(result.exhausted).to.equal(false)
			end
		end)

		local function score(level)
			return Difficulty.score(level, Levels.target(level))
		end

		it("the first ten minutes are easy (levels 1-10)", function()
			local total = 0
			for n = 1, 10 do
				local level = Levels.list[n]
				total += level.stars.time
				expect(score(level) <= Difficulty.TUTORIAL_MAX).to.equal(true)
			end
			expect(total <= Difficulty.FIRST_TEN_MINUTES).to.equal(true)
			-- 처음 세 판은 특히 쉽다(조각 2개 이하)
			for n = 1, 3 do
				expect(Levels.list[n].stars.pieces <= 2).to.equal(true)
			end
		end)

		it("stage averages rise: tutorial < rotation < trap < master", function()
			local sums, counts = {}, {}
			for _, level in Levels.list do
				sums[level.stage] = (sums[level.stage] or 0) + score(level)
				counts[level.stage] = (counts[level.stage] or 0) + 1
			end
			local previous = -1
			for _, stage in { "tutorial", "rotation", "trap", "master" } do
				local average = sums[stage] / counts[stage]
				expect(average > previous).to.equal(true)
				previous = average
			end
		end)

		it("no level jumps too far above the one before it", function()
			for n = 2, Levels.count do
				local level, before = Levels.list[n], Levels.list[n - 1]
				local limit = if level.stage ~= before.stage
					then Difficulty.STAGE_JUMP
					else Difficulty.MAX_JUMP
				local jump = score(level) - score(before)
				if jump > limit then
					error(("#%d %s jumps %.1f (limit %d)"):format(n, level.id, jump, limit))
				end
			end
		end)

		it("master levels get harder from first to last", function()
			local stage = Levels.STAGES.master
			expect(score(Levels.list[stage.last]) > score(Levels.list[stage.first])).to.equal(true)
			for n = stage.first + 1, stage.last do
				expect(score(Levels.list[n]) >= score(Levels.list[n - 1])).to.equal(true)
			end
		end)

		it("star criteria follow the balance table (moves, time)", function()
			for _, level in Levels.list do
				local stars = level.stars
				-- 이동 수 기준: 최소 조각 수 + 여유(최대 2배+2)
				expect(stars.moves > stars.pieces or stars.pieces == 1).to.equal(true)
				expect(stars.moves <= 2 * stars.pieces + 2).to.equal(true)
				-- 시간 기준: 조각당 10초 이상, 사람 속도 하한보다 넉넉히 큼
				expect(stars.time >= 10 * stars.pieces).to.equal(true)
				expect(Progress.plausibleTime(level, stars.time)).to.equal(true)
				expect(stars.time >= stars.pieces * Tuning.MIN_SECONDS_PER_PIECE * 5).to.equal(true)
			end
		end)

		it("daily pool skips master levels; weekly comes from the trap stage", function()
			for day = 0, 400 do
				local level = Progress.dailyLevel(day)
				expect(level.number >= Progress.DAILY_POOL_FIRST).to.equal(true)
				expect(level.stage ~= "master").to.equal(true)
			end
			for week = 0, 100 do
				expect(Progress.weeklyLevel(week).stage).to.equal("trap")
			end
		end)

		it("tutorial and rotation levels give exactly the needed cells except where noted", function()
			-- 함정 조각이 미리 조금 섞인 회전 레벨(큰 나무·별빛 우주선)만 예외. Phase 4 에서 순서를 바꿔도 id 로 고정한다.
			local noted = { r16_big_tree = true, r17_starship = true }
			for n = 1, Levels.STAGES.rotation.last do
				local level = Levels.list[n]
				if not noted[level.id] then
					expect(inventoryCells(level)).to.equal(Levels.target(level).count)
				end
			end
		end)
	end)

	describe("hints", function()
		for _, level in Levels.list do
			it(("#%d %s can be finished by following hints only"):format(level.number, level.id), function()
				local board = Board.newPuzzle(Levels.target(level), level.pieces)
				local steps = 0
				while not Board.isComplete(board) do
					steps += 1
					expect(steps <= 40).to.equal(true)
					local hint = Hint.next(board, solve(level).placements)
					expect(hint).to.be.ok()
					expect(hint.kind).to.equal("place")
					local p = hint.placement
					expect(Board.place(board, p.piece, p.rot, p.x, p.y, p.z)).to.equal(true)
				end
			end)
		end

		it("tells the player to remove a piece outside the silhouette", function()
			local level = Levels.list[1]
			local board = Board.newPuzzle(Levels.target(level), level.pieces)
			local _, id = Board.place(board, "bar2", 1, -2, 0, -2)
			local hint = Hint.next(board, solve(level).placements)
			expect(hint.kind).to.equal("remove")
			expect(hint.removeId).to.equal(id)
		end)

		it("tells the player to remove a well-placed piece that blocks every solution", function()
			-- 징검다리(###): 막대2 를 가운데-오른쪽에 두면 정육면체가 왼쪽에 들어가 풀린다.
			-- 정육면체를 가운데에 두면 막대2 가 들어갈 자리가 없다 → 정육면체를 빼라고 해야 한다.
			local level = Levels.byId.t03_stepping_stones
			local board = Board.newPuzzle(Levels.target(level), level.pieces)
			local _, id = Board.place(board, "cube", 1, 1, 0, 0)
			local hint = Hint.next(board, solve(level).placements)
			expect(hint.kind).to.equal("remove")
			expect(hint.removeId).to.equal(id)
		end)

		it("returns nil once the level is complete", function()
			local level = Levels.list[1]
			local board = Board.newPuzzle(Levels.target(level), level.pieces)
			Board.place(board, "bar2", 1, 0, 0, 0)
			expect(Hint.next(board, nil)).to.equal(nil)
		end)
	end)
end
