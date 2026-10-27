--[[
	폴리싱 Phase 4 콘텐츠 1단계: 등나무 회랑(구역 1개) · 반복 등장 중간 보스 풍향계 기사(패턴 4개) · 등불 2개
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Account = require(Shared.Game.Account)
	local BossDefs = require(Shared.Enemies.BossDefs)
	local Cosmetics = require(Shared.Game.Config.Cosmetics)
	local Layout = require(Shared.Game.Layout)
	local MobBrain = require(Shared.Enemies.MobBrain)
	local MobDefs = require(Shared.Enemies.MobDefs)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Strings = require(Shared.Game.Locale.Strings)
	local CombatSim = require(script.Parent.sim.CombatSim)
	local Fighter = require(Shared.Combat.Fighter)
	local Tuning = require(Shared.Game.Config.Tuning)

	local knight = MobDefs.byKey.weathervane_knight
	local DT = 1 / 30

	local function runKnight(mob, seconds, targets)
		local t, events = 0, {}
		while t < seconds do
			t += DT
			for _, e in MobBrain.step(mob, t, DT, targets) do
				table.insert(events, e)
			end
		end
		return events, t
	end

	describe("new zone and lanterns", function()
		it("adds the cloister zone and two lanterns (three in total) with names", function()
			expect(#Layout.lanterns).to.equal(3)
			expect(Layout.lanternById.cloister_lantern).to.be.ok()
			expect(Layout.lanternById.ante_lantern).to.be.ok()
			for _, spot in Layout.lanterns do
				expect(Strings.has(spot.zone)).to.equal(true)
			end
			expect(Strings.has("zone.cloister")).to.equal(true)
		end)

		it("the cloister lantern is near the entrance, its mobs are not next to it", function()
			local spot = Layout.lanternById.cloister_lantern
			expect(Layout.inBox(Layout.cloister, spot.x, spot.z)).to.equal(true)
			for _, m in Layout.mobs do
				if Layout.inBox(Layout.cloister, m.x, m.z) then
					local dx, dz = m.x - spot.x, m.z - spot.z
					expect(math.sqrt(dx * dx + dz * dz) > 16).to.equal(true)
					expect(Layout.inBox(m.bounds, m.x, m.z)).to.equal(true)
				end
			end
		end)

		it("the antechamber lantern sits before the fog gate, outside the arena", function()
			local spot = Layout.lanternById.ante_lantern
			expect(Layout.inBox(Layout.antechamber, spot.x, spot.z)).to.equal(true)
			expect(Layout.inArena(spot.x, spot.z)).to.equal(false)
			expect(spot.y).to.equal(Layout.UPPER_Y)
			expect(Layout.floorY(spot.x, spot.z)).to.equal(Layout.UPPER_Y)
			-- 보스 아레나 안에서는 쉴 수 없다(등불 손 닿는 거리 밖)
			local e = Layout.arenaEntry
			expect(Layout.nearestLantern(e.x, e.y, e.z)).to.equal(nil)
		end)

		it("the route visits the cloister branch, then the castle, then rests before the boss", function()
			local order = {}
			for i, step in Layout.route do
				order[step.id] = i
			end
			expect(order.cloister_lantern < order.mb1).to.equal(true)
			expect(order.mb1 < order.m1).to.equal(true)
			expect(order.clock_door < order.ante_lantern).to.equal(true)
			expect(order.ante_lantern < order.boss).to.equal(true)
		end)
	end)

	describe("weathervane knight (repeating mid-boss)", function()
		it("has at least three patterns, mixing yellow and red, all telegraphed long enough", function()
			expect(knight.miniBoss).to.equal(true)
			expect(#knight.attacks >= 3).to.equal(true)
			local colors = {}
			for _, attack in knight.attacks do
				colors[attack.color] = true
				expect(attack.windup >= BossDefs.MIN_WINDUP).to.equal(true)
				expect(Strings.has("pattern." .. attack.key)).to.equal(true)
				for _, hit in attack.hits do
					if attack.color == "red" then
						expect(hit.guardable or hit.parryable).to.equal(false)
					end
				end
			end
			expect(colors.yellow and colors.red).to.equal(true)
		end)

		it("picks attacks by distance: close sweeps, far lunges or feather volleys", function()
			local mob = MobBrain.new("mb", knight, 0, 0, 0)
			local close = MobBrain.chooseAttack(mob, 3, 0)
			expect(close.minRange <= 3 and close.maxRange >= 3).to.equal(true)
			local far = MobBrain.chooseAttack(mob, 20, 0)
			expect(far.key == "feather_volley").to.equal(true)
			expect(MobBrain.chooseAttack(mob, 40, 0)).to.equal(nil)
		end)

		it(
			"uses several different patterns in one fight, each with a telegraph and an imminent cue",
			function()
				local mob = MobBrain.new("mb", knight, 0, 0, 0)
				local seen, telegraphs, imminents = {}, 0, 0
				local events = runKnight(mob, 40, { { id = 1, x = 0, z = 5, alive = true } })
				for _, e in events do
					if e.kind == "telegraph" then
						telegraphs += 1
						seen[e.attack.key] = true
					elseif e.kind == "imminent" then
						imminents += 1
					end
				end
				local distinct = 0
				for _ in seen do
					distinct += 1
				end
				expect(distinct >= 2).to.equal(true)
				expect(imminents).to.equal(telegraphs)
			end
		)

		it("feather volley lands where the targets stood when it was telegraphed", function()
			local mob = MobBrain.new("mb", knight, 0, 0, 0)
			for _, attack in knight.attacks do
				mob.cooldowns[attack.key] = if attack.key == "feather_volley" then 0 else math.huge
			end
			local events = runKnight(mob, 3, { { id = 1, x = 0, z = 15, alive = true } })
			local mark
			for _, e in events do
				if e.kind == "hit" and e.attack.key == "feather_volley" then
					mark = e.marks[1]
				end
			end
			expect(mark).to.be.ok()
			expect(math.abs(mark.z - 15) < 0.01).to.equal(true)
		end)

		it("feather volley never marks players far away (other zones, through walls)", function()
			local mob = MobBrain.new("mb", knight, 0, 0, 0)
			for _, attack in knight.attacks do
				mob.cooldowns[attack.key] = if attack.key == "feather_volley" then 0 else math.huge
			end
			local events = runKnight(mob, 3, {
				{ id = 1, x = 0, z = 15, alive = true },
				{ id = 2, x = 100, z = 20, alive = true },
			})
			for _, e in events do
				if e.kind == "telegraph" then
					expect(#e.marks).to.equal(1)
					expect(math.abs(e.marks[1].z - 15) < 0.01).to.equal(true)
				end
			end
		end)

		it("tracks damage per attacker so a single chip hit can't claim the reward", function()
			local mob = MobBrain.new("mb", knight, 0, 0, 0)
			MobBrain.damage(mob, 5, 0, 1, "leech")
			MobBrain.damage(mob, 200, 0, 2, "fighter")
			expect(mob.damageBy.leech < knight.hp * Tuning.HELPER_MIN_DAMAGE_RATIO).to.equal(true)
			expect(mob.damageBy.fighter >= knight.hp * Tuning.HELPER_MIN_DAMAGE_RATIO).to.equal(true)
			MobBrain.reset(mob, 3, true)
			expect(next(mob.damageBy)).to.equal(nil)
		end)

		it("comes back after a rest (repeating), first-clear bonus only once per slot", function()
			local mob = MobBrain.new("mb", knight, 0, 0, 0)
			MobBrain.damage(mob, 99999, 0, 1, "p")
			expect(MobBrain.isAlive(mob)).to.equal(false)
			expect(MobBrain.reset(mob, 2)).to.equal(true)
			expect(MobBrain.isAlive(mob)).to.equal(true)
			expect(mob.body.hp).to.equal(knight.hp)
			local profile = ProfileTemplate.new()
			local slot = profile.slots[1]
			expect(Account.onMidbossCleared(profile, slot)).to.equal(true)
			expect(Account.onMidbossCleared(profile, slot)).to.equal(false)
			expect(slot.midbossKills).to.equal(2)
			expect(profile.cosmetics.owned["lantern:wind_flame"]).to.equal(true)
			expect(Cosmetics.isReward(Cosmetics.get("lantern", "wind_flame"))).to.equal(true)
		end)

		it("is a real fight for a first-timer but beatable at level 1 (simulated)", function()
			local wins, hits = 0, 0
			for seed = 1, 20 do
				local f = Fighter.new(Fighter.statsForLevel(1), 0)
				local r = CombatSim.fight(f, CombatSim.newSkill(CombatSim.profiles.novice), knight.key, {
					seed = seed,
					maxSeconds = 150,
				})
				if r.won then
					wins += 1
				end
				hits += r.hitsTaken
			end
			expect(wins / 20 >= 0.5).to.equal(true)
			expect(hits / 20 >= 6).to.equal(true)
		end)
	end)

	describe("profile v3 migration", function()
		it("old slots start without a mid-boss clear", function()
			local data = ProfileMigrations.prepare({
				version = 2,
				slots = { { level = 4, litLanterns = { gate_lantern = true }, lastLantern = "gate_lantern" } },
			})
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.slots[1].midbossCleared).to.equal(false)
			expect(data.slots[1].midbossKills).to.equal(0)
			expect(data.slots[1].level).to.equal(4)
		end)
	end)
end
