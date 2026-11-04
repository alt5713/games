--[[
	품질 Phase 4: 진행 곡선(Config/Curves·Game/Difficulty)과 첫 30분 막힘 검사(시뮬레이션), 등불의 응원(Game/Cheer)
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local BossDefs = require(Shared.Enemies.BossDefs)
	local Cheer = require(Shared.Game.Cheer)
	local CombatSim = require(script.Parent.sim.CombatSim)
	local Curves = require(Shared.Game.Config.Curves)
	local Difficulty = require(Shared.Game.Difficulty)
	local Fighter = require(Shared.Combat.Fighter)
	local Lantern = require(Shared.Game.Lantern)
	local Layout = require(Shared.Game.Layout)
	local Progression = require(script.Parent.sim.Progression)
	local Strings = require(Shared.Game.Locale.Strings)
	local Tuning = require(Shared.Game.Config.Tuning)

	local RUNS = 40

	describe("cost / income / difficulty curves (no sudden walls)", function()
		it("level cost comes from one place and grows smoothly", function()
			for level = 1, Tuning.MAX_LEVEL - 1 do
				expect(Lantern.levelCost(level)).to.equal(Curves.levelCost(level))
				if level > 1 then
					expect(Curves.levelCost(level) > Curves.levelCost(level - 1)).to.equal(true)
				end
			end
			expect(Difficulty.maxCostJump() <= Curves.MAX_COST_JUMP).to.equal(true)
			expect(Curves.totalCost(3)).to.equal(Curves.levelCost(1) + Curves.levelCost(2))
		end)

		it("every zone on the way has a threat, embers and a lantern; the boss is last", function()
			local rows = Difficulty.zones()
			expect(#rows >= 5).to.equal(true)
			expect(rows[#rows].zone).to.equal("zone.arena")
			for _, row in rows do
				expect(Strings.has(row.zone)).to.equal(true)
				expect(row.threat > 0).to.equal(true)
				expect(Layout.lanternById[row.lantern]).to.be.ok()
				if row.zone ~= "zone.arena" then
					expect(row.embers > 0).to.equal(true)
				end
			end
		end)

		it(
			"a new zone is never more than MAX_DIFFICULTY_JUMP harder than the hardest one before it",
			function()
				-- "벽" = 지금까지 만난 가장 센 적보다 갑자기 몇 배 센 적. 보스는 바로 앞 등불·응원·전용 검사(balance.spec)로 따로 본다.
				local peak = nil
				for _, row in Difficulty.zones() do
					if row.zone ~= "zone.arena" then
						if peak and row.branch == nil then
							expect(row.threat / peak <= Curves.MAX_DIFFICULTY_JUMP).to.equal(true)
						end
						peak = math.max(peak or 0, row.threat)
					end
				end
				-- 보스 바로 앞에는 등불이 있다(다시 도전하는 길이 짧다)
				local rows = Difficulty.zones()
				expect(rows[#rows].lantern).to.equal("ante_lantern")
				-- 한 방 피해: 잡몹·중간 보스는 레벨 1 체력의 1/4 이하, 보스는 40% 이하(레벨 1 이어도 세 번은 버팀)
				local hp1 = Fighter.statsForLevel(1).maxHp
				for _, row in Difficulty.zones() do
					local cap = if row.zone == "zone.arena" then hp1 * 0.4 else hp1 / 4
					expect(row.maxHit <= cap).to.equal(true)
				end
			end
		)

		it("lanterns are close enough: the walk back to dropped embers is short everywhere", function()
			for _, row in Difficulty.zones() do
				expect(row.walk <= Curves.MAX_LANTERN_WALK).to.equal(true)
				-- 걷는 속도로 20초 안
				expect(row.walk / Tuning.WALK_SPEED <= 20).to.equal(true)
			end
			expect(Tuning.SHADOW_PICKUP_RADIUS >= 5).to.equal(true)
		end)

		it("the boss always leaves a breather between attacks, even in phase 2", function()
			local gap1, gap2 = Difficulty.bossMinGap(1), Difficulty.bossMinGap(2)
			expect(gap1 >= gap2).to.equal(true)
			-- 처음 해 보는 아이: 구르기(0.6초)가 끝나고 반응(0.45초)할 시간보다 길거나 같다
			expect(gap2 + BossDefs.MIN_WINDUP >= Tuning.ROLL_DURATION + CombatSim.profiles.novice.reaction).to.equal(
				true
			)
			expect(gap2 >= 0.9).to.equal(true)
		end)
	end)

	describe("lantern cheer (free help after repeated naps in one place)", function()
		it("starts after CHEER.start naps in the same zone, caps at maxLevel, resets on progress", function()
			local c = Cheer.new()
			local leveled = false
			for _ = 1, Curves.CHEER.start - 1 do
				leveled = Cheer.onSleep(c, "zone.arena")
			end
			expect(leveled).to.equal(false)
			expect(Cheer.level(c)).to.equal(0)
			expect(Cheer.onSleep(c, "zone.arena")).to.equal(true)
			expect(Cheer.level(c)).to.equal(1)
			for _ = 1, 10 do
				Cheer.onSleep(c, "zone.arena")
			end
			expect(Cheer.level(c)).to.equal(Curves.CHEER.maxLevel)
			Cheer.onSleep(c, "zone.cloister") -- 다른 구역이면 처음부터
			expect(Cheer.level(c)).to.equal(0)
			Cheer.onSleep(c, "zone.cloister")
			Cheer.onProgress(c)
			expect(c.sleeps).to.equal(0)
		end)

		it("only potions and a bit of HP — never attack, stamina or rewards", function()
			local base = Fighter.statsForLevel(3)
			local boosted = Cheer.stats(Curves.CHEER.maxLevel, base)
			expect(boosted.maxStamina).to.equal(base.maxStamina)
			expect(boosted.maxFlasks).to.equal(
				base.maxFlasks + Curves.CHEER.maxLevel * Curves.CHEER.flasksPerLevel
			)
			expect(boosted.maxHp > base.maxHp and boosted.maxHp <= base.maxHp * 1.3).to.equal(true)
			local same = Cheer.stats(0, base)
			expect(same.maxHp).to.equal(base.maxHp)
			expect(Cheer.stats(99, base).maxFlasks).to.equal(boosted.maxFlasks) -- 상한
			for key in boosted do
				expect(key == "maxHp" or key == "maxStamina" or key == "maxFlasks").to.equal(true)
			end
			expect(Strings.has("msg.cheer")).to.equal(true)
		end)

		it("zones are recognised from positions (used to count naps per place)", function()
			expect(Layout.zoneAt(Layout.arena.x, Layout.arena.z)).to.equal("zone.arena")
			expect(Layout.zoneAt(-80, 0)).to.equal("zone.cloister")
			expect(Layout.zoneAt(0, 60)).to.equal("zone.corridor")
			expect(Layout.zoneAt(0, 130)).to.equal("zone.stairs")
			expect(Layout.zoneAt(0, 0)).to.equal("zone.courtyard")
			for _, m in Layout.mobs do
				expect(Strings.has(Layout.zoneAt(m.x, m.z))).to.equal(true)
			end
		end)
	end)

	describe("first 30 minutes (simulation, " .. RUNS .. " runs per skill)", function()
		local results = {}
		local function runs(profile)
			if results[profile] == nil then
				local list = {}
				for seed = 1, RUNS do
					table.insert(list, Progression.run(profile, seed * 104729, Curves.TARGETS.minutes))
				end
				results[profile] = list
			end
			return results[profile]
		end

		it("nobody gets stuck: no one naps more than 5 times in the same zone", function()
			for _, profile in { "novice", "average", "skilled" } do
				for _, r in runs(profile) do
					expect(r.maxZoneDeaths <= Curves.TARGETS.maxSleepsPerZone).to.equal(true)
				end
			end
		end)

		it(
			"a child who has never played reaches the first boss every time, half within 10 minutes",
			function()
				local times = {}
				for _, r in runs("novice") do
					expect(r.milestones.first_boss_attempt ~= nil).to.equal(true)
					table.insert(times, r.milestones.first_boss_attempt)
				end
				table.sort(times)
				expect(times[math.ceil(#times / 2)] <= Curves.TARGETS.reachFirstBossMedianSeconds).to.equal(
					true
				)
			end
		)

		it("and beats it within 30 minutes (≥ 90%), skilled players almost always faster", function()
			local cleared = 0
			for _, r in runs("novice") do
				if r.bossWon then
					cleared += 1
				end
			end
			expect(cleared / RUNS >= Curves.TARGETS.noviceClear30).to.equal(true)
			local skilledClear = 0
			for _, r in runs("skilled") do
				if r.bossWon then
					skilledClear += 1
				end
			end
			expect(skilledClear / RUNS >= 0.95).to.equal(true)
		end)
	end)
end
