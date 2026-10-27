return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
	local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)

	describe("BuildRules", function()
		it("starts with the free starter items", function()
			local state = ProfileTemplate.new()
			expect(BuildRules.isOwned(state, "stage_practice")).to.equal(true)
			expect(BuildRules.isOwned(state, "dropper_mic")).to.equal(true)
			expect(BuildRules.available(state)[1]).to.equal("conveyor_basic")
		end)

		it("rejects unknown, locked, owned and unaffordable purchases", function()
			local state = ProfileTemplate.new()
			expect(select(2, BuildRules.check(state, "nope"))).to.equal("unknown")
			expect(select(2, BuildRules.check(state, "dropper_mic"))).to.equal("owned")
			expect(select(2, BuildRules.check(state, "dropper_speaker"))).to.equal("locked")
			expect(select(2, BuildRules.check(state, "conveyor_basic"))).to.equal("funds")
		end)

		it("deducts cost and grants non-stage items instantly", function()
			local state = ProfileTemplate.new()
			state.fans = 30
			local ok, reason, instant = BuildRules.purchase(state, "conveyor_basic", 0)
			expect(ok).to.equal(true)
			expect(reason).to.equal(nil)
			expect(instant).to.equal(true)
			expect(state.fans).to.equal(5)
			expect(state.owned.conveyor_basic).to.equal(true)
		end)

		it("builds stages over time and blocks a second stage meanwhile", function()
			local state = ProfileTemplate.new()
			for _, id in { "conveyor_basic", "dropper_speaker", "upgrade_mirror", "dropper_dance" } do
				state.owned[id] = true
			end
			state.fans = 5000
			local ok, _, instant = BuildRules.purchase(state, "stage_small_theater", 100)
			expect(ok).to.equal(true)
			expect(instant).to.equal(false)
			expect(state.owned.stage_small_theater).to.equal(nil)
			expect(select(2, BuildRules.check(state, "stage_small_theater"))).to.equal("owned")
			expect(select(2, BuildRules.check(state, "dropper_lightstick"))).to.equal("locked")
			expect(BuildRules.updateConstruction(state, 120)).to.equal(nil)
			expect(BuildRules.updateConstruction(state, 130)).to.equal("stage_small_theater")
			expect(state.construction).to.equal(nil)
			expect(BuildRules.stageTier(state.owned)).to.equal(2)
		end)

		it("finishes construction instantly for the boost product", function()
			local state = ProfileTemplate.new()
			state.construction = { id = "stage_small_theater", finishAt = 9999 }
			expect(BuildRules.finishNow(state)).to.equal("stage_small_theater")
			expect(state.owned.stage_small_theater).to.equal(true)
			expect(BuildRules.finishNow(state)).to.equal(nil)
		end)
	end)
end
