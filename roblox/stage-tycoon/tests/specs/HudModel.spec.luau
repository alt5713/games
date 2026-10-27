return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HudModel = require(ReplicatedStorage.Shared.UI.HudModel)

	describe("HudModel", function()
		it("formats the snapshot for display", function()
			local model = HudModel.build({
				fans = 12345,
				perSecond = 2.5,
				multiplier = 1.5,
				rebirths = 2,
				pending = 50,
				collectorCap = 200,
				rebirthCost = 25000000,
				construction = { id = "stage_small_theater", remaining = 65 },
			}, "ko")
			expect(model.fans).to.equal("12.3K")
			expect(model.perSecond).to.equal("2.5/초")
			expect(model.multiplier).to.equal("배수 x1.5")
			expect(model.rebirths).to.equal("리버스 2회")
			expect(model.collectorFill).to.equal(0.25)
			expect(model.construction).to.equal("건설 중: 소극장 (1:05)")
			expect(model.rebirthReady).to.equal(false)
			expect(model.rebirthText).to.equal("리버스까지 25M 팬 필요")
		end)

		it("survives an empty snapshot", function()
			local model = HudModel.build({}, "en")
			expect(model.fans).to.equal("0")
			expect(model.construction).to.equal(nil)
			expect(model.collectorFill).to.equal(0)
		end)
	end)
end
