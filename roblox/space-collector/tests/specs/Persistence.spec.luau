return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Leaderboard = require(ServerScriptService.Server.Engine.Leaderboard)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local Game = ReplicatedStorage.Shared.Game
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local Actions = require(Game.Actions)

	local function makeStore(ds, jobId, clock)
		return SessionStore.new({
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			loadAttempts = 3,
		})
	end

	describe("Profile persistence", function()
		it("creates a fresh profile and round-trips progress", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p1", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session.data.ships.equipped).to.equal("sparrow")
			Actions.collect(session.data, "stardust", { now = 0, passes = {} })
			session.data.credits = 321
			expect(SessionStore.save(store, session, true)).to.equal(true)

			local again = SessionStore.load(store, "p1", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(again.data.credits).to.equal(321)
			expect(again.data.cargo.items.stardust).to.equal(1)
			expect(again.data.discovery.stardust).to.equal(1)
		end)

		it("migrates version-less data and repairs bad fields", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			ds.data.p1 = {
				data = {
					credits = -50,
					ships = { owned = {}, equipped = "ghost_ship" },
					zones = { unlocked = {}, current = "nowhere" },
					cargo = { items = { stardust = 2, fake = 9 }, used = 999 },
				},
				meta = { createdAt = 0, saveCount = 0 },
			}
			local session = SessionStore.load(
				makeStore(ds, "A", clock),
				"p1",
				ProfileTemplate.new,
				ProfileMigrations.prepare
			)
			local data = session.data
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.credits).to.equal(0)
			expect(data.ships.equipped).to.equal("sparrow")
			expect(data.ships.owned.sparrow).to.equal(true)
			expect(data.zones.current).to.equal("meadow")
			expect(data.cargo.items.fake).to.equal(nil)
			expect(data.cargo.used).to.equal(2)
			expect(data.upgrades.radius).to.equal(0)
			expect(type(data.receipts)).to.equal("table")
		end)

		it("refuses data written by a newer server version", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			ds.data.p1 = { data = { version = 999 }, meta = { createdAt = 0, saveCount = 0 } }
			local session, reason = SessionStore.load(
				makeStore(ds, "A", clock),
				"p1",
				ProfileTemplate.new,
				ProfileMigrations.prepare
			)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(ds.data.p1.data.version).to.equal(999)
			expect(ds.data.p1.meta.lock).to.equal(nil)
		end)

		it("session lock blocks a second server until released", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local a = makeStore(ds, "A", clock)
			local b = makeStore(ds, "B", clock)
			local sa = SessionStore.load(a, "p1", ProfileTemplate.new, ProfileMigrations.prepare)
			local sb, reason = SessionStore.load(b, "p1", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(sb).to.equal(nil)
			expect(reason).to.equal("locked")
			SessionStore.save(a, sa, true)
			expect(SessionStore.load(b, "p1", ProfileTemplate.new, ProfileMigrations.prepare)).to.be.ok()
		end)

		it("retries transient DataStore failures on save", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p1", ProfileTemplate.new, ProfileMigrations.prepare)
			session.data.credits = 77
			ds:failNext(2)
			expect(SessionStore.save(store, session)).to.equal(true)
			expect(ds.data.p1.data.credits).to.equal(77)
		end)
	end)

	describe("Leaderboard", function()
		it("encodes values monotonically and decodes close to the original", function()
			local prev = 0
			for _, v in { 1, 2, 10, 999, 123456, 1e12 } do
				local e = Leaderboard.encode(v)
				expect(e > prev).to.equal(true)
				prev = e
				expect(math.abs(Leaderboard.decode(e) - v) / v < 1e-6).to.equal(true)
			end
			expect(Leaderboard.encode(0)).to.equal(0)
			expect(Leaderboard.encode(0 / 0)).to.equal(0)
		end)

		it("submits only changes and lists the top entries", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			expect((Leaderboard.submit(board, 1, 500))).to.equal(true)
			expect((Leaderboard.submit(board, 1, 500))).to.equal(false)
			Leaderboard.submit(board, 2, 9000)
			local top = Leaderboard.top(board, 10)
			expect(top[1].userId).to.equal(2)
			expect(top[1].value).to.equal(9000)
			expect(top[2].userId).to.equal(1)
		end)

		it("returns nil when the store fails", function()
			local ds = MockDataStore.new()
			ds:failNext(1)
			expect(Leaderboard.top(Leaderboard.new(ds), 10)).to.equal(nil)
		end)
	end)
end
