--[[
	폴리싱 Phase 3 밸런스 목표. 숫자는 시뮬레이션(tests/sim)으로 검증하고, 같은 표를 `lune run tests/balance.luau` 가
	README 용 마크다운으로 출력한다. 목표를 바꾸면 README 의 밸런스 절도 같이 바꾼다.
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local BossBrain = require(Shared.Enemies.BossBrain)
	local BossDefs = require(Shared.Enemies.BossDefs)
	local Fighter = require(Shared.Combat.Fighter)
	local Moves = require(Shared.Combat.Moves)
	local Tuning = require(Shared.Game.Config.Tuning)
	local CombatSim = require(script.Parent.sim.CombatSim)
	local Progression = require(script.Parent.sim.Progression)
	local Report = require(script.Parent.sim.Report)

	local RUNS = 30

	describe("boss telegraphs and dodge windows", function()
		it(
			"no telegraph is shorter than MIN_WINDUP, even in phase 2 on the fastest daily modifier",
			function()
				local fastest = Report.fastestWindupScale()
				for _, p in BossDefs.patterns do
					local worst = BossBrain.windupFor(p, 2, fastest)
					expect(worst >= BossDefs.MIN_WINDUP - 1e-9).to.equal(true)
					-- 처음 해 보는 아이(반응 0.45초)도 반응한 뒤 0.15초 이상 남는다
					expect(worst - CombatSim.profiles.novice.reaction >= 0.15 - 1e-9).to.equal(true)
				end
			end
		)

		it("the imminent cue comes after the telegraph starts and before the hit", function()
			expect(BossDefs.IMMINENT_CUE < BossDefs.MIN_WINDUP).to.equal(true)
			local boss = BossBrain.new({ x = 0, z = 0, seed = 3 })
			BossBrain.wake(boss, 0)
			local t, telegraphAt, imminentAt, activeAt = 0, nil, nil, nil
			local target = { { id = 1, x = 0, z = -6, alive = true } }
			while t < 20 and activeAt == nil do
				t += 1 / 30
				for _, e in BossBrain.step(boss, t, 1 / 30, target) do
					if e.kind == "telegraph" then
						telegraphAt = t
					elseif e.kind == "imminent" then
						imminentAt = t
					elseif e.kind == "active" then
						activeAt = t
					end
				end
			end
			expect(telegraphAt ~= nil and imminentAt ~= nil and activeAt ~= nil).to.equal(true)
			expect(imminentAt > telegraphAt and imminentAt < activeAt).to.equal(true)
			expect(math.abs((activeAt - imminentAt) - BossDefs.IMMINENT_CUE) < 0.05).to.equal(true)
		end)

		it(
			"red (unblockable) hits can always be rolled through, back-to-back red hits never overlap in space",
			function()
				expect(Report.rollInputWindow() >= 0.45).to.equal(true)
				for _, p in BossDefs.patterns do
					for i, hit in p.hits do
						if p.color == "red" then
							expect(hit.guardable or hit.parryable).to.equal(false)
						end
						local nextHit = p.hits[i + 1]
						if p.color == "red" and nextHit and nextHit.at - hit.at < Tuning.ROLL_DURATION then
							-- 한 번 굴러서 둘 다 피할 수 없으면, 두 판정이 겹치지 않아 한쪽에 서 있으면 된다
							local a, b = hit.shape, nextHit.shape
							expect(
								a.kind == "circle" and b.kind == "ring" and (b.inner or 0) >= (a.radius or 0)
							).to.equal(true)
						end
					end
				end
			end
		)

		it("every pattern leaves a punish window, yellow hits fit inside the parry window", function()
			for _, p in BossDefs.patterns do
				expect(p.recover * BossDefs.PHASE2_RECOVER_SCALE >= 0.6).to.equal(true)
			end
			expect(Report.parryInputWindow() >= 0.3).to.equal(true)
		end)
	end)

	describe("stamina, flasks and embers", function()
		it("a full level-1 bar covers a full light combo plus a roll", function()
			local combo = Moves.byKey.light1.stamina + Moves.byKey.light2.stamina + Moves.byKey.light3.stamina
			expect(combo + Tuning.ROLL_COST <= Fighter.statsForLevel(1).maxStamina).to.equal(true)
			-- 다 쓴 뒤 4초 안에 가득 찬다
			local refill = Tuning.STAMINA_REGEN_DELAY
				+ Fighter.statsForLevel(1).maxStamina / Tuning.STAMINA_REGEN
			expect(refill <= 4).to.equal(true)
		end)

		it("flasks heal a meaningful chunk without making the boss a non-event", function()
			local healTotal = Tuning.FLASK_MAX * Tuning.FLASK_HEAL_RATIO
			expect(healTotal >= 1.5 and healTotal <= 2.5).to.equal(true)
		end)
	end)

	describe("boss win rates per attempt (simulated)", function()
		-- 보스 앞 대기실 등불에서 강해진 레벨(시뮬레이션 중앙값 4~5)로 잰다
		it("hard for a first-timer, fair for an average kid, clearable for skilled players", function()
			local novice = CombatSim.bossStats("novice", 4, RUNS)
			local average = CombatSim.bossStats("average", 4, RUNS)
			local skilled = CombatSim.bossStats("skilled", 4, RUNS)
			expect(novice.winRate <= 0.4).to.equal(true)
			expect(average.winRate >= 0.2).to.equal(true)
			expect(skilled.winRate >= 0.6).to.equal(true)
			-- 이겨도 한 판이 너무 짧지 않다(보스전 45초 이상)
			expect(skilled.avgWinSeconds >= 45).to.equal(true)
		end)
	end)

	describe("first 10 minutes progression curve (simulated)", function()
		local summaries = {}
		local function summary(key)
			summaries[key] = summaries[key] or Progression.summary(key, RUNS, 10)
			return summaries[key]
		end

		it("a first-timer lights the first lantern within 30s and fights within a minute", function()
			local s = summary("novice")
			expect(s.milestones["lantern:gate_lantern"].median <= 30).to.equal(true)
			expect(s.milestones.first_kill.median <= 60).to.equal(true)
			expect(s.milestones.first_boss_attempt.median <= 240).to.equal(true)
		end)

		it("first-session boss clear rates: novice 35–85%, average ≥ 75%, skilled ≥ 95%", function()
			local novice = summary("novice").clearRate
			expect(novice >= 0.35 and novice <= 0.85).to.equal(true)
			expect(summary("average").clearRate >= 0.75).to.equal(true)
			expect(summary("skilled").clearRate >= 0.95).to.equal(true)
		end)

		it("deaths in the first 10 minutes stay low enough not to scare kids away", function()
			local rows = summary("novice").rows
			expect(rows[10].deaths <= 8).to.equal(true)
			expect(rows[3].deaths <= 3).to.equal(true)
		end)
	end)
end
