return function()
	local ctx = Loader.new()
	local Waves = ctx:shared("Sim/Waves")
	local EnemyDefs = ctx:shared("Sim/EnemyDefs")

	describe("Waves", function()
		it("grows enemy count with wave number", function()
			expect(
				Waves.enemyCount(Waves.generate("normal", 10)) > Waves.enemyCount(Waves.generate("normal", 1))
			).to.equal(true)
		end)
		it("puts a boss on every 10th wave", function()
			local function hasBoss(w)
				for _, g in w.groups do
					if EnemyDefs.byId[g.enemy].boss then
						return true
					end
				end
				return false
			end
			expect(hasBoss(Waves.generate("normal", 10))).to.equal(true)
			expect(hasBoss(Waves.generate("normal", 9))).to.equal(false)
			expect(hasBoss(Waves.generate("endless", 40))).to.equal(true)
		end)
		it("hard mode is tougher than normal", function()
			expect(Waves.hpMultiplier("hard", 5) > Waves.hpMultiplier("normal", 5)).to.equal(true)
			expect(Waves.generate("hard", 1).speedMult > 1).to.equal(true)
		end)
		it("endless scales exponentially past wave 20", function()
			local a = Waves.hpMultiplier("endless", 20)
			local b = Waves.hpMultiplier("endless", 30)
			expect(b / a > 2).to.equal(true)
		end)
		it("knows the final wave per mode", function()
			expect(Waves.isFinal("normal", 20)).to.equal(true)
			expect(Waves.isFinal("normal", 19)).to.equal(false)
			expect(Waves.isFinal("hard", 25)).to.equal(true)
			expect(Waves.isFinal("endless", 9999)).to.equal(false)
		end)
		it("only references defined enemies", function()
			for n = 1, 60 do
				for _, g in Waves.generate("endless", n).groups do
					expect(EnemyDefs.byId[g.enemy] ~= nil).to.equal(true)
					expect(g.count >= 1).to.equal(true)
				end
			end
		end)
		it("rejects invalid input", function()
			expect(function()
				Waves.generate("normal", 0)
			end).to.throw()
			expect(function()
				Waves.generate("nope", 1)
			end).to.throw("unknown mode")
		end)
	end)
end
