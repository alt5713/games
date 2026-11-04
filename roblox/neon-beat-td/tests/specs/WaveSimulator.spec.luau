return function()
	local ctx = Loader.new()
	local Path = ctx:shared("Sim/Path")
	local WaveSimulator = ctx:shared("Sim/WaveSimulator")
	local Waves = ctx:shared("Sim/Waves")

	local function newSim(mode, opts)
		local path = Path.new({ Vector3.new(0, 0, 0), Vector3.new(60, 0, 0) })
		local o = { path = path, modeId = mode or "normal", intermission = 2 }
		for k, v in opts or {} do
			o[k] = v
		end
		return WaveSimulator.new(o)
	end

	local function run(sim, seconds, dt)
		local all = {}
		local t = 0
		while t < seconds do
			for _, e in sim:step(dt or 0.05) do
				table.insert(all, e)
			end
			t += dt or 0.05
		end
		return all
	end

	local function count(events, kind)
		local n = 0
		for _, e in events do
			if e.type == kind then
				n += 1
			end
		end
		return n
	end

	describe("WaveSimulator", function()
		it("spawns every enemy of the wave", function()
			local sim = newSim(nil, { autoStart = false })
			sim:startNextWave()
			local events = run(sim, 30)
			expect(count(events, "spawn")).to.equal(Waves.enemyCount(Waves.generate("normal", 1)))
		end)

		it("leaking enemies reduce lives and clear the wave", function()
			local sim = newSim(nil, { autoStart = false })
			sim:startNextWave()
			local events = run(sim, 40)
			local n = Waves.enemyCount(Waves.generate("normal", 1))
			expect(count(events, "leak")).to.equal(n)
			expect(sim.lives).to.equal(100 - n)
			expect(count(events, "waveCleared")).to.equal(1)
			expect(sim.state).to.equal("intermission")
		end)

		it("auto-starts the next wave after intermission", function()
			local sim = newSim()
			sim:startNextWave()
			run(sim, 40)
			expect(sim.wave >= 2).to.equal(true)
		end)

		it("killing all enemies clears the wave without leaks", function()
			local sim = newSim(nil, { autoStart = false })
			sim:startNextWave()
			local leaks = 0
			for _ = 1, 600 do
				for _, e in sim:step(0.05) do
					if e.type == "leak" then
						leaks += 1
					end
				end
				for _, enemy in table.clone(sim.enemies) do
					sim:damage(enemy, 1e9)
				end
			end
			expect(leaks).to.equal(0)
			expect(sim.state).to.equal("intermission")
			expect(sim.totalKilled).to.equal(Waves.enemyCount(Waves.generate("normal", 1)))
		end)

		it("armor reduces damage and damage reports kills", function()
			local sim = newSim()
			local enemy = sim:_spawn({ enemy = "distortion_brute", hpMult = 1, speedMult = 1, wave = 1 })
			local dealt, killed = sim:damage(enemy, 10)
			expect(dealt).to.near(8)
			expect(killed).to.equal(false)
			local _, killed2 = sim:damage(enemy, 1000)
			expect(killed2).to.equal(true)
			expect(enemy.alive).to.equal(false)
			expect(sim:damage(enemy, 10)).to.equal(0) -- 이미 죽은 적
		end)

		it("slow is clamped, expires, and bosses are immune", function()
			local sim = newSim()
			local blob = sim:_spawn({ enemy = "static_blob", hpMult = 1, speedMult = 1, wave = 1 })
			sim:applySlow(blob, 0.01, 1)
			expect(blob.slowFactor).to.near(0.3)
			sim.state = "running"
			sim:step(1.1)
			expect(blob.slowFactor).to.equal(1)
			local boss = sim:_spawn({ enemy = "volume_king", hpMult = 1, speedMult = 1, wave = 1 })
			sim:applySlow(boss, 0.5, 5)
			expect(boss.slowFactor).to.equal(1)
		end)

		it("regenerating enemies heal over time", function()
			local sim = newSim()
			local wisp = sim:_spawn({ enemy = "glitch_wisp", hpMult = 1, speedMult = 1, wave = 1 })
			sim:damage(wisp, 20)
			local before = wisp.hp
			sim.state = "running"
			sim:step(1)
			expect(wisp.hp > before).to.equal(true)
		end)

		it("defeat when lives reach zero, revive restores", function()
			local sim = newSim("hard")
			sim.lives = 1
			sim:startNextWave()
			local events = run(sim, 40)
			expect(count(events, "defeat")).to.equal(1)
			expect(sim.state).to.equal("defeat")
			expect(sim:startNextWave()).to.equal(false)
			expect(sim:revive()).to.equal(true)
			expect(sim.lives).to.equal(math.ceil(sim.maxLives * 0.5))
			expect(sim:revive()).to.equal(false)
		end)

		it("victory after the final wave", function()
			local sim = newSim("normal", { intermission = 0.1 })
			sim:startNextWave()
			local victory = false
			for _ = 1, 20000 do
				for _, e in sim:step(0.1) do
					if e.type == "victory" then
						victory = true
					end
				end
				for _, enemy in table.clone(sim.enemies) do
					sim:damage(enemy, 1e12)
				end
				if sim:isOver() then
					break
				end
			end
			expect(victory).to.equal(true)
			expect(sim.wave).to.equal(20)
		end)

		it("early start only after spawns finish and flags early", function()
			local sim = newSim(nil, { autoStart = false })
			sim:startNextWave()
			local ok = sim:startNextWave()
			expect(ok).to.equal(false)
			run(sim, 12)
			if #sim.enemies > 0 then
				local ok2, early = sim:startNextWave()
				expect(ok2).to.equal(true)
				expect(early).to.equal(true)
			end
		end)

		it("respects the max enemy cap", function()
			local sim = newSim("endless", { maxEnemies = 5 })
			sim.wave = 30
			sim:startNextWave()
			run(sim, 10, 0.05)
			expect(#sim.enemies <= 5).to.equal(true)
		end)
	end)
end
