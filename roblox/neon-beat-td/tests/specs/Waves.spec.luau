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
		it("scales enemy HP with party size (co-op)", function()
			expect(Waves.partyHpMultiplier(1)).to.equal(1)
			expect(Waves.partyHpMultiplier(4) > Waves.partyHpMultiplier(2)).to.equal(true)
			expect(Waves.partyHpMultiplier(4) < 4).to.equal(true) -- 자원(×4)보다는 덜 늘린다
			expect(Waves.partyHpMultiplier(99)).to.equal(Waves.partyHpMultiplier(4))
		end)
	end)

	describe("Wave start", function()
		local WaveSimulator = ctx:shared("Sim/WaveSimulator")
		local Path = ctx:shared("Sim/Path")
		it("the first wave starts automatically after the prep time", function()
			local sim = WaveSimulator.new({
				path = Path.new({ Vector3.new(0, 0, 0), Vector3.new(100, 0, 0) }),
				modeId = "normal",
			})
			expect(sim.state).to.equal("intermission")
			for _ = 1, (WaveSimulator.FIRST_WAVE_DELAY + 1) * 20 do
				sim:step(1 / 20)
			end
			expect(sim.wave).to.equal(1)
		end)
		it("party size multiplies spawned HP", function()
			local path = Path.new({ Vector3.new(0, 0, 0), Vector3.new(100, 0, 0) })
			local solo = WaveSimulator.new({ path = path, modeId = "normal", autoStart = false })
			local four =
				WaveSimulator.new({ path = path, modeId = "normal", autoStart = false, partySize = 4 })
			solo:startNextWave()
			four:startNextWave()
			solo:step(0.01)
			four:step(0.01)
			expect(four.enemies[1].maxHp > solo.enemies[1].maxHp * 2).to.equal(true)
		end)
	end)
end
