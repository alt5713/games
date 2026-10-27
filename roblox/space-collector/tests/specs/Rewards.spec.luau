return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local DailyReward = require(Engine.Rewards.DailyReward)
	local DailyQuests = require(Engine.Rewards.DailyQuests)
	local Playtime = require(Engine.Rewards.Playtime)
	local Boosts = require(Engine.Monetization.Boosts)
	local Day = require(Engine.Util.Day)
	local Hash = require(Engine.Util.Hash)
	local Daily = require(ReplicatedStorage.Shared.Game.Config.Daily)

	describe("DailyReward", function()
		it("claims once per day", function()
			local s = DailyReward.newState()
			local reward, streak = DailyReward.claim(s, 100, Daily.loginRewards)
			expect(reward.credits).to.equal(100)
			expect(streak).to.equal(1)
			expect((DailyReward.claim(s, 100, Daily.loginRewards))).to.equal(nil)
		end)

		it("continues a streak on consecutive days and wraps after 7", function()
			local s = DailyReward.newState()
			for day = 1, 7 do
				local _, streak = DailyReward.claim(s, 100 + day, Daily.loginRewards)
				expect(streak).to.equal(day)
			end
			local reward = DailyReward.claim(s, 108, Daily.loginRewards)
			expect(reward.credits).to.equal(Daily.loginRewards[1].credits)
		end)

		it("resets the streak after a missed day", function()
			local s = DailyReward.newState()
			DailyReward.claim(s, 10, Daily.loginRewards)
			DailyReward.claim(s, 11, Daily.loginRewards)
			local _, streak = DailyReward.claim(s, 13, Daily.loginRewards)
			expect(streak).to.equal(1)
		end)
	end)

	describe("DailyQuests", function()
		it("picks the same distinct quests for the same day", function()
			local a = DailyQuests.pick(500, Daily.questPool, 3)
			local b = DailyQuests.pick(500, Daily.questPool, 3)
			expect(#a).to.equal(3)
			for i = 1, 3 do
				expect(a[i]).to.equal(b[i])
			end
			expect(a[1] ~= a[2] and a[2] ~= a[3] and a[1] ~= a[3]).to.equal(true)
		end)

		it("changes quests on a new day", function()
			local different = false
			local base = DailyQuests.pick(1, Daily.questPool, 3)
			for day = 2, 10 do
				local other = DailyQuests.pick(day, Daily.questPool, 3)
				if table.concat(other, ",") ~= table.concat(base, ",") then
					different = true
				end
			end
			expect(different).to.equal(true)
		end)

		it("tracks progress and pays once", function()
			local pool = { { id = "c3", kind = "collect", target = 3, reward = 50 } }
			local byId = { c3 = pool[1] }
			local s = DailyQuests.newState()
			DailyQuests.refresh(s, 1, pool, 1)
			expect(DailyQuests.claim(s, byId, 1)).to.equal(nil)
			DailyQuests.record(s, byId, "collect", 2)
			local finished = DailyQuests.record(s, byId, "collect", 5)
			expect(finished[1]).to.equal(1)
			expect(s.progress[1]).to.equal(3)
			expect(DailyQuests.claim(s, byId, 1)).to.equal(50)
			expect(DailyQuests.claim(s, byId, 1)).to.equal(nil)
		end)

		it("matches item-specific quests only for that item", function()
			local pool = { { id = "d", kind = "collectItem", itemId = "stardust", target = 2, reward = 1 } }
			local byId = { d = pool[1] }
			local s = DailyQuests.newState()
			DailyQuests.refresh(s, 1, pool, 1)
			DailyQuests.record(s, byId, "collectItem", 1, "scrap_can")
			expect(s.progress[1]).to.equal(0)
			DailyQuests.record(s, byId, "collectItem", 1, "stardust")
			expect(s.progress[1]).to.equal(1)
		end)

		it("refresh keeps the same day's progress", function()
			local s = DailyQuests.newState()
			DailyQuests.refresh(s, 5, Daily.questPool, 3)
			s.progress[1] = 7
			expect(DailyQuests.refresh(s, 5, Daily.questPool, 3)).to.equal(false)
			expect(s.progress[1]).to.equal(7)
			expect(DailyQuests.refresh(s, 6, Daily.questPool, 3)).to.equal(true)
			expect(s.progress[1]).to.equal(0)
		end)
	end)

	describe("Playtime", function()
		it("unlocks the box after the goal and resets daily", function()
			local s = Playtime.newState()
			for _ = 1, 9 do
				Playtime.tick(s, 1, 60)
			end
			expect(Playtime.claim(s, 1, 600)).to.equal(false)
			Playtime.tick(s, 1, 60)
			expect(Playtime.claim(s, 1, 600)).to.equal(true)
			expect(Playtime.claim(s, 1, 600)).to.equal(false)
			Playtime.tick(s, 2, 1)
			expect(s.seconds).to.equal(1)
			expect(s.claimed).to.equal(false)
		end)

		it("clamps big ticks", function()
			local s = Playtime.newState()
			Playtime.tick(s, 1, 10000)
			expect(s.seconds).to.equal(60)
		end)
	end)

	describe("Boosts", function()
		it("stacks and caps", function()
			local b = {}
			Boosts.add(b, "suction", 1800, 1000)
			Boosts.add(b, "suction", 1800, 1000)
			expect(Boosts.remaining(b, "suction", 1000)).to.equal(3600)
			Boosts.add(b, "suction", 10 ^ 6, 1000)
			expect(Boosts.remaining(b, "suction", 1000)).to.equal(Boosts.MAX_SECONDS)
			expect(Boosts.isActive(b, "suction", 1000 + Boosts.MAX_SECONDS)).to.equal(false)
		end)
	end)

	describe("Day / Hash", function()
		it("computes UTC day indices", function()
			expect(Day.index(0)).to.equal(0)
			expect(Day.index(86399)).to.equal(0)
			expect(Day.index(86400)).to.equal(1)
			expect(Day.secondsUntilNext(86400 - 10)).to.equal(10)
		end)

		it("is deterministic and within range", function()
			local a, b = Hash.rng(42), Hash.rng(42)
			for _ = 1, 100 do
				local x = Hash.next(a)
				expect(x).to.equal(Hash.next(b))
				expect(x >= 0 and x < 1).to.equal(true)
			end
			local r = Hash.rng(7)
			for _ = 1, 100 do
				local n = Hash.int(r, 3)
				expect(n >= 1 and n <= 3).to.equal(true)
			end
			expect(Hash.weighted(Hash.rng(1), { 0, 0 })).to.equal(nil)
			expect(Hash.weighted(Hash.rng(1), { 0, 5 })).to.equal(2)
		end)
	end)
end
