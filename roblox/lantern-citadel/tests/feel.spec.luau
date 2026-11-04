--[[
	품질 Phase 2: 손맛 연출 규칙(Shared/Game/Feel + Config/Feel)
	  - 버튼 상태(가능/부족/없음/쿨다운/막힘)가 서버 규칙(기력 0 이 아니면 행동 가능)과 맞는지
	  - 서버가 보내는 모든 CombatFx·BossCue 에 연출 계획이 있고, 그 문구·소리·팝업·펀치 키가 다 있는지
	  - 소리는 기본 제공(rbxasset://sounds/)만, 음 배열 합성, 스팸 방지, 팝업이 겹치지 않음, 파티클 상한
	  - 연령 등급 "약함": 피·비명 같은 소리·문구 없음
]]
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local FeelConfig = require(Shared.Game.Config.Feel)
	local Feel = require(Shared.Game.Feel)
	local Moves = require(Shared.Combat.Moves)
	local Strings = require(Shared.Game.Locale.Strings)
	local Tuning = require(Shared.Game.Config.Tuning)

	local function ctx(overrides)
		local c = { state = "idle", stamina = 100, flasks = 4, now = 10, busyUntil = 0 }
		for k, v in overrides or {} do
			c[k] = v
		end
		return c
	end

	describe("button states (ready / low / empty / cooldown / blocked)", function()
		it("full stamina: every action is ready and keeps its own label", function()
			for _, action in Feel.ACTIONS do
				local r = Feel.actionState(action, ctx())
				expect(r.status).to.equal("ready")
				expect((Feel.describe(action, r))).to.equal(nil)
			end
		end)

		it("stamina below the cost is 'low' (still allowed, like the server), zero is 'empty'", function()
			local cost = Moves.byKey.heavy.stamina
			expect(Feel.actionState("heavy", ctx({ stamina = cost - 1 })).status).to.equal("low")
			expect(Feel.actionState("heavy", ctx({ stamina = cost })).status).to.equal("ready")
			expect(Feel.actionState("roll", ctx({ stamina = Tuning.ROLL_COST - 1 })).status).to.equal("low")
			for _, action in { "light", "heavy", "roll", "parry", "guard" } do
				expect(Feel.actionState(action, ctx({ stamina = 0 })).status).to.equal("empty")
			end
			-- 물약·고정은 기력과 상관없다
			expect(Feel.actionState("flask", ctx({ stamina = 0 })).status).to.equal("ready")
			expect(Feel.actionState("lock", ctx({ stamina = 0 })).status).to.equal("ready")
		end)

		it("no potions is 'empty' with its own text, asleep/staggered is 'blocked'", function()
			local r = Feel.actionState("flask", ctx({ flasks = 0 }))
			expect(r.status).to.equal("empty")
			expect((Feel.describe("flask", r))).to.equal("btn.no_flask")
			for _, state in { "dead", "stagger" } do
				expect(Feel.actionState("light", ctx({ state = state })).status).to.equal("blocked")
				expect(Feel.actionState("lock", ctx({ state = state })).status).to.equal("ready")
			end
		end)

		it("cooldown shows the remaining seconds, very short gaps stay 'ready' (no flicker)", function()
			local r = Feel.actionState("roll", ctx({ busyUntil = 10.5 }))
			expect(r.status).to.equal("cooldown")
			local key, args = Feel.describe("roll", r)
			expect(key).to.equal("btn.cooldown")
			expect(args.seconds).to.equal(0.5)
			expect(Feel.actionState("roll", ctx({ busyUntil = 10.05 })).status).to.equal("ready")
			expect(Feel.actionState("guard", ctx({ busyUntil = 11 })).status).to.equal("ready") -- 가드는 후딜 중에도
		end)

		it("priority: blocked > empty > cooldown > low", function()
			expect(Feel.actionState("roll", ctx({ state = "dead", stamina = 0, busyUntil = 20 })).status).to.equal(
				"blocked"
			)
			expect(Feel.actionState("roll", ctx({ stamina = 0, busyUntil = 20 })).status).to.equal("empty")
			expect(Feel.actionState("roll", ctx({ stamina = 5, busyUntil = 20 })).status).to.equal("cooldown")
		end)

		it("every state has a style, a different color from 'ready' and a text in both languages", function()
			for status, style in FeelConfig.BUTTON do
				if status ~= "ready" then
					expect(style.color ~= FeelConfig.BUTTON.ready.color).to.equal(true)
					expect(style.labelKey).to.be.ok()
					for _, locale in Strings.LOCALES do
						expect(Strings.table(locale)[style.labelKey]).to.be.ok()
					end
				end
			end
			expect(Strings.has("btn.no_flask")).to.equal(true)
		end)
	end)

	describe("combat feedback plans", function()
		-- 서버가 실제로 보내는 CombatFx 종류(CombatService·BossService·EnemyService·LanternService)
		local SERVER_KINDS = {
			"dealt",
			"crit",
			"embers",
			"recovered",
			"healed",
			"hit",
			"dead",
			"guard",
			"guardBreak",
			"parry",
			"dodge",
			"no_stamina",
			"no_flask",
			"immune",
			"died",
		}

		it("every server feedback kind has a plan whose keys all exist", function()
			for _, kind in SERVER_KINDS do
				local plan = Feel.combatFx(kind, { amount = 12, damage = 8 })
				if plan.sound then
					expect(FeelConfig.sounds[plan.sound]).to.be.ok()
				end
				if plan.popup then
					expect(FeelConfig.popups[plan.popup]).to.be.ok()
				end
				if plan.punch then
					expect(FeelConfig.punches[plan.punch]).to.be.ok()
				end
				if plan.particles then
					expect(FeelConfig.PARTICLES[plan.particles]).to.be.ok()
				end
				if plan.textKey then
					expect(Strings.has(plan.textKey)).to.equal(true)
				end
				-- 숫자든 글자든 화면에 보일 것이 있다(쓰러짐은 전용 화면)
				expect(kind == "died" or plan.number ~= nil or plan.textKey ~= nil).to.equal(true)
			end
		end)

		it("numbers pop with sign and rounding, critical hits are bigger than normal hits", function()
			expect(Feel.combatFx("dealt", { amount = 12.7 }).number).to.equal("12")
			expect(Feel.combatFx("hit", { damage = 9 }).number).to.equal("-9")
			expect(Feel.combatFx("healed", { amount = 54 }).number).to.equal("+54")
			expect(Feel.combatFx("dealt", {}).number).to.equal("0") -- 빠진 값도 안전
			expect(Feel.combatFx("dealt", { amount = 0 / 0 }).number).to.equal("0")
			local crit = FeelConfig.popups[Feel.combatFx("crit", { amount = 30 }).popup]
			local normal = FeelConfig.popups[Feel.combatFx("dealt", { amount = 12 }).popup]
			expect(crit.scale > normal.scale).to.equal(true)
			expect(Feel.combatFx("dealt", { amount = 12, broke = true }).popup).to.equal("broke")
		end)

		it(
			"taking a hit punches the HP bar, guarding punches stamina, embers punch the ember counter",
			function()
				expect(Feel.combatFx("hit", { damage = 5 }).target).to.equal("hp")
				expect(Feel.combatFx("guard", { damage = 5 }).target).to.equal("stamina")
				expect(Feel.combatFx("no_stamina").target).to.equal("stamina")
				expect(Feel.combatFx("embers", { amount = 30 }).target).to.equal("embers")
				expect(Feel.combatFx("embers", { amount = 30 }).particles).to.equal("embers")
			end
		)

		it("boss telegraphs sound different for yellow and red, 'now!' has its own cue", function()
			local yellow = Feel.bossCue("telegraph", { color = "yellow" })
			local red = Feel.bossCue("telegraph", { color = "red" })
			expect(yellow.sound).to.be.ok()
			expect(red.sound).to.be.ok()
			expect(yellow.sound ~= red.sound).to.equal(true)
			local now = Feel.bossCue("imminent", { color = "red" })
			expect(now.sound).to.equal("imminent")
			expect(now.textKey).to.equal("cue.now_roll")
			expect(Feel.bossCue("imminent", { color = "yellow" }).textKey).to.equal("cue.now_block")
			-- 페이즈 전환·처치 보상은 번쩍임 + 흔들림
			for _, kind in { "transition", "victory" } do
				local plan = Feel.bossCue(kind)
				expect(plan.flash).to.equal(true)
				expect(FeelConfig.punches[plan.punch]).to.be.ok()
				expect(FeelConfig.sounds[plan.sound]).to.be.ok()
			end
			expect(next(Feel.bossCue("unknown_kind"))).to.equal(nil)
		end)

		it("lantern lighting, resting, leveling and shadow recovery each have a sound", function()
			local seen = {}
			for _, key in { "msg.lantern_first", "msg.rested", "msg.level_up", "msg.shadow_recovered" } do
				local sound, particles = Feel.notifyCue(key)
				expect(FeelConfig.sounds[sound]).to.be.ok()
				expect(seen[sound]).to.equal(nil) -- 서로 다른 소리
				seen[sound] = true
				if particles then
					expect(FeelConfig.PARTICLES[particles]).to.be.ok()
				end
			end
			expect((Feel.notifyCue("err.level_embers"))).to.equal("ui_denied")
			expect((Feel.notifyCue("msg.sign_placed"))).to.equal("toast")
		end)
	end)

	describe("sound, popups and particle budget", function()
		it("only Roblox built-in sounds (rbxasset://sounds/), sane volume and pitch", function()
			for name, sound in FeelConfig.sounds do
				expect(sound.id:sub(1, #FeelConfig.SOUND_PREFIX)).to.equal(FeelConfig.SOUND_PREFIX)
				expect(sound.id:find("rbxassetid", 1, true)).to.equal(nil)
				expect(sound.volume > 0 and sound.volume <= 1).to.equal(true)
				expect(sound.speed >= 0.3 and sound.speed <= 2).to.equal(true)
				expect(sound.jitter >= 0 and sound.jitter <= 0.2).to.equal(true)
				-- "약함": 비명·쓰러지는 소리(oof) 같은 사람 목소리는 쓰지 않는다
				expect(sound.id:find("uuhhh", 1, true)).to.equal(nil)
				expect(name:find("blood", 1, true)).to.equal(nil)
			end
		end)

		it(
			"note arrays are synthesized in order, quieter towards the end, deterministic for the same r",
			function()
				local plan = Feel.soundPlan(FeelConfig.sounds.victory, 0)
				expect(#plan).to.equal(#FeelConfig.sounds.victory.notes)
				for i = 2, #plan do
					expect(plan[i].at > plan[i - 1].at).to.equal(true)
					expect(plan[i].speed > plan[i - 1].speed).to.equal(true) -- 올라가는 음
					expect(plan[i].volume < plan[i - 1].volume).to.equal(true)
				end
				local a = Feel.soundPlan(FeelConfig.sounds.swing_light, 0.5)
				local b = Feel.soundPlan(FeelConfig.sounds.swing_light, 0.5)
				expect(a[1].speed).to.equal(b[1].speed)
				local hi = Feel.soundPlan(FeelConfig.sounds.swing_light, 5)[1].speed -- 범위 밖 r 은 잘림
				local def = FeelConfig.sounds.swing_light
				expect(math.abs(hi - def.speed * (1 + def.jitter)) < 1e-9).to.equal(true)
			end
		)

		it("the same sound is not replayed inside its cooldown", function()
			local def = FeelConfig.sounds.no_stamina
			expect(Feel.canPlay(def, nil, 0)).to.equal(true)
			expect(Feel.canPlay(def, 0, def.cooldown / 2)).to.equal(false)
			expect(Feel.canPlay(def, 0, def.cooldown)).to.equal(true)
		end)

		it("stacked popups never land on the same spot", function()
			local seen = {}
			for i = 1, FeelConfig.POPUP_MAX do
				local x, y = Feel.popupOffset(i)
				local key = ("%d:%d"):format(x, y)
				expect(seen[key]).to.equal(nil)
				seen[key] = true
				expect(math.abs(x) <= FeelConfig.POPUP_SPREAD / 2).to.equal(true)
			end
			-- 최대 개수를 넘으면 처음 자리를 다시 쓴다
			local x1, y1 = Feel.popupOffset(1)
			local x7, y7 = Feel.popupOffset(FeelConfig.POPUP_MAX + 1)
			expect(x1 == x7 and y1 == y7).to.equal(true)
		end)

		it("particle budget caps bursts per second and refills over time", function()
			local budget = Feel.newBudget(100, 0)
			expect(Feel.take(budget, 60, 0)).to.equal(60)
			expect(Feel.take(budget, 60, 0)).to.equal(40)
			expect(Feel.take(budget, 60, 0)).to.equal(0)
			expect(Feel.take(budget, 60, 0.5)).to.equal(50)
			expect(Feel.take(budget, -3, 10)).to.equal(0)
			for _, count in FeelConfig.PARTICLES do
				expect(count > 0 and count <= FeelConfig.PARTICLE_MAX_PER_SECOND).to.equal(true)
			end
		end)

		it("enemy bursts use one particle emitter instead of a part per spark (source check)", function()
			local fs = LUNE_FS
			local source = fs.readFile("src/server/Render/Fx.luau")
			expect(source:find("ParticleEmitter", 1, true) ~= nil).to.equal(true)
			local burst = source:match("function Fx%.burst(.-)\nend\n")
			expect(burst).to.be.ok()
			expect(burst:find("for i = 1", 1, true)).to.equal(nil)
			expect(ServerScriptService.Server.Render:FindFirstChild("Fx")).to.be.ok()
		end)
	end)
end
