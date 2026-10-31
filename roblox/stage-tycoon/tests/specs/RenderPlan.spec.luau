-- 품질 Phase 8: 증분 렌더 계획 (구매마다 전체 재생성 대신 바뀐 모델만)
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local RenderPlan = require(ReplicatedStorage.Shared.Tycoon.RenderPlan)
	local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)
	local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)

	local function count(map)
		local n = 0
		for _ in map do
			n += 1
		end
		return n
	end

	describe("RenderPlan", function()
		it("adds only the newly bought building", function()
			local owned = { stage_practice = true, dropper_mic = true }
			local before = RenderPlan.desiredBuildings(owned, nil, nil)
			owned.conveyor_basic = true
			local after = RenderPlan.desiredBuildings(owned, nil, nil)
			local plan = RenderPlan.diff(before, after)
			expect(table.concat(plan.add, ",")).to.equal("conveyor_basic")
			expect(#plan.remove).to.equal(0)
		end)

		it("shows only the highest stage and swaps it when a stage finishes", function()
			local owned = { stage_practice = true, dropper_mic = true }
			local building =
				RenderPlan.desiredBuildings(owned, { id = "stage_small_theater", finishAt = 9 }, nil)
			expect(building.Constructing_stage_small_theater).to.equal("scaffold")
			owned.stage_small_theater = true
			local done = RenderPlan.desiredBuildings(owned, nil, nil)
			expect(done.stage_practice).to.equal(nil)
			local plan = RenderPlan.diff(building, done)
			expect(table.concat(plan.add, ",")).to.equal("stage_small_theater")
			expect(table.concat(plan.remove, ",")).to.equal("Constructing_stage_small_theater,stage_practice")
		end)

		it("rebuilds only the stage when the light color changes", function()
			local owned = { stage_practice = true, dropper_mic = true, conveyor_basic = true }
			local plan = RenderPlan.diff(
				RenderPlan.desiredBuildings(owned, nil, nil),
				RenderPlan.desiredBuildings(owned, nil, "ffcc33")
			)
			expect(table.concat(plan.add, ",")).to.equal("stage_practice")
			expect(table.concat(plan.remove, ",")).to.equal("stage_practice")
		end)

		it("does nothing when nothing changed (no instance churn every tick)", function()
			local profile = ProfileTemplate.new()
			local a = RenderPlan.desiredBuildings(profile.owned, nil, nil)
			local plan = RenderPlan.diff(a, RenderPlan.desiredBuildings(profile.owned, nil, nil))
			expect(#plan.add + #plan.remove).to.equal(0)
		end)

		it("moves build pads by slot and keeps at most 3", function()
			local profile = ProfileTemplate.new()
			profile.fans = 1e9
			local before = RenderPlan.desiredPads(BuildRules.available(profile), 3)
			expect(count(before) <= 3).to.equal(true)
			BuildRules.purchase(profile, BuildRules.available(profile)[1], 0)
			local after = RenderPlan.desiredPads(BuildRules.available(profile), 3)
			local plan = RenderPlan.diff(before, after)
			expect(#plan.add >= 1).to.equal(true)
			expect(#plan.remove >= 1).to.equal(true)
			expect(count(RenderPlan.desiredPads({}, 3))).to.equal(0)
		end)

		it("clears everything after a rebirth", function()
			local owned =
				{ stage_practice = true, dropper_mic = true, conveyor_basic = true, dropper_speaker = true }
			local plan = RenderPlan.diff(
				RenderPlan.desiredBuildings(owned, nil, nil),
				RenderPlan.desiredBuildings({ stage_practice = true, dropper_mic = true }, nil, nil)
			)
			expect(#plan.add).to.equal(0)
			expect(table.concat(plan.remove, ",")).to.equal("conveyor_basic,dropper_speaker")
		end)
	end)
end
