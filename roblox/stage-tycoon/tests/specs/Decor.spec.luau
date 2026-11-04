-- 품질 Phase 9: 월드 장식은 오리지널 원시 도형·재질만, 파트 예산, 건물·패드와 겹치지 않음
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Decor = require(ReplicatedStorage.Shared.World.Decor)
	local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)
	local PlotLayout = require(ReplicatedStorage.Shared.Plot.PlotLayout)
	local Strings = require(ReplicatedStorage.Shared.Locale.Strings)

	-- 원기둥은 축이 X 이므로 z=90 이면 세워진다: 바닥 투영 크기를 근사한다.
	local function footprint(piece)
		local size = piece.size
		local rotation = piece.rotation or Vector3.new()
		local x, z = size.X, size.Z
		if math.abs(rotation.Z) == 90 then
			x = size.Y
		end
		if math.abs(rotation.Y) == 90 then
			x, z = z, x
		end
		return piece.offset.X - x / 2, piece.offset.X + x / 2, piece.offset.Z - z / 2, piece.offset.Z + z / 2
	end

	local function overlaps(a, b)
		return a[1] < b[2] and b[1] < a[2] and a[3] < b[4] and b[3] < a[4]
	end

	describe("World decor", function()
		local plot = Decor.plotPieces()
		local lobby = Decor.lobbyPieces()

		it("uses only Part/Wedge/Cylinder shapes and Neon/SmoothPlastic materials", function()
			for _, list in { plot, lobby } do
				for _, piece in list do
					expect(Decor.ALLOWED_SHAPES[piece.shape] == true or piece.name).to.equal(true)
					expect(Decor.ALLOWED_MATERIALS[piece.material] == true or piece.name).to.equal(true)
					for _, channel in piece.color do
						expect(channel >= 0 and channel <= 255).to.equal(true)
					end
				end
			end
		end)

		it("stays within the part budget", function()
			expect(#plot <= Decor.PART_BUDGET_PER_PLOT).to.equal(true)
			expect(#lobby <= Decor.PART_BUDGET_LOBBY).to.equal(true)
			local total = #plot * PlotLayout.SLOT_COUNT + #lobby
			expect(total <= 400).to.equal(true)
		end)

		it("avoids brick, stud and real-brand wording in part names", function()
			for _, list in { plot, lobby } do
				for _, piece in list do
					local lower = piece.name:lower()
					for _, word in { "brick", "stud", "lego", "logo" } do
						expect(lower:find(word, 1, true) == nil or piece.name).to.equal(true)
					end
				end
			end
		end)

		it("keeps plot decor inside the plot and away from buildings, pads and the collector", function()
			local half = PlotLayout.PLOT_SIZE / 2
			local blocked = {}
			for _, b in Buildings.list do
				local w, d = 8, 8
				if b.kind == "stage" then
					w, d = 26 + 8 * 5, 18
				elseif b.kind == "conveyor" then
					w, d = 16, 4
				end
				table.insert(
					blocked,
					{ b.position.x - w / 2, b.position.x + w / 2, b.position.z - d / 2, b.position.z + d / 2 }
				)
			end
			table.insert(blocked, { -49, -17, 44, 52 }) -- 건설 패드 3칸
			table.insert(blocked, { 25, 35, 43, 53 }) -- 수집기
			table.insert(blocked, { -3, 3, 51, 57 }) -- 스폰 패드
			for _, piece in plot do
				local x0, x1, z0, z1 = footprint(piece)
				expect(x0 >= -half - 2 and x1 <= half + 2 or piece.name).to.equal(true)
				expect(z0 >= -half - 2 and z1 <= half + 2 or piece.name).to.equal(true)
				for _, box in blocked do
					expect(not overlaps({ x0, x1, z0, z1 }, box) or piece.name).to.equal(true)
				end
			end
		end)

		it("lights the stage with a few shadowless lights only", function()
			local lights = 0
			for _, piece in plot do
				if piece.light then
					lights += 1
					expect(piece.material).to.equal("Neon")
					expect(piece.light.range <= 60).to.equal(true)
				end
			end
			expect(lights >= 2 and lights <= 8).to.equal(true)
		end)

		it("has a localized StarRoad welcome sign and evening lighting", function()
			for _, lang in Strings.SUPPORTED do
				local text = Strings.tables[lang][Decor.SIGN_KEY]
				expect(text ~= nil).to.equal(true)
				expect(text:find("StarRoad", 1, true) ~= nil).to.equal(true)
			end
			expect(Decor.LIGHTING.ClockTime > 16 and Decor.LIGHTING.ClockTime < 20).to.equal(true)
			expect(Decor.LIGHTING.Brightness >= 1).to.equal(true)
		end)
	end)
end
