return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local PlotLayout = require(ReplicatedStorage.Shared.Plot.PlotLayout)

	describe("PlotLayout", function()
		it("places every slot at a distinct position without overlap", function()
			local seen = {}
			local minDistance = math.huge
			local positions = {}
			for slot = 1, PlotLayout.SLOT_COUNT do
				local position = PlotLayout.slotPosition(slot)
				local key = ("%d,%d"):format(position.X, position.Z)
				expect(seen[key]).to.equal(nil)
				seen[key] = true
				table.insert(positions, position)
			end
			for i = 1, #positions do
				for j = i + 1, #positions do
					minDistance = math.min(minDistance, (positions[i] - positions[j]).Magnitude)
				end
			end
			expect(minDistance >= PlotLayout.PLOT_SIZE + PlotLayout.GAP).to.equal(true)
		end)

		it("centers columns around x = 0", function()
			local first = PlotLayout.slotPosition(1)
			local last = PlotLayout.slotPosition(PlotLayout.COLUMNS)
			expect(first.X + last.X).to.equal(0)
		end)

		it("puts the leaderboard in the aisle between rows", function()
			local board = PlotLayout.boardPosition()
			local row1 = PlotLayout.slotPosition(1)
			local row2 = PlotLayout.slotPosition(PlotLayout.COLUMNS + 1)
			expect(board.Z > row1.Z + PlotLayout.PLOT_SIZE / 2 - 1).to.equal(true)
			expect(board.Z < row2.Z - PlotLayout.PLOT_SIZE / 2 + 1).to.equal(true)
		end)
	end)
end
