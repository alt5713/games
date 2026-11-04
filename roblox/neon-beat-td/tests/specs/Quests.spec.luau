return function()
	local ctx = Loader.new()
	local Quests = ctx:shared("Meta/Quests")
	local Profile = ctx:shared("Meta/Profile")
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local DAY = 86400
	local T0 = 20000 * DAY + 3600 -- 임의의 날짜

	describe("Daily quests", function()
		it("generates 3 distinct quests deterministically per day and user", function()
			local a = Quests.generate(20000, 42)
			local b = Quests.generate(20000, 42)
			expect(#a).to.equal(3)
			local kinds = {}
			for i, q in a do
				expect(q.kind).to.equal(b[i].kind)
				expect(kinds[q.kind]).to.equal(nil)
				kinds[q.kind] = true
				expect(q.reward > 0).to.equal(true)
			end
		end)
		it("refreshes on a new UTC day", function()
			local d = Profile.default()
			expect(Quests.refresh(d, T0, 1)).to.equal(true)
			expect(Quests.refresh(d, T0 + 100, 1)).to.equal(false)
			expect(Quests.refresh(d, T0 + DAY, 1)).to.equal(true)
			expect(d.quests.day).to.equal(Quests.dayNumber(T0 + DAY))
		end)
		it("records progress, claims once, and pays gems", function()
			local d = Profile.default()
			Quests.refresh(d, T0, 1)
			local q = d.quests.list[1]
			expect(select(2, Quests.claim(d, q.id, T0, 1))).to.equal("not_complete")
			Quests.record(d, q.kind, q.target, T0, 1)
			local gems = d.gems
			local ok, reward = Quests.claim(d, q.id, T0, 1)
			expect(ok).to.equal(true)
			expect(d.gems).to.equal(gems + reward)
			expect(select(2, Quests.claim(d, q.id, T0, 1))).to.equal("already_claimed")
			expect(select(2, Quests.claim(d, "fake", T0, 1))).to.equal("bad_quest")
			expect(select(2, Quests.claim(d, 7, T0, 1))).to.equal("bad_quest")
		end)
		it("endless quests track the best wave rather than summing", function()
			local d = Profile.default()
			d.quests = {
				day = Quests.dayNumber(T0),
				list = {
					{ id = "x", kind = "endless", target = 15, progress = 0, reward = 50, claimed = false },
				},
			}
			Quests.record(d, "endless", 8, T0, 1)
			Quests.record(d, "endless", 5, T0, 1)
			expect(d.quests.list[1].progress).to.equal(8)
		end)
		it("ignores invalid amounts", function()
			local d = Profile.default()
			Quests.refresh(d, T0, 1)
			for _, bad in { -5, 0, 0 / 0 } do
				Quests.record(d, d.quests.list[1].kind, bad, T0, 1)
			end
			expect(d.quests.list[1].progress).to.equal(0)
		end)
	end)

	describe("Login reward", function()
		it("claims once per day and grows the streak", function()
			local d = Profile.default()
			local g = d.gems
			local ok, r = Quests.claimDaily(d, T0)
			expect(ok).to.equal(true)
			expect(r.streak).to.equal(1)
			expect(d.gems).to.equal(g + Quests.DAILY_REWARDS[1])
			expect(select(2, Quests.claimDaily(d, T0 + 60))).to.equal("already_claimed")
			local _, r2 = Quests.claimDaily(d, T0 + DAY)
			expect(r2.streak).to.equal(2)
		end)
		it("resets after a missed day and gives a ticket on day 7", function()
			local d = Profile.default()
			for i = 0, 6 do
				Quests.claimDaily(d, T0 + i * DAY)
			end
			expect(d.daily.streak).to.equal(7)
			expect(d.summonTickets).to.equal(1)
			local _, r = Quests.claimDaily(d, T0 + 9 * DAY)
			expect(r.streak).to.equal(1)
		end)
	end)

	describe("Modes", function()
		it("endless pays milestone gems every 10 waves", function()
			local m = MatchFactory.create("neon_avenue", "endless", { { userId = 1, loadout = {} } })
			m.wavesCleared = 25
			expect(m:resultGems()).to.equal(25 * 3 + 2 * 25)
		end)
		it("hard mode starts with fewer lives and volts", function()
			local n = MatchFactory.create("subway_echo", "normal", { { userId = 1, loadout = {} } })
			local h = MatchFactory.create("subway_echo", "hard", { { userId = 1, loadout = {} } })
			expect(h.sim.lives < n.sim.lives).to.equal(true)
			expect(h.players[1].volts < n.players[1].volts).to.equal(true)
		end)
		it("endless never reaches victory", function()
			local m = MatchFactory.create(
				"rooftop_fest",
				"endless",
				{ { userId = 1, loadout = {} } },
				{ intermission = 0.1 }
			)
			m:startWave(1)
			for _ = 1, 4000 do
				m:tick(0.25)
				for _, e in table.clone(m.sim.enemies) do
					m.sim:damage(e, 1e15)
				end
				if m.sim.wave >= 30 then
					break
				end
			end
			expect(m.sim.wave >= 30).to.equal(true)
			expect(m.status).to.equal("playing")
		end)
	end)
end
