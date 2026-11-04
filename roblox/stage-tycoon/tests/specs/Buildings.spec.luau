return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)

	describe("Buildings catalog", function()
		it("has unique ids and valid prerequisites that appear earlier", function()
			local seen = {}
			for _, building in Buildings.list do
				expect(seen[building.id]).to.equal(nil)
				if building.requires then
					expect(seen[building.requires]).to.equal(true)
				end
				seen[building.id] = true
			end
		end)

		it("gives every kind its required fields", function()
			for _, b in Buildings.list do
				expect(b.cost >= 0).to.equal(true)
				if b.kind == "dropper" then
					expect(b.value > 0 and b.interval > 0).to.equal(true)
				elseif b.kind == "conveyor" or b.kind == "upgrade" then
					expect(b.multiplier > 1).to.equal(true)
				elseif b.kind == "stage" then
					expect(b.buildSeconds ~= nil).to.equal(true)
				end
			end
		end)

		it("has non-decreasing cost within the progression chain", function()
			local last = 0
			for _, b in Buildings.list do
				expect(b.cost >= last).to.equal(true)
				last = b.cost
			end
		end)

		it("goes from practice room (tier 1) to dome (tier 5)", function()
			expect(Buildings.get("stage_practice").tier).to.equal(1)
			expect(Buildings.get("stage_dome").tier).to.equal(5)
		end)
	end)
end
