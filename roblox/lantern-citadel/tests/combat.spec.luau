return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Damage = require(Shared.Combat.Damage)
	local Fighter = require(Shared.Combat.Fighter)
	local Geometry = require(Shared.Combat.Geometry)
	local Moves = require(Shared.Combat.Moves)
	local Stamina = require(Shared.Combat.Stamina)
	local Tuning = require(Shared.Game.Config.Tuning)

	local function newFighter(now)
		return Fighter.new(Fighter.statsForLevel(1), now or 0)
	end

	local function hitAt(t, overrides)
		local hit = {
			damage = 30,
			poise = 25,
			parryable = true,
			guardable = true,
			frontal = true,
			hitTime = t,
		}
		for k, v in overrides or {} do
			hit[k] = v
		end
		return hit
	end

	describe("stamina", function()
		it("spends, waits for the regen delay, then refills at the regen rate", function()
			local s = Stamina.new(100, 0)
			expect(Stamina.spend(s, 30, 0)).to.equal(true)
			expect(s.value).to.equal(70)
			Stamina.update(s, Tuning.STAMINA_REGEN_DELAY - 0.01)
			expect(s.value).to.equal(70)
			Stamina.update(s, Tuning.STAMINA_REGEN_DELAY + 0.5)
			expect(math.abs(s.value - (70 + 0.5 * Tuning.STAMINA_REGEN)) < 1e-6).to.equal(true)
			Stamina.update(s, 100)
			expect(s.value).to.equal(100)
		end)

		it("allows an action while above zero but never goes negative, and blocks at zero", function()
			local s = Stamina.new(100, 0)
			expect(Stamina.spend(s, 90, 0)).to.equal(true)
			expect(Stamina.spend(s, 30, 0)).to.equal(true)
			expect(s.value).to.equal(0)
			expect(Stamina.spend(s, 1, 0)).to.equal(false)
		end)

		it("regenerates slower while guarding", function()
			local a, b = Stamina.new(100, 0), Stamina.new(100, 0)
			Stamina.spend(a, 50, 0)
			Stamina.spend(b, 50, 0)
			Stamina.update(a, 1.6, false)
			Stamina.update(b, 1.6, true)
			expect(b.value < a.value).to.equal(true)
		end)

		it("each action has a stamina cost that drains the bar", function()
			local f = newFighter(0)
			expect(Fighter.tryAction(f, "roll", 0)).to.equal(true)
			expect(f.stamina.value).to.equal(100 - Tuning.ROLL_COST)
			local f2 = newFighter(0)
			Fighter.tryAction(f2, "heavy", 0)
			expect(f2.stamina.value).to.equal(100 - Moves.byKey.heavy.stamina)
		end)

		it("refuses actions with an empty bar", function()
			local f = newFighter(0)
			f.stamina.value = 0
			f.stamina.lastSpend = 0
			local ok, reason = Fighter.tryAction(f, "light", 0.1)
			expect(ok).to.equal(false)
			expect(reason).to.equal("stamina")
		end)
	end)

	describe("fighter actions and cooldowns", function()
		it("light attacks chain into a 3-hit combo only after comboFrom", function()
			local f = newFighter(0)
			expect(Fighter.tryAction(f, "light", 0)).to.equal(true)
			expect(f.move.key).to.equal("light1")
			local ok, reason = Fighter.tryAction(f, "light", 0.1)
			expect(ok).to.equal(false)
			expect(reason).to.equal("busy")
			expect(Fighter.tryAction(f, "light", 0.32)).to.equal(true)
			expect(f.move.key).to.equal("light2")
			expect(Fighter.tryAction(f, "light", 0.64)).to.equal(true)
			expect(f.move.key).to.equal("light3")
			-- 3타 뒤에는 처음부터
			expect(Fighter.tryAction(f, "light", 0.64 + 0.8)).to.equal(true)
			expect(f.move.key).to.equal("light1")
		end)

		it("hitboxes are only active between windup and windup+active", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "heavy", 0)
			local heavy = Moves.byKey.heavy
			expect(Fighter.activeMove(f, heavy.windup - 0.01)).to.equal(nil)
			expect(Fighter.activeMove(f, heavy.windup + 0.01)).to.equal(heavy)
			expect(Fighter.activeMove(f, heavy.windup + heavy.active + 0.01)).to.equal(nil)
		end)

		it("one swing hits the same target once", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "light", 0)
			expect(Fighter.markHit(f, "boss")).to.equal(true)
			expect(Fighter.markHit(f, "boss")).to.equal(false)
			Fighter.tryAction(f, "light", 0.4)
			expect(Fighter.markHit(f, "boss")).to.equal(true)
		end)

		it("rolls can cancel attack recovery but not windup", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "heavy", 0)
			expect(Fighter.tryAction(f, "roll", 0.2)).to.equal(false)
			local heavy = Moves.byKey.heavy
			expect(Fighter.tryAction(f, "roll", heavy.windup + heavy.active + 0.01)).to.equal(true)
			expect(f.state).to.equal("roll")
		end)

		it("cannot act while staggered or dead", function()
			local f = newFighter(0)
			Fighter.stagger(f, 1, 0)
			expect(Fighter.tryAction(f, "roll", 0.5)).to.equal(false)
			expect(Fighter.tryAction(f, "roll", 1.01)).to.equal(true)
			Fighter.takeDamage(f, 9999, 2)
			local ok, reason = Fighter.tryAction(f, "light", 3)
			expect(ok).to.equal(false)
			expect(reason).to.equal("dead")
		end)

		it("flasks heal partway through drinking and run out", function()
			local f = newFighter(0)
			f.hp = 20
			expect(Fighter.tryAction(f, "flask", 0)).to.equal(true)
			expect(Fighter.update(f, 0.3)).to.equal(0)
			local healed = Fighter.update(f, Tuning.FLASK_HEAL_AT + 0.01)
			expect(healed > 0).to.equal(true)
			expect(f.hp).to.equal(math.min(f.maxHp, 20 + f.maxHp * Tuning.FLASK_HEAL_RATIO))
			f.flasks = 0
			Fighter.update(f, 5)
			local ok, reason = Fighter.tryAction(f, "flask", 5)
			expect(ok).to.equal(false)
			expect(reason).to.equal("no_flask")
		end)
	end)

	describe("i-frames (roll)", function()
		it("dodges hits inside the invulnerable window", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "roll", 1)
			local mid = 1 + (Tuning.ROLL_IFRAME_START + Tuning.ROLL_IFRAME_END) / 2
			local out = Damage.resolveOnFighter(f, hitAt(mid), mid + 0.1, 0)
			expect(out.result).to.equal("dodge")
			expect(f.hp).to.equal(f.maxHp)
		end)

		it("gets hit after the window ends", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "roll", 1)
			local late = 1 + Tuning.ROLL_IFRAME_END + 0.02
			local out =
				Damage.resolveOnFighter(f, hitAt(late, { guardable = false, parryable = false }), late, 0)
			expect(out.result).to.equal("hit")
			expect(f.hp).to.equal(f.maxHp - 30)
		end)

		it("forgives a roll pressed up to LATENCY_GRACE after the hit", function()
			local f = newFighter(0)
			local hitTime = 5
			Fighter.tryAction(f, "roll", hitTime - Tuning.ROLL_IFRAME_START + Tuning.LATENCY_GRACE - 0.01)
			local out = Damage.resolveOnFighter(f, hitAt(hitTime), hitTime + Tuning.LATENCY_GRACE)
			expect(out.result).to.equal("dodge")
			local g = newFighter(0)
			Fighter.tryAction(g, "roll", hitTime - Tuning.ROLL_IFRAME_START + Tuning.LATENCY_GRACE + 0.03)
			local out2 = Damage.resolveOnFighter(
				g,
				hitAt(hitTime, { guardable = false, parryable = false }),
				hitTime + Tuning.LATENCY_GRACE
			)
			expect(out2.result).to.equal("hit")
		end)
	end)

	describe("parry timing", function()
		it("parries a parryable frontal hit inside the window", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "parry", 2)
			local t = 2 + Tuning.PARRY_WINDOW_START + 0.05
			local out = Damage.resolveOnFighter(f, hitAt(t), t, 0)
			expect(out.result).to.equal("parry")
			expect(out.damage).to.equal(0)
			-- 성공하면 후딜레이 없이 바로 공격 가능
			expect(Fighter.tryAction(f, "light", t + 0.01)).to.equal(true)
		end)

		it("too early or too late parries fail and leave the player open", function()
			for _, offset in { Tuning.PARRY_WINDOW_END + 0.05, -0.2 } do
				local f = newFighter(0)
				Fighter.tryAction(f, "parry", 2)
				local t = 2 + offset
				local out = Damage.resolveOnFighter(f, hitAt(t, { guardable = false }), math.max(t, 2), 0)
				expect(out.result).to.equal("hit")
			end
		end)

		it("cannot parry unparryable (red) attacks or hits from behind", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "parry", 2)
			local t = 2.1
			expect(
				Damage.resolveOnFighter(f, hitAt(t, { parryable = false, guardable = false }), t, 0).result
			).to.equal("hit")
			local g = newFighter(0)
			Fighter.tryAction(g, "parry", 2)
			expect(Damage.resolveOnFighter(g, hitAt(t, { frontal = false }), t, 0).result).to.equal("hit")
		end)

		it("a failed parry blocks other actions for PARRY_DURATION", function()
			local f = newFighter(0)
			Fighter.tryAction(f, "parry", 0)
			expect(Fighter.tryAction(f, "roll", Tuning.PARRY_DURATION - 0.05)).to.equal(false)
			expect(Fighter.tryAction(f, "roll", Tuning.PARRY_DURATION + 0.01)).to.equal(true)
		end)
	end)

	describe("guard and damage", function()
		it("guard reduces damage and costs stamina", function()
			local f = newFighter(0)
			Fighter.setGuard(f, true, 0)
			local out = Damage.resolveOnFighter(f, hitAt(1, { parryable = false }), 1, 0)
			expect(out.result).to.equal("guard")
			expect(out.damage).to.equal(math.floor(30 * Tuning.GUARD_DAMAGE_TAKEN + 0.5))
			expect(f.stamina.value < 100).to.equal(true)
		end)

		it("guard breaks when stamina runs out", function()
			local f = newFighter(0)
			Fighter.setGuard(f, true, 0)
			f.stamina.value = 5
			local out = Damage.resolveOnFighter(f, hitAt(1, { parryable = false }), 1, 0)
			expect(out.result).to.equal("guardBreak")
			expect(f.state).to.equal("stagger")
		end)

		it("red attacks go through guard", function()
			local f = newFighter(0)
			Fighter.setGuard(f, true, 0)
			local out = Damage.resolveOnFighter(f, hitAt(1, { guardable = false, parryable = false }), 1, 0)
			expect(out.result).to.equal("hit")
			expect(out.damage).to.equal(30)
		end)

		it("attacking drops the guard, holding it brings it back afterwards", function()
			local f = newFighter(0)
			Fighter.setGuard(f, true, 0)
			Fighter.tryAction(f, "light", 1)
			expect(Fighter.isGuarding(f)).to.equal(false)
			Fighter.update(f, 1 + Moves.byKey.light1.total + 0.01)
			expect(Fighter.isGuarding(f)).to.equal(true)
		end)

		it("heavy poise damage staggers, death at 0 hp", function()
			local f = newFighter(0)
			local out = Damage.resolveOnFighter(f, hitAt(1, { guardable = false, parryable = false }), 1, 0)
			expect(out.staggered).to.equal(true)
			local small = Damage.resolveOnFighter(
				newFighter(0),
				hitAt(1, { poise = 5, guardable = false, parryable = false }),
				1,
				0
			)
			expect(small.staggered).to.equal(false)
			local dead = Damage.resolveOnFighter(
				f,
				hitAt(3, { damage = 999, guardable = false, parryable = false }),
				3,
				0
			)
			expect(dead.result).to.equal("dead")
			expect(Fighter.isDead(f)).to.equal(true)
		end)

		it("enemy bodies break poise into a critical follow-up", function()
			local body = Damage.newBody(100, 20, 3)
			local first = Damage.hitBody(body, 10, 12, 0)
			expect(first.broke).to.equal(false)
			local second = Damage.hitBody(body, 10, 12, 0.5)
			expect(second.broke).to.equal(true)
			Damage.openCritical(body)
			local crit = Damage.hitBody(body, 10, 0, 0.6)
			expect(crit.critical).to.equal(true)
			expect(crit.dealt).to.equal(math.floor(10 * Tuning.RIPOSTE_MULTIPLIER + 0.5))
			expect(Damage.hitBody(body, 10, 0, 0.7).critical).to.equal(false)
		end)

		it("poise refills after the regen delay", function()
			local body = Damage.newBody(100, 20, 3)
			Damage.hitBody(body, 1, 15, 0)
			Damage.updateBody(body, 2)
			expect(body.poise).to.equal(5)
			Damage.updateBody(body, 3.1)
			expect(body.poise).to.equal(20)
		end)
	end)

	describe("geometry (server hit shapes)", function()
		it("arc, circle, ring, line", function()
			-- yaw 0 → 정면은 -Z
			local arc = { kind = "arc", range = 10, arc = 90 }
			expect(Geometry.contains(arc, 0, 0, 0, 0, -5)).to.equal(true)
			expect(Geometry.contains(arc, 0, 0, 0, 0, 5)).to.equal(false)
			expect(Geometry.contains(arc, 0, 0, 0, 5, -1)).to.equal(false)
			expect(Geometry.contains({ kind = "circle", radius = 5 }, 0, 0, 0, 3, 3)).to.equal(true)
			local ring = { kind = "ring", inner = 8, radius = 16 }
			expect(Geometry.contains(ring, 0, 0, 0, 4, 0)).to.equal(false)
			expect(Geometry.contains(ring, 0, 0, 0, 10, 0)).to.equal(true)
			local line = { kind = "line", length = 12, width = 4 }
			expect(Geometry.contains(line, 0, 0, 0, 1, -11)).to.equal(true)
			expect(Geometry.contains(line, 0, 0, 0, 3, -6)).to.equal(false)
			expect(Geometry.contains(line, 0, 0, math.pi / 2, -6, 0)).to.equal(true)
		end)

		it("yawTo matches forward", function()
			local yaw = Geometry.yawTo(3, 4)
			local fx, fz = Geometry.forward(yaw)
			expect(math.abs(fx - 0.6) < 1e-6 and math.abs(fz - 0.8) < 1e-6).to.equal(true)
			expect(Geometry.facing(0, 0, -5)).to.equal(true)
			expect(Geometry.facing(0, 0, 5)).to.equal(false)
		end)

		it("max dps accounts for the full light combo", function()
			local combo = (12 + 12 + 17) / (0.32 + 0.3 + 0.8)
			expect(math.abs(Moves.maxDps() - combo) < 1e-6).to.equal(true)
		end)
	end)
end
