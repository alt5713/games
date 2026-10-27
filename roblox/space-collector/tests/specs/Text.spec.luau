return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Text = require(ReplicatedStorage.Shared.Game.Locale.Text)

	describe("Text", function()
		it("formats numbers with thousands separators", function()
			expect(Text.number(0)).to.equal("0")
			expect(Text.number(999)).to.equal("999")
			expect(Text.number(1000)).to.equal("1,000")
			expect(Text.number(1234567)).to.equal("1,234,567")
			expect(Text.number(-2500)).to.equal("-2,500")
		end)

		it("resolves ids to names in notifications", function()
			expect(Text.format("msg.discovery", { itemId = "stardust", credits = 1000 })).to.equal(
				"새 발견! 별가루 (+1,000 크레딧)"
			)
			expect(Text.format("msg.warped", { zoneId = "frost" })).to.equal("서리 행성 도착!")
			expect(Text.format("msg.upgraded", { axisId = "power", level = 3 })).to.equal(
				"흡입 힘 3단계!"
			)
		end)

		it("describes quests", function()
			expect(Text.quest({ kind = "collectItem", target = 40, itemId = "stardust" })).to.equal(
				"별가루 40개 모으기"
			)
		end)
	end)
end
