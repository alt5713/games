return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local OddsView = require(ReplicatedStorage.Shared.Trainees.OddsView)

	describe("OddsView", function()
		it("lists rarity headers with their totals and every trainee", function()
			local rows = OddsView.rows("standard", "ko")
			expect(rows[1].isHeader).to.equal(true)
			expect(rows[1].label).to.equal("일반")
			expect(rows[1].percent).to.equal("70%")
			expect(rows[2].label).to.equal("도토리")
			expect(rows[2].percent).to.equal("17.5%")
			local headers = 0
			for _, row in rows do
				if row.isHeader then
					headers += 1
				end
			end
			expect(headers).to.equal(4)
		end)

		it("omits rarities with zero chance", function()
			local rows = OddsView.rows("lucky", "en")
			expect(rows[1].label).to.equal("Rare")
			expect(rows[1].percent).to.equal("70%")
			for _, row in rows do
				expect(row.rarity ~= "common").to.equal(true)
			end
		end)
	end)
end
