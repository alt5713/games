return function()
	local ctx = Loader.new()
	local MatchState = ctx:shared("Match/MatchState")
	local Path = ctx:shared("Sim/Path")
	local UnitDefs = ctx:shared("Units/UnitDefs")
	local Waves = ctx:shared("Sim/Waves")

	local function newMatch(mode, players)
		local area = {
			bounds = { minX = -10, maxX = 110, minZ = -30, maxZ = 30 },
			path = Path.new({ Vector3.new(0, 0, 0), Vector3.new(100, 0, 0) }),
			pathWidth = 6,
		}
		return MatchState.new({
			area = area,
			modeId = mode or "normal",
			intermission = 3,
			players = players or {
				{
					userId = 1,
					loadout = {
						{ defId = "kick_drummer", evolved = false },
						{ defId = "chorus_angel", evolved = false },
						{ defId = "prism_diva", evolved = true },
					},
				},
				{ userId = 2, loadout = { { defId = "hihat_sprite", evolved = false } } },
			},
		})
	end

	local function run(m, seconds)
		local events = {}
		local t = 0
		while t < seconds do
			for _, e in m:tick(0.1) do
				table.insert(events, e)
			end
			t += 0.1
		end
		return events
	end

	describe("MatchState commands", function()
		it("places a unit and deducts its cost", function()
			local m = newMatch()
			local ok, unit = m:place(1, 1, 20, 8)
			expect(ok).to.equal(true)
			expect(unit.def.id).to.equal("kick_drummer")
			expect(m.players[1].volts).to.equal(600 - UnitDefs.byId.kick_drummer.levels[1].cost)
		end)

		it("rejects invalid slots, unknown players and bad positions", function()
			local m = newMatch()
			expect(select(2, m:place(1, 9, 20, 8))).to.equal("bad_slot")
			expect(select(2, m:place(1, 1.5, 20, 8))).to.equal("bad_slot")
			expect(select(2, m:place(1, "1", 20, 8))).to.equal("bad_slot")
			expect(select(2, m:place(99, 1, 20, 8))).to.equal("no_player")
			expect(select(2, m:place(1, 1, 20, 0))).to.equal("on_path")
			expect(select(2, m:place(1, 1, 0 / 0, 8))).to.equal("bad_position")
			expect(m.players[1].volts).to.equal(600) -- 실패 시 차감 없음
		end)

		it("rejects placement without enough volts", function()
			local m = newMatch()
			expect(select(2, m:place(1, 3, 20, 8))).to.equal("not_enough") -- 1500 > 600
		end)

		it("enforces per-unit placement limit and global cap", function()
			local m = newMatch()
			m.players[1].volts = 1e6
			local placed = 0
			for i = 1, 10 do
				if m:place(1, 2, i * 8, 15) then
					placed += 1
				end
			end
			expect(placed).to.equal(UnitDefs.byId.chorus_angel.placementLimit)
			expect(select(2, m:place(1, 2, 90, -15))).to.equal("placement_limit")
		end)

		it("upgrade and sell are owner-only", function()
			local m = newMatch()
			local _, unit = m:place(1, 1, 20, 8)
			expect(select(2, m:upgrade(2, unit.id))).to.equal("not_owner")
			expect(select(2, m:sell(2, unit.id))).to.equal("not_owner")
			expect(select(2, m:setTargeting(2, unit.id, "last"))).to.equal("not_owner")
			expect(select(2, m:upgrade(1, 12345))).to.equal("bad_unit")
			expect(select(2, m:upgrade(1, "1"))).to.equal("bad_unit")
		end)

		it("upgrades until max level and refunds on sell", function()
			local m = newMatch()
			m.players[1].volts = 1e6
			local _, unit = m:place(1, 1, 20, 8)
			for _ = 2, UnitDefs.MAX_LEVEL do
				expect(m:upgrade(1, unit.id)).to.equal(true)
			end
			expect(select(2, m:upgrade(1, unit.id))).to.equal("max_level")
			local before = m.players[1].volts
			local ok, refund = m:sell(1, unit.id)
			expect(ok).to.equal(true)
			expect(refund).to.equal(UnitDefs.sellValue(unit.def, UnitDefs.MAX_LEVEL))
			expect(m.players[1].volts).to.equal(before + refund)
			expect(#m.units).to.equal(0)
		end)

		it("validates targeting modes", function()
			local m = newMatch()
			local _, unit = m:place(1, 1, 20, 8)
			expect(m:setTargeting(1, unit.id, "strongest")).to.equal(true)
			expect(select(2, m:setTargeting(1, unit.id, "hax"))).to.equal("bad_mode")
		end)
	end)

	describe("MatchState simulation", function()
		it("units kill enemies and owners earn volts", function()
			local m = newMatch()
			m.players[1].volts = 1e5
			for i = 1, 6 do
				m:place(1, 1, 10 + i * 12, 6)
			end
			m:startWave(1)
			run(m, 40)
			expect(m.players[1].kills > 0).to.equal(true)
			expect(m.sim.totalLeaked).to.equal(0)
			expect(m.wavesCleared >= 1).to.equal(true)
		end)

		it("wave clear pays every player and farms pay owners", function()
			local m = newMatch()
			m.players[1].volts = 1e5
			m:place(1, 2, 50, 15)
			local v1, v2 = m.players[1].volts, m.players[2].volts
			m.sim.lives = 1e6
			m:startWave(1)
			-- 첫 웨이브가 클리어될 때까지
			while m.wavesCleared == 0 do
				m:tick(0.1)
			end
			local bonus = Waves.generate("normal", 1).clearBonus
			expect(m.players[2].volts).to.equal(v2 + bonus)
			expect(m.players[1].volts).to.equal(v1 + bonus + UnitDefs.byId.chorus_angel.levels[1].income)
		end)

		it("early start pays a bonus to everyone", function()
			local m = newMatch()
			m:startWave(1)
			while m.sim:spawnsPending() do
				m:tick(0.1)
			end
			if #m.sim.enemies > 0 then
				local bonus = m:earlyBonus()
				local before = m.players[2].volts
				expect(m:startWave(2)).to.equal(true)
				expect(m.players[2].volts).to.equal(before + bonus)
			end
		end)

		it("2x speed advances the simulation twice as fast", function()
			local a, b = newMatch(), newMatch()
			b:setSpeed(2)
			a:startWave(1)
			b:startWave(1)
			a:tick(0.5)
			b:tick(0.5)
			expect(b.elapsed).to.near(a.elapsed * 2, 1e-6)
		end)

		it("defeat opens a revive window; revive resumes, timeout ends the match", function()
			local m = newMatch("hard")
			m.sim.lives = 1
			m:startWave(1)
			for _ = 1, 400 do
				m:tick(0.1)
				if m.status ~= "playing" then
					break
				end
			end
			expect(m.status).to.equal("reviveWindow")
			expect(m:revive()).to.equal(true)
			expect(m.status).to.equal("playing")
			m.sim.lives = 1
			local over = false
			for _ = 1, 3000 do
				for _, e in m:tick(0.1) do
					if e.type == "matchOver" then
						over = true
					end
				end
				if over then
					break
				end
			end
			expect(over).to.equal(true)
			expect(m.status).to.equal("defeat")
			expect(m:revive()).to.equal(false)
		end)

		it("revive window counts real time even at 2x speed", function()
			local m = newMatch("hard")
			m:setSpeed(2)
			m.sim.lives = 1
			m:startWave(1)
			for _ = 1, 400 do
				m:tick(0.1)
				if m.status ~= "playing" then
					break
				end
			end
			expect(m.status).to.equal("reviveWindow")
			for _ = 1, 140 do
				m:tick(0.1) -- 실제 14초
			end
			expect(m.status).to.equal("reviveWindow")
			for _ = 1, 15 do
				m:tick(0.1)
			end
			expect(m.status).to.equal("defeat")
		end)

		it("commands are rejected after the match ends", function()
			local m = newMatch()
			m.status = "defeat"
			expect(select(2, m:place(1, 1, 20, 8))).to.equal("match_over")
		end)

		it("result gems depend on waves cleared and victory", function()
			local m = newMatch()
			m.wavesCleared = 5
			expect(m:resultGems()).to.equal(10)
			m.status = "victory"
			m.wavesCleared = 20
			expect(m:resultGems()).to.equal(100)
		end)

		it("disconnected players cannot act but their units stay", function()
			local m = newMatch()
			m:place(1, 1, 20, 8)
			m:removePlayer(1)
			expect(select(2, m:place(1, 1, 40, 8))).to.equal("no_player")
			expect(#m.units).to.equal(1)
		end)
	end)
end
