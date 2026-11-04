-- 예시 데이터: 노드·압력 값은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local PressureBreaker = require(Engine.Mining.PressureBreaker)
	local NodeField = require(Engine.Mining.NodeField)
	local MiningNode = require(Engine.Extensions.MiningNode)

	local NODE = {
		id = "rock",
		hardness = 2,
		pressureWindow = { 0.6, 0.8 },
		yields = { { itemId = "ore", min = 2, max = 4 }, { itemId = "gem", min = 0, max = 1 } },
		respawnSeconds = 20,
	}
	local CFG = PressureBreaker.DEFAULT

	local function fixedRoll(value)
		return function()
			return value
		end
	end

	describe("PressureBreaker", function()
		it("is a valid MiningNode Breaker and the test node validates", function()
			local breaker = PressureBreaker.new(CFG, fixedRoll(0))
			expect(MiningNode.conformsBreaker(breaker)).to.equal(true)
			expect((MiningNode.validate(NODE))).to.equal(true)
		end)

		it("pressure grows with held time", function()
			expect(PressureBreaker.pressureAt(1.4, 0.5)).to.equal(0.7)
			expect(PressureBreaker.pressureAt(-3, 0.5)).to.equal(0)
			expect(PressureBreaker.pressureAt(0 / 0, 0.5)).to.equal(0)
		end)

		it("judges weak, ok, strong and too hard", function()
			expect(PressureBreaker.judge(NODE, 0.5, 2, CFG)).to.equal("too_weak")
			expect(PressureBreaker.judge(NODE, 0.7, 2, CFG)).to.equal("ok")
			expect(PressureBreaker.judge(NODE, 0.85, 2, CFG)).to.equal("too_strong")
			expect(PressureBreaker.judge(NODE, 0.7, 1.8, CFG)).to.equal("too_hard")
		end)

		it("a stronger laser widens the green window start (capped)", function()
			local lo = PressureBreaker.window(NODE, 3, CFG)
			expect(math.abs(lo - 0.52) < 1e-9).to.equal(true)
			local loMax = PressureBreaker.window(NODE, 99, CFG)
			expect(math.abs(loMax - 0.4) < 1e-9).to.equal(true)
			expect(PressureBreaker.judge(NODE, 0.55, 3, CFG)).to.equal("ok")
		end)

		it("rolls yields within min..max and only on success", function()
			local low = PressureBreaker.new(CFG, fixedRoll(0))
			local ok, yields = low:tryBreak(NODE, 0.7, 2)
			expect(ok).to.equal(true)
			expect(#yields).to.equal(1)
			expect(yields[1].itemId).to.equal("ore")
			expect(yields[1].min).to.equal(2)
			local high = PressureBreaker.new(CFG, fixedRoll(0.9999))
			local _, many = high:tryBreak(NODE, 0.7, 2)
			expect(#many).to.equal(2)
			expect(many[2].min).to.equal(4) -- "ore" sorted after "gem"
			local fail, none = high:tryBreak(NODE, 0.95, 2)
			expect(fail).to.equal(false)
			expect(#none).to.equal(0)
		end)
	end)

	describe("NodeField", function()
		it("fills every slot and gives each spawn a fresh key", function()
			local field = NodeField.new("belt", 3, { { nodeId = "rock", weight = 1 } })
			local spawned = NodeField.fill(field, 0, fixedRoll(0.5))
			expect(#spawned).to.equal(3)
			expect(NodeField.aliveCount(field)).to.equal(3)
			local key = spawned[1].key
			expect(NodeField.breakSlot(field, key, 10, 20)).to.equal("rock")
			expect(NodeField.breakSlot(field, key, 10, 20)).to.equal(nil) -- already broken
			expect(#NodeField.fill(field, 25, fixedRoll(0.5))).to.equal(0) -- not yet
			local again = NodeField.fill(field, 30, fixedRoll(0.5))
			expect(#again).to.equal(1)
			expect(again[1].key ~= key).to.equal(true)
			expect(NodeField.get(field, key)).to.equal(nil)
		end)

		it("picks by rarity weight", function()
			local weights = { { nodeId = "common", weight = 90 }, { nodeId = "rare", weight = 10 } }
			expect(NodeField.pick(weights, fixedRoll(0.5))).to.equal("common")
			expect(NodeField.pick(weights, fixedRoll(0.95))).to.equal("rare")
			expect(NodeField.pick({}, fixedRoll(0.5))).to.equal(nil)
		end)
	end)
end
