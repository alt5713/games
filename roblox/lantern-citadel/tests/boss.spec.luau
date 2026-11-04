return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local BossBrain = require(Shared.Enemies.BossBrain)
	local BossDefs = require(Shared.Enemies.BossDefs)
	local Geometry = require(Shared.Combat.Geometry)
	local MobBrain = require(Shared.Enemies.MobBrain)
	local MobDefs = require(Shared.Enemies.MobDefs)

	local DT = 1 / 30

	local function newBoss(seed)
		return BossBrain.new({ x = 0, z = 0, yaw = 0, seed = seed or 7 })
	end

	-- 보스를 now 부터 seconds 동안 돌리며 이벤트를 모은다.
	local function run(boss, now, seconds, targets)
		local events = {}
		local t = now
		while t < now + seconds do
			t += DT
			for _, e in BossBrain.step(boss, t, DT, targets) do
				e.t = t
				table.insert(events, e)
			end
		end
		return events, t
	end

	local function find(events, kind)
		for _, e in events do
			if e.kind == kind then
				return e
			end
		end
		return nil
	end

	local near = { { id = 1, x = 0, z = -6, alive = true } }

	describe("boss pattern data", function()
		it(
			"has at least 5 patterns in each phase and every pattern has a telegraph and a punish window",
			function()
				local perPhase = { 0, 0 }
				for _, p in BossDefs.patterns do
					for _, phase in p.phases do
						perPhase[phase] += 1
					end
					expect(p.windup >= 0.5).to.equal(true)
					expect(p.recover >= 0.8).to.equal(true)
					expect(#p.hits >= 1).to.equal(true)
					expect(p.color == "yellow" or p.color == "red").to.equal(true)
					for _, hit in p.hits do
						-- 빨강(막기 불가)은 쳐낼 수도 없어야 한다(아이도 읽을 수 있는 색 규칙)
						if p.color == "red" then
							expect(hit.guardable).to.equal(false)
							expect(hit.parryable).to.equal(false)
						end
						expect(hit.at <= p.active).to.equal(true)
					end
				end
				expect(perPhase[1] >= 5).to.equal(true)
				expect(perPhase[2] >= 7).to.equal(true)
			end
		)
	end)

	describe("boss state machine", function()
		it("stays dormant until woken, then plays an intro", function()
			local boss = newBoss()
			local events = run(boss, 0, 1, near)
			expect(#events).to.equal(0)
			expect(boss.state).to.equal("dormant")
			BossBrain.wake(boss, 1)
			expect(boss.state).to.equal("intro")
			-- 등장 중에는 맞지 않는다
			expect(BossBrain.damage(boss, 50, 0, 1.5).dealt).to.equal(0)
			run(boss, 1, BossDefs.INTRO_TIME + 0.1, near)
			expect(boss.state ~= "intro").to.equal(true)
		end)

		it("always telegraphs before it hits, with the windup as the dodge window", function()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			local events = run(boss, 0, 30, near)
			local lastTelegraph = nil
			local hits = 0
			for _, e in events do
				if e.kind == "telegraph" then
					lastTelegraph = e
					expect(e.duration >= 0.5).to.equal(true)
				elseif e.kind == "hit" then
					hits += 1
					expect(lastTelegraph ~= nil).to.equal(true)
					expect(lastTelegraph.pattern.key).to.equal(e.pattern.key)
					expect(e.t - lastTelegraph.t >= lastTelegraph.duration - DT * 1.5).to.equal(true)
				end
			end
			expect(hits > 3).to.equal(true)
		end)

		it("follows windup → active → recover → idle", function()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			local seen = {}
			local order = {}
			local t = 0
			while t < 20 do
				t += DT
				BossBrain.step(boss, t, DT, near)
				if order[#order] ~= boss.state then
					table.insert(order, boss.state)
				end
				seen[boss.state] = true
			end
			local text = table.concat(order, ">")
			expect(text:find("windup>active>recover>idle", 1, true) ~= nil).to.equal(true)
		end)

		it("chooses only patterns that fit the distance (charge when far)", function()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			local far = { { id = 1, x = 0, z = -30, alive = true } }
			local events = run(boss, 0, BossDefs.INTRO_TIME + 1, far)
			local tele = find(events, "telegraph")
			expect(tele).to.be.ok()
			expect(tele.pattern.minRange >= 12).to.equal(true)
		end)

		it("is deterministic for the same seed and different across seeds", function()
			local function sequence(seed)
				local boss = newBoss(seed)
				BossBrain.wake(boss, 0)
				local keys = {}
				for _, e in run(boss, 0, 40, near) do
					if e.kind == "telegraph" then
						table.insert(keys, e.pattern.key)
					end
				end
				return table.concat(keys, ",")
			end
			expect(sequence(3)).to.equal(sequence(3))
			local differs = false
			for seed = 4, 12 do
				if sequence(seed) ~= sequence(3) then
					differs = true
				end
			end
			expect(differs).to.equal(true)
		end)

		it("locks its aim late in the windup so a side-step makes it miss", function()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			run(boss, 0, BossDefs.INTRO_TIME + 0.05, near)
			local pattern = BossDefs.byKey.gear_slam
			boss.state = "idle"
			boss.stateEnd = 0
			-- 내려찍기를 강제로 시작
			boss.cooldowns = {}
			for _, p in BossDefs.patterns do
				if p.key ~= "gear_slam" then
					boss.cooldowns[p.key] = math.huge
				end
			end
			local t = BossDefs.INTRO_TIME + 0.1
			BossBrain.step(boss, t, DT, near)
			expect(boss.pattern.key).to.equal(pattern.key)
			-- windup 의 마지막 30% 에 옆으로 피함
			local dodged = { { id = 1, x = 9, z = -6, alive = true } }
			local lockAt = t + pattern.windup * pattern.trackUntil + 0.05
			local hitEvent = nil
			while t < lockAt + 1 do
				t += DT
				local targets = if t < lockAt then near else dodged
				for _, e in BossBrain.step(boss, t, DT, targets) do
					if e.kind == "hit" then
						hitEvent = e
					end
				end
			end
			expect(hitEvent).to.be.ok()
			expect(Geometry.contains(hitEvent.hit.shape, hitEvent.x, hitEvent.z, hitEvent.yaw, 0, -6)).to.equal(
				true
			)
			expect(Geometry.contains(hitEvent.hit.shape, hitEvent.x, hitEvent.z, hitEvent.yaw, 9, -6, 1)).to.equal(
				false
			)
		end)

		it("staggers when poise breaks and takes a critical hit", function()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			run(boss, 0, BossDefs.INTRO_TIME + 0.1, near)
			local now = BossDefs.INTRO_TIME + 0.2
			local hits = 0
			while boss.state ~= "stagger" and hits < 20 do
				BossBrain.damage(boss, 1, 24, now)
				hits += 1
			end
			expect(boss.state).to.equal("stagger")
			local crit = BossBrain.damage(boss, 10, 0, now + 0.1)
			expect(crit.critical).to.equal(true)
			local events, t = run(boss, now, BossDefs.STAGGER_TIME + 0.1, near)
			expect(find(events, "stagger")).to.be.ok() -- damage 때 쌓인 이벤트는 다음 step 이 돌려준다
			expect(boss.state ~= "stagger").to.equal(true)
			expect(t > now).to.equal(true)
		end)

		it("a parry interrupts an active attack and opens a critical", function()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			local t = 0
			while boss.state ~= "active" and t < 20 do
				t += DT
				BossBrain.step(boss, t, DT, near)
			end
			expect(boss.state).to.equal("active")
			expect(BossBrain.parried(boss, t)).to.equal(true)
			expect(boss.state).to.equal("stagger")
			expect(boss.body.critReady).to.equal(true)
			-- 대기 중에는 쳐내기가 의미 없다
			local idle = newBoss()
			expect(BossBrain.parried(idle, 0)).to.equal(false)
		end)
	end)

	describe("phase transition", function()
		local function awake()
			local boss = newBoss()
			BossBrain.wake(boss, 0)
			run(boss, 0, BossDefs.INTRO_TIME + 0.1, near)
			return boss, BossDefs.INTRO_TIME + 0.2
		end

		it("enters a protected transition at half health and comes back in phase 2", function()
			local boss, now = awake()
			local maxHp = boss.body.maxHp
			BossBrain.damage(boss, maxHp * 0.49, 0, now)
			expect(boss.phase).to.equal(1)
			expect(boss.state ~= "transition").to.equal(true)
			BossBrain.damage(boss, maxHp * 0.02, 0, now + 0.1)
			expect(boss.state).to.equal("transition")
			expect(boss.body.invulnerable).to.equal(true)
			expect(BossBrain.damage(boss, 100, 50, now + 0.5).dealt).to.equal(0)
			local events = run(boss, now + 0.1, BossDefs.TRANSITION_TIME + 0.1, near)
			expect(boss.phase).to.equal(2)
			expect(boss.body.invulnerable).to.equal(false)
			local pulse = find(events, "pulse")
			expect(pulse).to.be.ok()
			expect(pulse.hit.guardable).to.equal(true)
			expect(find(events, "phase2")).to.be.ok()
		end)

		it("cannot skip phase 2 with one huge hit", function()
			local boss, now = awake()
			local result = BossBrain.damage(boss, 999999, 0, now)
			expect(result.killed).to.equal(false)
			expect(boss.body.hp).to.equal(1)
			expect(boss.state).to.equal("transition")
		end)

		it("uses phase-2-only patterns with shorter windups after the transition", function()
			local boss, now = awake()
			BossBrain.damage(boss, boss.body.maxHp * 0.6, 0, now)
			local events = run(boss, now, BossDefs.TRANSITION_TIME + 40, {
				{ id = 1, x = 0, z = -6, alive = true },
				{ id = 2, x = 8, z = 4, alive = true },
			})
			local phase2Only = false
			for _, e in events do
				if e.kind == "telegraph" then
					local expected =
						math.max(BossDefs.MIN_WINDUP, e.pattern.windup * BossDefs.PHASE2_WINDUP_SCALE)
					expect(e.duration <= expected + 1e-6).to.equal(true)
					if #e.pattern.phases == 1 and e.pattern.phases[1] == 2 then
						phase2Only = true
					end
				end
			end
			expect(phase2Only).to.equal(true)
		end)

		it("falling cogs mark every living target at telegraph time", function()
			local boss, now = awake()
			BossBrain.damage(boss, boss.body.maxHp * 0.6, 0, now)
			run(boss, now, BossDefs.TRANSITION_TIME + 0.2, near)
			for _, p in BossDefs.patterns do
				boss.cooldowns[p.key] = if p.key == "falling_cogs" then 0 else math.huge
			end
			local targets = {
				{ id = 1, x = 0, z = -6, alive = true },
				{ id = 2, x = 10, z = 10, alive = true },
				{ id = 3, x = -10, z = 10, alive = false },
			}
			local events = run(boss, now + BossDefs.TRANSITION_TIME + 0.2, 2, targets)
			local tele = find(events, "telegraph")
			expect(tele.pattern.key).to.equal("falling_cogs")
			expect(#tele.marks).to.equal(2)
		end)

		it("dies at 0 hp in phase 2 and stops acting; reset brings it back dormant", function()
			local boss, now = awake()
			BossBrain.damage(boss, boss.body.maxHp, 0, now)
			run(boss, now, BossDefs.TRANSITION_TIME + 0.2, near)
			local result = BossBrain.damage(boss, 99999, 0, now + 10)
			expect(result.killed).to.equal(true)
			expect(boss.state).to.equal("dead")
			local after = run(boss, now + 10, 2, near)
			expect(#after).to.equal(1)
			expect(after[1].kind).to.equal("dead")
			BossBrain.reset(boss, 1.6)
			expect(boss.state).to.equal("dormant")
			expect(boss.phase).to.equal(1)
			expect(boss.body.maxHp).to.equal(math.floor(BossDefs.MAX_HP * 1.6 + 0.5))
		end)

		it("daily modifier can move the phase threshold", function()
			local boss = BossBrain.new({ x = 0, z = 0, seed = 1, phase2At = 0.65 })
			BossBrain.wake(boss, 0)
			run(boss, 0, BossDefs.INTRO_TIME + 0.1, near)
			BossBrain.damage(boss, boss.body.maxHp * 0.36, 0, 3)
			expect(boss.state).to.equal("transition")
		end)

		it("stays inside the arena", function()
			local boss, now = awake()
			local far = { { id = 1, x = 0, z = -500, alive = true } }
			run(boss, now, 30, far)
			expect(Geometry.distance(0, 0, boss.x, boss.z) <= BossDefs.ARENA_RADIUS).to.equal(true)
		end)
	end)

	describe("mobs", function()
		it("aggro, telegraph, hit, recover and leash home", function()
			local mob = MobBrain.new("m", MobDefs.byKey.straw_soldier, 0, 0, 0)
			local t = 0
			local kinds = {}
			local player = { { id = 1, x = 0, z = -12, alive = true } }
			while t < 6 do
				t += DT
				for _, e in MobBrain.step(mob, t, DT, player) do
					kinds[e.kind] = (kinds[e.kind] or 0) + 1
				end
			end
			expect(kinds.aggro).to.equal(1)
			expect((kinds.telegraph or 0) >= 1).to.equal(true)
			expect((kinds.hit or 0) >= 1).to.equal(true)
			-- 멀리 끌고 가면 집으로 돌아가고 체력이 찬다
			MobBrain.damage(mob, 10, 0, t, 1)
			mob.x, mob.z = 0, -60
			local away = { { id = 1, x = 0, z = -200, alive = true } }
			while t < 30 do
				t += DT
				MobBrain.step(mob, t, DT, away)
			end
			expect(mob.state).to.equal("idle")
			expect(mob.body.hp).to.equal(mob.def.hp)
			expect(Geometry.distance(0, 0, mob.x, mob.z) < 1).to.equal(true)
		end)

		it("dies, ignores further damage, and resets on lantern rest", function()
			local mob = MobBrain.new("m", MobDefs.byKey.ember_moth, 0, 0, 0)
			local r = MobBrain.damage(mob, 999, 0, 1, 1)
			expect(r.killed).to.equal(true)
			expect(mob.state).to.equal("dead")
			expect(MobBrain.damage(mob, 5, 0, 2, 1).dealt).to.equal(0)
			expect(MobBrain.reset(mob, 3)).to.equal(true)
			expect(mob.state).to.equal("idle")
			expect(mob.body.hp).to.equal(mob.def.hp)
		end)

		it("does not reset a mob that is fighting someone unless forced", function()
			local mob = MobBrain.new("m", MobDefs.byKey.rust_pikeman, 0, 0, 0)
			MobBrain.damage(mob, 5, 0, 1, 1)
			expect(mob.state).to.equal("chase")
			expect(MobBrain.reset(mob, 2)).to.equal(false)
			expect(MobBrain.reset(mob, 2, true)).to.equal(true)
		end)

		it("three mob types and one mid-boss exist with distinct attacks", function()
			expect(#MobDefs.list).to.equal(4)
			local keys = {}
			for _, def in MobDefs.list do
				for _, attack in def.attacks do
					expect(keys[attack.key]).to.equal(nil)
					keys[attack.key] = true
				end
			end
			expect(keys.straw_swing and keys.pike_thrust and keys.moth_dive).to.equal(true)
		end)

		it("stays inside its room bounds", function()
			local bounds = { minX = -5, maxX = 5, minZ = -5, maxZ = 5 }
			local mob = MobBrain.new("m", MobDefs.byKey.straw_soldier, 0, 0, 0, bounds)
			local t = 0
			local player = { { id = 1, x = 0, z = -20, alive = true } }
			while t < 5 do
				t += DT
				MobBrain.step(mob, t, DT, player)
				expect(mob.z >= -5).to.equal(true)
			end
		end)
	end)
end
