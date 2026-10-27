-- 예시 데이터: 날짜·보상·플레이어 수는 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Boosts = require(Engine.Monetization.Boosts)
	local Day = require(Engine.Util.Day)
	local GroupTarget = require(Engine.Events.GroupTarget)
	local Actions = require(Game.Actions)
	local Daily = require(Game.Config.Daily)
	local Raid = require(Game.Config.Raid)
	local RaidRules = require(Game.RaidRules)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	describe("Daily login", function()
		it("pays once a day and builds a streak, day 4 adds market intel", function()
			local p = H.veteran()
			local reward, streak = Actions.claimDaily(p, H.ctx())
			expect(streak).to.equal(1)
			expect(reward.credits).to.equal(Daily.loginRewards[1].credits)
			expect((Actions.claimDaily(p, H.ctx()))).to.equal(nil)
			for d = 1, 3 do
				Actions.claimDaily(p, H.ctx({ now = H.NOW + d * Day.SECONDS }))
			end
			expect(p.daily.streak).to.equal(4)
			expect(Boosts.remaining(p.boosts, "intel", H.NOW + 3 * Day.SECONDS) > 0).to.equal(true)
		end)

		it("missing a day resets the streak", function()
			local p = H.veteran()
			Actions.claimDaily(p, H.ctx())
			local _, streak = Actions.claimDaily(p, H.ctx({ now = H.NOW + 2 * Day.SECONDS }))
			expect(streak).to.equal(1)
		end)
	end)

	describe("Daily quests and playtime", function()
		it("picks 3 quests per day, same for every server", function()
			local a, b = H.veteran(), H.veteran()
			Actions.refreshDaily(a, H.ctx())
			Actions.refreshDaily(b, H.ctx())
			expect(#a.quests.ids).to.equal(Daily.QUESTS_PER_DAY)
			expect(table.concat(a.quests.ids, ",")).to.equal(table.concat(b.quests.ids, ","))
		end)

		it("mining, contracts and trading advance matching quests", function()
			local p = H.veteran()
			Actions.refreshDaily(p, H.ctx())
			p.quests.ids = { "mine_10", "contract_1", "trade_2" }
			p.quests.progress = { 0, 0, 0 }
			p.quests.claimed = { false, false, false }
			for _ = 1, 10 do
				Actions.mine(p, "rock_iron", 0.7, H.ctx(), H.roll(0))
			end
			expect(p.quests.progress[1]).to.equal(10)
			p.credits = 500
			Actions.buyGood(p, H.docked(), "supply_tea", 1)
			Actions.buyGood(p, H.docked(), "supply_tea", 1)
			expect(p.quests.progress[3]).to.equal(2)
			local before = p.credits
			expect(Actions.claimQuest(p, 1, H.ctx())).to.equal(200)
			expect(p.credits).to.equal(before + 200)
			expect(Actions.claimQuest(p, 1, H.ctx())).to.equal(nil)
			expect(Actions.claimQuest(p, 2, H.ctx())).to.equal(nil)
		end)

		it("10 minutes of play opens today's box once", function()
			local p = H.veteran()
			Actions.tickPlaytime(p, H.ctx(), 300) -- one tick counts at most 60 s (engine clamp)
			expect(Actions.claimPlaytime(p, H.ctx())).to.equal(nil)
			for _ = 1, 18 do
				Actions.tickPlaytime(p, H.ctx(), 30)
			end
			expect(Actions.claimPlaytime(p, H.ctx())).to.equal(Daily.PLAYTIME_REWARD)
			expect(Actions.claimPlaytime(p, H.ctx())).to.equal(nil)
		end)

		it("today's vein and demand change from day to day", function()
			local seenSites, seenDemand = {}, {}
			for d = 0, 30 do
				seenSites[Actions.featuredSite(d)] = true
				local station, item = Actions.dailyDemand(d)
				seenDemand[station .. item] = true
			end
			local sites, demands = 0, 0
			for _ in seenSites do
				sites += 1
			end
			for _ in seenDemand do
				demands += 1
			end
			expect(sites > 3).to.equal(true)
			expect(demands > 5).to.equal(true)
		end)
	end)

	describe("Pirate raid (PvE)", function()
		it("only happens in yellow systems with players", function()
			expect(RaidRules.pickSystem({ anchor = 10 })).to.equal(nil)
			expect(RaidRules.pickSystem({ anchor = 10, sunset = 1 })).to.equal("sunset")
			expect(RaidRules.pickSystem({ sunset = 1, abyss = 3 })).to.equal("abyss")
			expect(RaidRules.isSafe("anchor")).to.equal(true)
			expect(RaidRules.isSafe("abyss")).to.equal(false)
		end)

		it("pirate HP scales with players and damage with laser power", function()
			expect(RaidRules.pirateHp(1)).to.equal(Raid.HP_PER_PIRATE + Raid.HP_PER_PLAYER)
			expect(RaidRules.pirateHp(4) > RaidRules.pirateHp(1)).to.equal(true)
			expect(RaidRules.damage(2, 0.5)).to.equal(2 * Raid.DAMAGE_PER_POWER * 0.5)
			expect(RaidRules.damage(2, 99)).to.equal(2 * Raid.DAMAGE_PER_POWER)
		end)

		it("a full raid: hits are recorded, the pool is shared by contribution", function()
			local a, b = H.veteran(), H.veteran()
			local state = GroupTarget.newState()
			GroupTarget.start(state, 100, 0, Raid.DURATION)
			local da = GroupTarget.hit(state, 1, 75, 1)
			local db = GroupTarget.hit(state, 2, 50, 2) -- only 25 left
			Actions.recordRaidHit(a, da, H.ctx())
			Actions.recordRaidHit(b, db, H.ctx())
			expect(state.phase).to.equal("defeated")
			local payouts = GroupTarget.payouts(state, Raid.POOL, Raid.PARTICIPATION)
			Actions.grantRaidReward(a, payouts[1].credits, true, H.NOW)
			Actions.grantRaidReward(b, payouts[2].credits, true, H.NOW)
			expect(a.credits).to.equal(Raid.PARTICIPATION + math.floor(Raid.POOL * 0.75))
			expect(b.credits).to.equal(Raid.PARTICIPATION + math.floor(Raid.POOL * 0.25))
			expect(a.stats.raidHits).to.equal(75)
			expect(a.stats.raidsWon).to.equal(1)
		end)

		it("a lost raid still pays participation and takes nothing away", function()
			local p = H.veteran()
			H.load(p, "iron_ore", 5)
			local state = GroupTarget.newState()
			GroupTarget.start(state, 1000, 0, Raid.DURATION)
			GroupTarget.hit(state, 1, 10, 1)
			GroupTarget.update(state, Raid.DURATION + 1)
			expect(state.phase).to.equal("expired")
			local payouts = GroupTarget.payouts(state, Raid.POOL, Raid.PARTICIPATION)
			local before = p.credits
			Actions.grantRaidReward(p, payouts[1].credits, false, H.NOW)
			expect(p.credits).to.equal(before + Raid.PARTICIPATION)
			expect(p.cargo.items.iron_ore).to.equal(5)
			expect(p.stats.raidsWon).to.equal(0)
		end)
	end)
end
