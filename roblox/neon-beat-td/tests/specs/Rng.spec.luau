return function()
	local Rng = Loader.new():shared("Util/Rng")

	describe("Rng", function()
		it("is deterministic for a seed", function()
			local a, b = Rng.new(42), Rng.new(42)
			for _ = 1, 50 do
				expect(a:next()).to.equal(b:next())
			end
		end)
		it("stays in [0,1) and is roughly uniform", function()
			local r = Rng.new(7)
			local buckets = { 0, 0, 0, 0 }
			for _ = 1, 4000 do
				local v = r:next()
				expect(v >= 0 and v < 1).to.equal(true)
				local b = math.floor(v * 4) + 1
				buckets[b] += 1
			end
			for _, c in buckets do
				expect(c > 850 and c < 1150).to.equal(true)
			end
		end)
		it("int respects bounds", function()
			local r = Rng.new(1)
			for _ = 1, 500 do
				local v = r:int(3, 5)
				expect(v >= 3 and v <= 5 and v == math.floor(v)).to.equal(true)
			end
		end)
	end)
end
