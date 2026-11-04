-- 예시 데이터: 저장 레코드·잡 id·시각은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Leaderboard = require(ServerScriptService.Server.Engine.Leaderboard)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Tuning = require(Game.Config.Tuning)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local function makeStore(ds, jobId, clock, attempts)
		return SessionStore.new({
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			loadAttempts = attempts or 3,
		})
	end

	local function load(store, key)
		return SessionStore.load(store, key or "p1", ProfileTemplate.new, ProfileMigrations.prepare)
	end

	describe("Persistence: profile round trip", function()
		it("saves mining, trade, contracts and fuel and loads them back", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			local session = load(store)
			local p = session.data
			Actions.skipTutorial(p)
			H.load(p, "blue_crystal", 3)
			Actions.acceptContract(p, "c01_iron", H.docked())
			p.fuel = 42
			p.credits = 999
			p.stats.tradeVolume = 1234
			expect(SessionStore.save(store, session, true)).to.equal(true)

			local again = load(store).data
			expect(again.credits).to.equal(999)
			expect(again.fuel).to.equal(42)
			expect(again.cargo.items.blue_crystal).to.equal(3)
			expect(again.contracts.active.c01_iron ~= nil).to.equal(true)
			expect(again.stats.tradeVolume).to.equal(1234)
			expect(again.tutorial.done).to.equal(true)
		end)

		it("repairs bad or unknown data on load", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			ds.data.p1 = {
				data = {
					credits = -5,
					fuel = 9999,
					ships = { owned = { ghost = true }, equipped = "ghost" },
					zones = { unlocked = { nowhere = true }, current = "nowhere" },
					cargo = { items = { iron_ore = 2, fake = 3 }, used = 500 },
					cargoCost = { fake = 10, supply_tea = 50 },
					contracts = { active = { gone = { acceptedAt = 0 } }, lastDone = {}, completed = 0 },
					upgrades = { power = 2.7, warp = 9 },
					stats = { tradeVolume = 0 / 0 },
				},
				meta = { createdAt = 0, saveCount = 0 },
			}
			local data = load(makeStore(ds, "A", clock)).data
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.credits).to.equal(0)
			expect(data.fuel).to.equal(90)
			expect(data.ships.equipped).to.equal("sparrow")
			expect(data.ships.owned.ghost).to.equal(nil)
			expect(data.zones.current).to.equal("anchor")
			expect(data.zones.unlocked.nowhere).to.equal(nil)
			expect(data.cargo.items.fake).to.equal(nil)
			expect(data.cargo.used).to.equal(2)
			expect(next(data.cargoCost)).to.equal(nil)
			expect(data.contracts.active.gone).to.equal(nil)
			expect(data.upgrades.power).to.equal(2)
			expect(data.upgrades.warp).to.equal(nil)
			expect(data.stats.tradeVolume).to.equal(0)
		end)
	end)

	describe("Persistence: session lock and retries", function()
		it("a second server cannot load while the first holds the lock", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local first = makeStore(ds, "A", clock)
			local session = load(first)
			local second = makeStore(ds, "B", clock, 2)
			local other, reason = load(second)
			expect(other).to.equal(nil)
			expect(reason).to.equal("locked")
			SessionStore.save(first, session, true)
			expect(load(second) ~= nil).to.equal(true)
		end)

		it("a stale lock (crashed server) is taken over and the old session stops saving", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local first = makeStore(ds, "A", clock)
			local session = load(first)
			clock.t = 31 * 60
			local second = makeStore(ds, "B", clock)
			expect(load(second) ~= nil).to.equal(true)
			session.data.credits = 5
			expect(SessionStore.save(first, session, false)).to.equal(false)
			expect(session.lost).to.equal(true)
		end)

		it("retries transient DataStore failures on load and save", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			ds:failNext(2)
			local session = load(store)
			expect(session ~= nil).to.equal(true)
			ds:failNext(2)
			session.data.credits = 10
			expect(SessionStore.save(store, session, false)).to.equal(true)
			expect(ds.data.p1.data.credits).to.equal(10)
		end)

		it("refuses to load data written by a newer server version", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			ds.data.p1 =
				{ data = { version = ProfileTemplate.VERSION + 1 }, meta = { createdAt = 0, saveCount = 0 } }
			local session, reason = load(makeStore(ds, "A", clock))
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(ds.data.p1.meta.lock).to.equal(nil)
		end)
	end)

	describe("Leaderboard: total trade volume", function()
		it("ranks by trade volume using this game's store settings", function()
			expect(Tuning.LEADERBOARD_FIELD).to.equal("stats.tradeVolume")
			expect(Tuning.PROFILE_STORE ~= "StardustProfiles_v1").to.equal(true)
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			Leaderboard.submit(board, 1, 500)
			Leaderboard.submit(board, 2, 50000)
			local top = Leaderboard.top(board, 10)
			expect(top[1].userId).to.equal(2)
			expect(top[1].value).to.equal(50000)
		end)
	end)
end
