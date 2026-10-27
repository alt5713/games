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
		it("has at least 30 levels with unique ids", function()
			expect(Levels.count >= 30).to.equal(true)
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

		it("levels 21+ contain trap pieces (more piece cells than silhouette cells)", function()
			expect(Levels.count >= 30).to.equal(true)
			for n = 21, Levels.count do
				local level = Levels.list[n]
				expect(stageOf(level)).to.equal("trap")
				expect(inventoryCells(level) > Levels.target(level).count).to.equal(true)
			end
		end)

		it("tutorial and rotation levels give exactly the needed cells except where noted", function()
			for n = 1, 15 do
				local level = Levels.list[n]
				expect(inventoryCells(level)).to.equal(Levels.target(level).count)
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
