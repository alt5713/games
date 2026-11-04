return function()
	local ctx = Loader.new()
	local Profile = ctx:shared("Meta/Profile")
	local Onboarding = ctx:shared("Meta/Onboarding")
	local Referral = ctx:shared("Meta/Referral")
	local Cosmetics = ctx:shared("Meta/Cosmetics")
	local Quests = ctx:shared("Meta/Quests")

	describe("Onboarding (3-step tutorial)", function()
		it("advances only in order and rewards once", function()
			local d = Profile.default(0)
			expect((Onboarding.advance(d, "upgrade"))).to.equal(nil) -- 순서 건너뛰기 불가
			expect((Onboarding.advance(d, "place"))).to.equal(1)
			expect((Onboarding.advance(d, "place"))).to.equal(nil)
			expect((Onboarding.advance(d, "upgrade"))).to.equal(2)
			expect((Onboarding.advance(d, "waveCleared", 2))).to.equal(nil)
			local gems = d.gems
			local step, finished = Onboarding.advance(d, "waveCleared", 3)
			expect(step).to.equal(3)
			expect(finished).to.equal(true)
			expect(d.gems).to.equal(gems + Onboarding.FINISH_GEMS)
			expect(Cosmetics.owns(d, Onboarding.FINISH_COSMETIC)).to.equal(true)
			expect((Onboarding.advance(d, "waveCleared", 9))).to.equal(nil)
			expect(d.gems).to.equal(gems + Onboarding.FINISH_GEMS)
			expect(Onboarding.currentKey(d)).to.equal(nil)
		end)
	end)

	describe("Referral (cosmetics only)", function()
		it("accepts only brand-new users, never self or twice", function()
			local d = Profile.default(1000)
			expect(Referral.canBeReferred(d, 5, 5, 1000)).to.equal(false) -- 자기 자신
			expect(Referral.canBeReferred(d, 5, -1, 1000)).to.equal(false)
			expect(Referral.canBeReferred(d, 5, 1.5, 1000)).to.equal(false)
			expect(Referral.canBeReferred(d, 5, 9, 1000 + 2 * Referral.NEW_USER_WINDOW)).to.equal(false)
			expect(Referral.canBeReferred(d, 5, 9, 1000)).to.equal(true)
			Referral.markReferred(d, 9)
			expect(Referral.canBeReferred(d, 5, 10, 1000)).to.equal(false) -- 이미 인정됨
			local played = Profile.default(1000)
			played.stats.matches = 1
			expect(Referral.canBeReferred(played, 5, 9, 1000)).to.equal(false)
		end)

		it("credits each friend once and unlocks tiers at 1/3/5", function()
			local d = Profile.default(0)
			local gems = d.gems
			expect(Referral.credit(d, 100)[1]).to.equal("glow_gold")
			expect(#Referral.credit(d, 100)).to.equal(0) -- 같은 친구 중복
			Referral.credit(d, 101)
			expect(Referral.credit(d, 102)[1]).to.equal("trail_prism")
			Referral.credit(d, 103)
			expect(Referral.credit(d, 104)[1]).to.equal("tag_star")
			expect(d.invites.count).to.equal(5)
			expect(d.gems).to.equal(gems) -- 재화 보상 없음
		end)
	end)

	describe("Cosmetics", function()
		it("equips only owned cosmetics and never touches gameplay stats", function()
			local d = Profile.default(0)
			expect(Cosmetics.equip(d, "glow_gold")).to.equal(false)
			expect(Cosmetics.equip(d, "nope")).to.equal(false)
			expect(Cosmetics.equip(d, 42)).to.equal(false)
			Cosmetics.grant(d, "glow_gold")
			expect(Cosmetics.equip(d, "glow_gold")).to.equal(true)
			expect(d.cosmetics.equipped.unitGlow).to.equal("glow_gold")
			for _, c in Cosmetics.list do
				for key in c do
					expect(key == "damage" or key == "range" or key == "gems" or key == "cooldown").to.equal(
						false
					)
				end
			end
		end)

		it("7-day login streak grants a cosmetic once", function()
			local d = Profile.default(0)
			local day = 20000
			local got = {}
			for i = 0, 7 do
				local ok, r = Quests.claimDaily(d, (day + i) * 86400 + 10)
				expect(ok).to.equal(true)
				if r.cosmetic then
					table.insert(got, r.cosmetic)
				end
			end
			expect(#got).to.equal(1)
			expect(got[1]).to.equal("glow_violet")
		end)

		it("v2 → v3 migration adds cosmetics and back-fills earned ones", function()
			local d = Profile.migrate({
				version = 2,
				gems = 1,
				stats = { matches = 3 },
				daily = { lastDay = 1, streak = 9 },
				tutorial = { step = 3, done = true },
			}, 0)
			expect(d.version).to.equal(Profile.VERSION)
			expect(d.cosmetics.owned.glow_cyan).to.equal(true)
			expect(d.cosmetics.owned.glow_violet).to.equal(true)
			expect(d.cosmetics.owned.glow_magenta).to.equal(true)
			expect(d.invites.count).to.equal(0)
		end)
	end)

	-- ---------------------------------------------------------------- 서버 통합
	local function firstPad(h)
		return h:shared("Config/GameConfig").MAPS[1] .. ":normal"
	end

	local function eventsOf(h, kind, userId)
		local out = {}
		for _, e in h.analytics.events do
			if e.kind == kind and (userId == nil or e.userId == userId) then
				table.insert(out, e)
			end
		end
		return out
	end

	describe("EngagementService (server)", function()
		it("walks a new player through the tutorial and logs the onboarding funnel", function()
			local h = ServerHarness.new():boot()
			local p = h:join(801)
			expect(eventsOf(h, "onboarding", 801)[1].step).to.equal(1)
			h:fire(p, "JoinQueue", firstPad(h))
			h:advance(12)
			local match = h:service("MatchService").getMatch(p)
			local MatchFactory = h:shared("Match/MatchFactory")
			local Placement = h:shared("Units/Placement")
			local area = MatchFactory.area(match.mapId)
			local spot
			for x = area.bounds.minX + 3, area.bounds.maxX - 3, 2 do
				for z = area.bounds.minZ + 3, area.bounds.maxZ - 3, 2 do
					if not spot and Placement.validate(area, {}, x, z, 2) then
						spot = { x, z }
					end
				end
			end
			h:fire(p, "PlaceUnit", 1, spot[1] + match.origin.X, spot[2] + match.origin.Z, 1)
			local unitId = match.state.units[1].id
			match.state.players[801].volts = 5000
			h:fire(p, "UpgradeUnit", unitId)
			local gemsBefore = h:invoke(p, "GetProfile").gems
			-- 웨이브 3개 클리어 이벤트 (시뮬레이션 대신 상태를 맞추고 이벤트 경로로 전달)
			match.state.wavesCleared = 3
			h:service("EngagementService").record(p, "waves", 1, match)
			local prof = h:invoke(p, "GetProfile")
			expect(prof.tutorial.done).to.equal(true)
			expect(prof.gems).to.equal(gemsBefore + 100)
			expect(prof.cosmetics.owned.glow_magenta).to.equal(true)
			local steps = {}
			for _, e in eventsOf(h, "onboarding", 801) do
				table.insert(steps, e.step)
			end
			expect(table.concat(steps, ",")).to.equal("1,2,3,4")
			expect(#h:matchEvents(p, "tutorial")).to.equal(3)
			-- 매치 퍼널 1단계
			local funnel = eventsOf(h, "funnel", 801)
			expect(funnel[1].step).to.equal(1)
			expect(funnel[1].session).to.equal(match.id)
		end)

		it("logs session start, next-day return and session length", function()
			local h = ServerHarness.new():boot()
			local p = h:join(802)
			h:advance(30)
			h:leave(p)
			local lengths = {}
			for _, e in eventsOf(h, "custom", 802) do
				if e.name == "SessionLengthSec" then
					table.insert(lengths, e.value)
				end
			end
			expect(lengths[1] >= 29).to.equal(true)
			-- 다음 날 재방문
			h.wallClock += 86400
			h:join(802)
			local returned = false
			for _, e in eventsOf(h, "custom", 802) do
				if e.name == "ReturnNextDay" then
					returned = true
				end
			end
			expect(returned).to.equal(true)
			local saved = h.dataStores:GetDataStore("NBT_Profiles_v1").data["u_802"].data
			expect(saved.sessions.count).to.equal(1) -- 두 번째 세션은 아직 저장 전
			expect(saved.sessions.totalSeconds >= 29).to.equal(true)
		end)

		it("invite: referee and online referrer both get cosmetics, no currency", function()
			local h = ServerHarness.new():boot()
			local inviter = h:join(901)
			local gems = h:invoke(inviter, "GetProfile").gems
			local friend = h:join(902, { joinData = { ReferredByPlayerId = 901 } })
			expect(h:invoke(friend, "GetProfile").cosmetics.owned.glow_gold).to.equal(true)
			local inv = h:invoke(inviter, "GetProfile")
			expect(inv.cosmetics.owned.glow_gold).to.equal(true)
			expect(inv.invites.count).to.equal(1)
			expect(inv.gems).to.equal(gems)
			-- 같은 친구가 다시 들어와도 중복 집계 없음
			h:leave(friend)
			h:join(902, { joinData = { ReferredByPlayerId = 901 } })
			expect(h:invoke(inviter, "GetProfile").invites.count).to.equal(1)
		end)

		it("invite: offline referrer is credited on next login", function()
			local h = ServerHarness.new():boot()
			h:join(912, { joinData = { ReferredByPlayerId = 911 } })
			local pending = h.dataStores:GetDataStore("NBT_Referrals_v1").data["r_911"]
			expect(pending.pending[1]).to.equal(912)
			local inviter = h:join(911)
			expect(h:invoke(inviter, "GetProfile").invites.count).to.equal(1)
			expect(#h.dataStores:GetDataStore("NBT_Referrals_v1").data["r_911"].pending).to.equal(0)
		end)

		it("EquipCosmetic only equips owned items", function()
			local h = ServerHarness.new():boot()
			local p = h:join(921)
			h:fire(p, "EquipCosmetic", "glow_gold")
			expect(h:invoke(p, "GetProfile").cosmetics.equipped.unitGlow).to.equal("glow_cyan")
			h:fire(p, "EquipCosmetic", { "x" })
			h:fire(p, "EquipCosmetic", "glow_cyan")
			expect(h:invoke(p, "GetProfile").cosmetics.equipped.unitGlow).to.equal("glow_cyan")
		end)

		it("analytics failures never break gameplay", function()
			local broken = setmetatable({}, {
				__index = function()
					return function()
						error("analytics down")
					end
				end,
			})
			local h = ServerHarness.new({ analytics = broken }):boot()
			local p = h:join(931)
			expect(h:invoke(p, "GetProfile")).to.be.ok()
			h:leave(p)
		end)
	end)
end
