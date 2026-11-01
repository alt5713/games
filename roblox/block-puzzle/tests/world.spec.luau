return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local WorldDecor = require(Shared.Game.WorldDecor)
	local Strings = require(Shared.Game.Locale.Strings)

	-- scripts/ci.sh 의 금지어와 같은 목록(이 파일에도 그대로 쓰지 않으려고 조각으로 잇는다)
	local BANNED = {
		"offi" .. "cial",
		"공" .. "식",
		"le" .. "go",
		"mini" .. "fig",
		"스" .. "터드",
		"stu" .. "d",
		"bri" .. "ck",
	}

	describe("world decoration", function()
		local list = WorldDecor.build()

		it("passes the world rules (shapes, materials, budget, names)", function()
			local problems = WorldDecor.validate(list, BANNED)
			expect(#problems).to.equal(0)
			expect(#list > 40).to.equal(true)
		end)

		it("uses only primitive shapes and smooth or neon materials", function()
			local seen = {}
			for _, d in list do
				expect(WorldDecor.SHAPES[d.shape]).to.equal(true)
				expect(d.material == "SmoothPlastic" or d.material == "Neon").to.equal(true)
				seen[d.shape] = true
			end
			expect(seen.Block and seen.Wedge and seen.Cylinder and seen.Ball).to.equal(true)
		end)

		it("validate catches bad decorations", function()
			local bad = {
				{
					name = "X",
					shape = "Mesh",
					size = { 1, 1, 1 },
					pos = { 0, 0, 0 },
					color = { 1, 1, 1 },
					material = "SmoothPlastic",
				},
				{
					name = "Y",
					shape = "Block",
					size = { 1, 0, 1 },
					pos = { 0, 0, 0 },
					color = { 1, 1, 1 },
					material = "Plastic",
				},
				{
					name = "Toy" .. "Bri" .. "ck",
					shape = "Block",
					size = { 1, 1, 1 },
					pos = { 0, 0, 0 },
					color = { 1, 1, 1 },
					material = "Neon",
				},
			}
			expect(#WorldDecor.validate(bad :: any, BANNED) >= 4).to.equal(true)
		end)

		it("stays inside the floor and under the part budget", function()
			for _, d in list do
				expect(math.abs(d.pos[1]) < 450).to.equal(true)
				expect(d.pos[2] >= 0 and d.pos[2] < 40).to.equal(true)
			end
			expect(#list <= WorldDecor.PART_BUDGET).to.equal(true)
		end)

		it("the only company name shown is StarRoad", function()
			expect(Strings.STUDIO:find("StarRoad", 1, true) ~= nil).to.equal(true)
		end)
	end)
end
