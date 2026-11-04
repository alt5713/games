-- 예시 데이터: 원격 인자 검증(값은 예시 데이터).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Validate = require(ReplicatedStorage.Shared.Engine.Security.Validate)
	local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)

	local function accepts(name, ...)
		return (Validate.args(Remotes.Rules[name].args, ...))
	end

	describe("Remotes", function()
		it("every client-to-server remote has a rule, and the reused services' remotes exist", function()
			for name in Remotes.ToServer do
				expect(Remotes.Rules[name] ~= nil).to.equal(true)
			end
			for _, name in { "PromptPurchase", "RequestSync" } do
				expect(Remotes.ToServer[name]).to.equal(name)
			end
			for _, name in { "StateSync", "Notify", "Effect", "Leaderboard" } do
				expect(Remotes.ToClient[name]).to.equal(name)
			end
		end)

		it("validates ids against the config tables", function()
			expect(accepts("SellItem", "iron_ore", 3)).to.equal(true)
			expect(accepts("SellItem", "crate_letter", 1)).to.equal(false)
			expect(accepts("SellItem", "iron_ore", 1.5)).to.equal(false)
			expect(accepts("SellItem", "iron_ore", 0)).to.equal(false)
			expect(accepts("BuyGood", "supply_tea", 5)).to.equal(true)
			expect(accepts("BuyGood", "void_pearl", 5)).to.equal(false)
			expect(accepts("BuyGood", "supply_tea", 1e9)).to.equal(false)
			expect(accepts("Warp", "abyss")).to.equal(true)
			expect(accepts("Warp", "meadow")).to.equal(false)
			expect(accepts("AcceptContract", "c01_iron")).to.equal(true)
			expect(accepts("AcceptContract", "c99")).to.equal(false)
			expect(accepts("PromptPurchase", "credits_pack")).to.equal(true)
			expect(accepts("PromptPurchase", "free_money")).to.equal(false)
		end)

		it("laser target keys allow only safe characters and short strings", function()
			expect(accepts("LaserStart", "anchor_belt:3:12")).to.equal(true)
			expect(accepts("LaserStart", "pirate:2")).to.equal(true)
			expect(accepts("LaserStart", "a b")).to.equal(false)
			expect(accepts("LaserStart", string.rep("a", 49))).to.equal(false)
			expect(accepts("LaserStart", {})).to.equal(false)
			expect(accepts("LaserStart")).to.equal(false)
		end)

		it("rejects extra arguments", function()
			expect(accepts("SellAll", 1)).to.equal(false)
			expect(accepts("Refuel")).to.equal(true)
		end)
	end)
end
