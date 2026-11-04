return function()
	-- Phase 4 진행 밸런스: Config/Balance 한곳 모음 + 곡선 모양 + 첫 15분 페이싱 목표
	local ctx = Loader.new()
	local Balance = ctx:shared("Config/Balance")
	local ModeDefs = ctx:shared("Sim/ModeDefs")
	local UnitDefs = ctx:shared("Units/UnitDefs")
	local EnemyDefs = ctx:shared("Sim/EnemyDefs")
	local Waves = ctx:shared("Sim/Waves")
	local Quests = ctx:shared("Meta/Quests")
	local Summon = ctx:shared("Meta/Summon")
	local Evolution = ctx:shared("Meta/Evolution")
	local Profile = ctx:shared("Meta/Profile")
	local Onboarding = ctx:shared("Meta/Onboarding")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local Pacing = ctx:shared("Sim/Pacing")

	describe("Balance config is the single source", function()
		it("modes, enemies, units and economy read from Balance", function()
			expect(ModeDefs).to.equal(Balance.MODES)
			for _, e in EnemyDefs.list do
				local b = Balance.ENEMIES[e.id]
				expect(b).to.be.ok()
				expect(e.hp).to.equal(b.hp)
				expect(e.reward).to.equal(b.reward)
				expect(e.speed).to.equal(b.speed)
			end
			for _, def in UnitDefs.list do
				local b = Balance.UNITS[def.id]
				expect(def.levels[1].cost).to.equal(b.cost)
				expect(def.placementLimit).to.equal(b.placementLimit)
				for lvl = 2, Balance.LEVEL.MAX do
					expect(def.levels[lvl].cost).to.equal(Balance.upgradeCost(b.cost, lvl))
				end
			end
			expect(Quests.DAILY_REWARDS).to.equal(Balance.ECONOMY.DAILY_REWARDS)
			expect(Quests.POOL).to.equal(Balance.ECONOMY.QUEST_POOL)
			expect(Summon.banners.standard.costOne).to.equal(Balance.ECONOMY.SUMMON_ONE)
			expect(Evolution.requirements).to.equal(Balance.ECONOMY.EVOLUTION)
			expect(Profile.STARTING_GEMS).to.equal(Balance.ECONOMY.STARTING_GEMS)
			expect(Onboarding.FINISH_GEMS).to.equal(Balance.ECONOMY.TUTORIAL_GEMS)
			expect(Balance.EXAMPLE_DATA).to.equal(true)
		end)
		it("every source module points at Config/Balance instead of literal numbers", function()
			local sources = Loader.sources()
			for _, rel in
				{
					"Sim/ModeDefs",
					"Sim/Waves",
					"Sim/EnemyDefs",
					"Units/UnitDefs",
					"Meta/Quests",
					"Meta/Summon",
					"Meta/Evolution",
				}
			do
				local src = sources["./src/shared/" .. rel .. ".luau"]
				expect(src).to.be.ok()
				expect(string.find(src, "Config.Balance", 1, true) ~= nil).to.equal(true)
			end
		end)
	end)

	describe("Curve shapes", function()
		it("enemy HP, counts and clear bonus never shrink as waves go up", function()
			for _, modeId in { "normal", "hard", "endless" } do
				local prevHp, prevCount, prevBonus = 0, 0, 0
				for n = 1, 40 do
					if modeId ~= "endless" and n > (ModeDefs[modeId].totalWaves :: number) then
						break
					end
					local w = Waves.generate(modeId, n)
					local count = Waves.enemyCount(w)
					expect(w.hpMult >= prevHp).to.equal(true)
					expect(w.clearBonus > prevBonus).to.equal(true)
					-- 보스 웨이브 다음은 보스만큼 줄어들 수 있다
					local bossCount = if (n - 1) % Balance.WAVE.BOSS_EVERY == 0 and n > 1 then 2 else 0
					expect(count >= prevCount - bossCount).to.equal(true)
					prevHp, prevCount, prevBonus = w.hpMult, count, w.clearBonus
				end
			end
		end)
		it("upgrades cost more each level and always add damage (or income)", function()
			for _, def in UnitDefs.list do
				for lvl = 2, UnitDefs.MAX_LEVEL do
					local a, b = def.levels[lvl - 1], def.levels[lvl]
					if lvl > 2 then
						expect(b.cost > a.cost).to.equal(true)
					end
					expect(b.damage >= a.damage and b.income >= a.income).to.equal(true)
					expect(b.damage > a.damage or b.income > a.income).to.equal(true)
					expect(b.cooldown <= a.cooldown).to.equal(true)
				end
			end
		end)
		it("the first upgrade is cheaper than placing the unit (small, frequent decisions)", function()
			for _, def in UnitDefs.list do
				expect(def.levels[2].cost < def.levels[1].cost).to.equal(true)
			end
		end)
		it(
			"mid-wave bonus is a share of the clear bonus, boss shards never exceed the boss reward",
			function()
				for n = 1, 25 do
					local clear = Balance.clearBonus("normal", n)
					local mid = Balance.midBonus("normal", n)
					expect(mid > 0 and mid < clear).to.equal(true)
				end
				local boss = EnemyDefs.byId.volume_king
				expect(Balance.WAVE.BOSS_SHARDS * Balance.WAVE.BOSS_SHARD_VOLTS < boss.reward).to.equal(true)
			end
		)
		it("a boss pays exactly its reward in total: shards at 75/50/25% plus the kill", function()
			local m = MatchFactory.create("neon_avenue", "normal", { { userId = 1, loadout = {} } })
			local owner = m.players[1]
			local boss = { hp = 1000, maxHp = 1000, def = EnemyDefs.byId.volume_king, distance = 30 }
			local before = owner.volts
			boss.hp = 800
			expect(m:_bossShards(boss, owner, false)).to.equal(0) -- 아직 75% 위
			boss.hp = 740
			expect(m:_bossShards(boss, owner, false)).to.equal(Balance.WAVE.BOSS_SHARD_VOLTS)
			boss.hp = 100 -- 한 번에 두 칸 넘음
			expect(m:_bossShards(boss, owner, false)).to.equal(3 * Balance.WAVE.BOSS_SHARD_VOLTS)
			boss.hp = 0
			local paid = m:_bossShards(boss, owner, true)
			expect(paid).to.equal(3 * Balance.WAVE.BOSS_SHARD_VOLTS)
			-- 처치 때 주는 나머지
			owner.volts += boss.def.reward - paid
			expect(owner.volts - before).to.equal(boss.def.reward)
		end)
	end)

	describe("New-player pacing (first 15 minutes)", function()
		it(
			"never leaves a new player more than 90s without something to do, and no difficulty wall",
			function()
				local r =
					Pacing.run({ minutes = Balance.PACING.MIN_MINUTES, maps = { "neon_avenue" }, seed = 7 })
				local v = Pacing.violations(r)
				if #v > 0 then
					error(table.concat(v, "\n"))
				end
				expect(r.maxIdle <= Balance.PACING.MAX_IDLE_SECONDS).to.equal(true)
				expect(r.maxPurchaseIdle <= Balance.PACING.MAX_PURCHASE_GAP).to.equal(true)
				expect(#r.matches >= 1).to.equal(true)
				expect(r.matches[1].maxWaveLifeLoss <= Balance.PACING.MAX_WAVE_LIFE_LOSS).to.equal(true)
				expect(r.lobbyActions >= 1).to.equal(true) -- 출석 받기
			end
		)
		it("is deterministic for the same seed", function()
			local a = Pacing.run({ minutes = 3, seed = 3 })
			local b = Pacing.run({ minutes = 3, seed = 3 })
			expect(a.maxIdle).to.equal(b.maxIdle)
			expect(#a.timeline).to.equal(#b.timeline)
		end)
		it("flags long gaps and walls in a report", function()
			local bad = {
				minutes = 15,
				maxIdle = 200,
				maxPurchaseIdle = 300,
				gaps = {},
				matches = {
					{
						index = 1,
						mapId = "x",
						won = false,
						waves = 3,
						seconds = 100,
						maxWaveLifeLoss = 0.6,
						worstWave = 3,
						gems = 0,
					},
				},
				summons = 0,
				lobbyActions = 0,
				timeline = {},
			}
			expect(#Pacing.violations(bad)).to.equal(3)
		end)
	end)
end
