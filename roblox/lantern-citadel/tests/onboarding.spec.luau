--[[
	품질 Phase 3: 첫 3분 온보딩 안내(Shared/Game/Onboarding) — 기존 튜토리얼 3단계 위의 화살표·하이라이트·짧은 문장
]]
return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Layout = require(Shared.Game.Layout)
	local Onboarding = require(Shared.Game.Onboarding)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Readability = require(Shared.UI.Readability)
	local Retention = require(Shared.Game.Retention)
	local Snapshot = require(Shared.Game.Snapshot)
	local Strings = require(Shared.Game.Locale.Strings)
	local TouchLayout = require(Shared.UI.TouchLayout)

	local function ctx(overrides)
		local c = { hp = 100, maxHp = 120, flasks = 4, touch = false, pos = { x = 0, y = 0, z = -8 } }
		for k, v in overrides or {} do
			c[k] = v
		end
		return c
	end

	local function view(profile, inFight)
		return Snapshot.build(
			profile,
			{ passes = {}, party = {}, inFight = inFight == true, now = 1800000000 }
		)
	end

	describe("first-3-minutes guide on top of the 3-step tutorial", function()
		it(
			"walks a brand-new player through lantern → attack → roll → enemy, one hint at a time",
			function()
				local profile = ProfileTemplate.new()
				local g = Onboarding.next(view(profile), ctx())
				expect(g.id).to.equal("tutorial.light")
				local lantern = Layout.lanternById[Layout.DEFAULT_LANTERN]
				expect(g.target.x).to.equal(lantern.x)
				expect(g.target.z).to.equal(lantern.z)
				expect(Onboarding.next(view(profile), ctx({ touch = true })).textKey).to.equal(
					"guide.light_touch"
				)

				Retention.tutorialEvent(profile.tutorial, "rest")
				g = Onboarding.next(view(profile), ctx())
				expect(g.id).to.equal("tutorial.attack")
				expect(g.highlight).to.equal("light")
				expect(g.args.left).to.equal(3)
				for _ = 1, 3 do
					Retention.tutorialEvent(profile.tutorial, "light")
				end
				g = Onboarding.next(view(profile), ctx())
				expect(g.id).to.equal("tutorial.roll")
				expect(g.highlight).to.equal("roll")

				Retention.tutorialEvent(profile.tutorial, "roll")
				g = Onboarding.next(view(profile), ctx())
				expect(g.id).to.equal("tutorial.fight")
				expect(g.target).to.be.ok()
			end
		)

		it("points at the nearest living enemy (not the mini-boss, not a sleeping one)", function()
			local here = { x = 0, y = 0, z = 40 }
			local mobs = {
				{ x = 0, z = 44, alive = false },
				{ x = 0, z = 46, alive = true, mini = true },
				{ x = 2, z = 60, alive = true },
				{ x = 0, z = 90, alive = true },
			}
			local p = Onboarding.nearestMob(here, mobs)
			expect(p.x).to.equal(2)
			expect(p.z).to.equal(60)
			-- 아무도 안 보이면 첫 적 자리
			local fallback = Onboarding.nearestMob(nil, nil)
			expect(fallback.z).to.equal(Layout.mobs[1].z)
		end)

		it("after the tutorial: shadow first, then each recommended goal has an arrow target", function()
			local profile = ProfileTemplate.new()
			profile.tutorial = { step = 4, done = true, lights = 0, rolls = 0 }
			local slot = profile.slots[1]
			slot.shadow = { amount = 40, x = 3, y = 0, z = 70, droppedAt = 0 }
			local g = Onboarding.next(view(profile), ctx())
			expect(g.id).to.equal("shadow")
			expect(g.target.z).to.equal(70)
			expect(g.args.amount).to.equal(40)
			slot.shadow = nil
			for _, goal in Retention.GOALS do
				local entry = Onboarding.GOAL_TARGETS[goal.key]
				expect(entry).to.be.ok()
				expect(Strings.has(entry.textKey)).to.equal(true)
			end
			expect(Onboarding.next(view(profile), ctx()).id).to.equal("goal.cloister")
			slot.litLanterns.cloister_lantern = true
			expect(Onboarding.next(view(profile), ctx()).id).to.equal("goal.midboss")
		end)

		it("low HP with potions highlights the potion button; nothing shows during a boss fight", function()
			local profile = ProfileTemplate.new()
			local g = Onboarding.next(view(profile), ctx({ hp = 30 }))
			expect(g.highlight).to.equal("flask")
			expect(Onboarding.next(view(profile), ctx({ hp = 30, flasks = 0 })).id).to.equal("tutorial.light")
			expect(Onboarding.next(view(profile, true), ctx())).to.equal(nil)
			expect(Onboarding.next(nil, ctx())).to.equal(nil)
		end)

		it("arrow angle: ahead is 0°, right is +90°, behind is ±180°; arrival hides the arrow", function()
			local from = { x = 0, y = 0, z = 0 }
			expect(Onboarding.arrowAngle(0, 1, from, { x = 0, y = 0, z = 10 })).to.equal(0)
			-- Roblox 에서 +Z 를 보면 오른쪽은 -X
			expect(math.abs(Onboarding.arrowAngle(0, 1, from, { x = -10, y = 0, z = 0 }) - 90) < 1e-9).to.equal(
				true
			)
			expect(math.abs(Onboarding.arrowAngle(0, 1, from, { x = 10, y = 0, z = 0 }) + 90) < 1e-9).to.equal(
				true
			)
			expect(
				math.abs(math.abs(Onboarding.arrowAngle(0, 1, from, { x = 0, y = 0, z = -10 })) - 180) < 1e-9
			).to.equal(true)
			expect(Onboarding.arrowAngle(0, 1, from, from)).to.equal(0)
			local m, arrived = Onboarding.distance(from, { x = 0, y = 0, z = 100 })
			expect(m).to.equal(28)
			expect(arrived).to.equal(false)
			expect(select(2, Onboarding.distance(from, { x = 0, y = 0, z = 5 }))).to.equal(true)
		end)

		it(
			"every guide sentence is short (kids) and exists in both languages, highlights are real buttons",
			function()
				local names = {}
				for _, name in TouchLayout.NAMES do
					names[name] = true
				end
				local ko = Strings.table("ko")
				for key, text in ko do
					if key:sub(1, 6) == "guide." then
						expect(Readability.chars(text) <= Readability.MAX_GUIDE_CHARS).to.equal(true)
						expect(Strings.table("en")[key]).to.be.ok()
					end
				end
				for _, h in { "light", "roll", "flask" } do
					expect(names[h]).to.equal(true)
				end
			end
		)
	end)
end
