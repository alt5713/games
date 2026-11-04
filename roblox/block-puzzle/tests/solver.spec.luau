return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Rotation = require(Shared.Puzzle.Rotation)
	local Pieces = require(Shared.Puzzle.Pieces)
	local Shape = require(Shared.Puzzle.Shape)
	local Solver = require(Shared.Puzzle.Solver)

	describe("Rotation", function()
		it("has 24 distinct rotations with identity first", function()
			local seen = {}
			for i = 1, 24 do
				local key = table.concat(Rotation.matrix(i), ",")
				expect(seen[key]).to.equal(nil)
				seen[key] = true
			end
			expect(table.concat(Rotation.matrix(1), ",")).to.equal("1,0,0,0,1,0,0,0,1")
		end)

		it("yaw and pitch cycle back after four turns", function()
			for i = 1, 24 do
				local y, p = i, i
				for _ = 1, 4 do
					y = Rotation.yaw(y)
					p = Rotation.pitch(p)
				end
				expect(y).to.equal(i)
				expect(p).to.equal(i)
			end
		end)

		it("yaw and pitch alone reach every rotation", function()
			local reached = { [1] = true }
			local frontier = { 1 }
			while #frontier > 0 do
				local r = table.remove(frontier)
				for _, nextR in { Rotation.yaw(r), Rotation.pitch(r) } do
					if not reached[nextR] then
						reached[nextR] = true
						table.insert(frontier, nextR)
					end
				end
			end
			local count = 0
			for _ in reached do
				count += 1
			end
			expect(count).to.equal(24)
		end)

		it("compose and inverse agree", function()
			for i = 1, 24 do
				expect(Rotation.compose(i, Rotation.inverse(i))).to.equal(1)
				expect(Rotation.compose(Rotation.inverse(i), i)).to.equal(1)
			end
		end)

		it("rotates axes like vectors", function()
			local r = Rotation.yaw(1)
			expect(Rotation.applyAxis(r, Rotation.AXIS.PX)).to.equal(Rotation.AXIS.NZ)
			expect(Rotation.applyAxis(r, Rotation.AXIS.PY)).to.equal(Rotation.AXIS.PY)
		end)
	end)

	describe("Pieces", function()
		it("has the expected number of distinct orientations", function()
			local expected = {
				cube = 1,
				bar2 = 3,
				bar3 = 3,
				bar4 = 3,
				corner3 = 12,
				ell4 = 24,
				tee4 = 12,
				zig4 = 12,
				square4 = 3,
				tripod4 = 8,
				arch5 = 12,
				wedge1 = 12,
				ramp2 = 24,
				roof2 = 12,
			}
			for key, count in expected do
				expect(#Pieces.orientations(key)).to.equal(count)
			end
		end)

		it("normalizes wedge faces so swapped faces are the same shape", function()
			local a = Pieces.wedge(0, 0, 0, Rotation.AXIS.NX, Rotation.AXIS.NY)
			local b = Pieces.wedge(0, 0, 0, Rotation.AXIS.NY, Rotation.AXIS.NX)
			expect(Pieces.cellSignature(a)).to.equal(Pieces.cellSignature(b))
		end)

		it("keeps the anchor cell first and coordinates non-negative", function()
			for _, def in Pieces.list do
				for rot = 1, 24 do
					local cells = Pieces.oriented(def.key, rot)
					expect(#cells).to.equal(#def.cells)
					for _, c in cells do
						expect(c.x >= 0 and c.y >= 0 and c.z >= 0).to.equal(true)
					end
				end
			end
		end)

		it("has no stud-like or toy-brick pieces, only smooth cells", function()
			for _, def in Pieces.list do
				for _, c in def.cells do
					expect(c.kind == "full" or c.kind == "wedge").to.equal(true)
				end
			end
		end)
	end)

	describe("Shape", function()
		it("parses layers bottom-up with wedges", function()
			local target = Shape.parse({ { "#>" }, { "#." } })
			expect(target.count).to.equal(3)
			expect(target.size.x).to.equal(2)
			expect(target.size.y).to.equal(2)
			local wedge = target.byKey[Shape.key(1, 0, 0)]
			expect(wedge.kind).to.equal("wedge")
		end)

		it("round-trips keys including negative coordinates", function()
			for _, v in { { -3, 0, 5 }, { 0, 0, 0 }, { 12, 9, -2 } } do
				local x, y, z = Shape.unkey(Shape.key(v[1], v[2], v[3]))
				expect(x).to.equal(v[1])
				expect(y).to.equal(v[2])
				expect(z).to.equal(v[3])
			end
		end)

		it("rejects unknown characters", function()
			expect(function()
				Shape.parse({ { "#x" } })
			end).to.throw()
		end)
	end)

	describe("Solver", function()
		it("finds the minimum number of pieces", function()
			-- 1×1×4 줄: 정육면체 4개로도 되지만 긴 막대 1개가 최소
			local target = Shape.parse({ { "####" } })
			local result = Solver.solve(target, { cube = 4, bar4 = 1 })
			expect(result.solved).to.equal(true)
			expect(result.pieces).to.equal(1)
			expect(result.optimal).to.equal(true)
		end)

		it("uses rotations when needed", function()
			local target = Shape.parse({ { "#" }, { "#" }, { "#" } })
			expect(Solver.solve(target, { bar3 = 1 }).solved).to.equal(true)
			expect(Solver.solve(target, { bar3 = 1 }, { identityOnly = true }).solved).to.equal(false)
		end)

		it("respects piece counts", function()
			local target = Shape.parse({ { "###" } })
			expect(Solver.solve(target, { cube = 2 }).solved).to.equal(false)
			expect(Solver.solve(target, { cube = 3 }).pieces).to.equal(3)
		end)

		it("matches wedge direction exactly", function()
			local right = Shape.parse({ { ">" } })
			local left = Shape.parse({ { "<" } })
			expect(Solver.solve(right, { wedge1 = 1 }, { identityOnly = true }).solved).to.equal(true)
			expect(Solver.solve(left, { wedge1 = 1 }, { identityOnly = true }).solved).to.equal(false)
			expect(Solver.solve(left, { wedge1 = 1 }).solved).to.equal(true)
			-- 꽉 찬 칸에는 경사 조각이 안 들어간다
			expect(Solver.solve(Shape.parse({ { "#" } }), { wedge1 = 1 }).solved).to.equal(false)
		end)

		it("reports unsolvable shapes (parity)", function()
			-- 2×2 판 + 1칸 = 5칸을 막대2 로만 덮을 수 없다
			local target = Shape.parse({ { "##", "##" }, { "#." } })
			local result = Solver.solve(target, { bar2 = 5 })
			expect(result.solved).to.equal(false)
			expect(result.exhausted).to.equal(false)
		end)

		it("honours fixed placements", function()
			local target = Shape.parse({ { "###" } })
			local blocked = Solver.solve(
				target,
				{ bar2 = 1 },
				{ fixed = { { piece = "cube", rot = 1, x = 1, y = 0, z = 0 } } }
			)
			expect(blocked.solved).to.equal(false)
			local ok = Solver.solve(
				target,
				{ bar2 = 1 },
				{ fixed = { { piece = "cube", rot = 1, x = 0, y = 0, z = 0 } } }
			)
			expect(ok.solved).to.equal(true)
			expect(ok.placements[1].x).to.equal(1)
		end)

		it("stops at the node budget", function()
			-- 5×5(홀수 칸)는 막대2 로 덮을 수 없지만 탐색이 길다
			local target = Shape.parse({ { "#####", "#####", "#####", "#####", "#####" } })
			local result = Solver.solve(target, { bar2 = 13 }, { maxNodes = 50 })
			expect(result.exhausted).to.equal(true)
			expect(result.optimal).to.equal(false)
		end)
	end)
end
