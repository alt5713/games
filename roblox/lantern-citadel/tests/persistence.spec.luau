return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Leaderboard = require(ServerScriptService.Server.Engine.Leaderboard)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local Tuning = require(Shared.Game.Config.Tuning)
	local MockDataStore = require(script.Parent.mocks.MockDataStore)

	local function makeStore(ds, jobId, clock)
		return SessionStore.new({
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			retryDelay = 1,
			loadAttempts = 3,
			saveAttempts = 3,
		})
	end

	describe("DataStore saving (retry + session lock)", function()
		it("loads a fresh profile through migrations and saves it", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session =
				SessionStore.load(store, "player_1", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
			session.data.slots[1].embers = 44
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.player_1.data.slots[1].embers).to.equal(44)
			expect(ds.data.player_1.meta.lock).to.equal(nil)
		end)

		it("retries a failing load and save", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			ds:failNext(2)
			local session = SessionStore.load(store, "p", ProfileTemplate.new, ProfileMigrations.prepare)
			expect(session).to.be.ok()
			ds:failNext(2)
			expect(SessionStore.save(store, session, false)).to.equal(true)
		end)

		it("blocks a second server while the lock is fresh, then steals a stale lock", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local first = SessionStore.load(makeStore(ds, "A", clock), "p", ProfileTemplate.new)
			expect(first).to.be.ok()
			local second, reason = SessionStore.load(makeStore(ds, "B", clock), "p", ProfileTemplate.new)
			expect(second).to.equal(nil)
			expect(reason).to.equal("locked")
			clock.t += 31 * 60
			local third = SessionStore.load(makeStore(ds, "B", clock), "p", ProfileTemplate.new)
			expect(third).to.be.ok()
			expect(SessionStore.save(makeStore(ds, "A", clock), first, false)).to.equal(false)
			expect(first.lost).to.equal(true)
		end)

		it("refuses to load data written by a newer game version and releases the lock", function()
			local ds = MockDataStore.new()
			ds.data.p = { data = { version = ProfileTemplate.VERSION + 1 }, meta = { saveCount = 1 } }
			local clock = { t = 1000 }
			local session, reason = SessionStore.load(
				makeStore(ds, "A", clock),
				"p",
				ProfileTemplate.new,
				ProfileMigrations.prepare
			)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(ds.data.p.meta.lock).to.equal(nil)
		end)
	end)

	describe("profile migrations", function()
		it("repairs broken numbers, unknown cosmetics and bad shadows", function()
			local data = ProfileMigrations.prepare({
				activeSlot = 9,
				slots = {
					{ level = 99, embers = -5, banked = 0 / 0, shadow = { amount = "x" } },
					{ level = 3, embers = 10, shadow = { amount = 40, x = 1, y = 2, z = 3, droppedAt = 5 } },
				},
				cosmetics = { owned = { ["cloak:dawn_cloak"] = true, ["cloak:fake"] = true }, cloak = "fake" },
				receipts = { "a", 5 },
			})
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.slots[1].level).to.equal(Tuning.MAX_LEVEL)
			expect(data.slots[1].embers).to.equal(0)
			expect(data.slots[1].banked).to.equal(0)
			expect(data.slots[1].shadow).to.equal(nil)
			expect(data.slots[2].shadow.amount).to.equal(40)
			expect(data.activeSlot).to.equal(2)
			expect(data.cosmetics.owned["cloak:dawn_cloak"]).to.equal(true)
			expect(data.cosmetics.owned["cloak:fake"]).to.equal(nil)
			expect(data.cosmetics.cloak).to.equal("default")
			expect(#data.receipts).to.equal(1)
		end)

		it("returns a day-old shadow to the bank while loading", function()
			local data = ProfileMigrations.prepare({
				slots = {
					{
						embers = 0,
						banked = 5,
						shadow = { amount = 40, x = 0, y = 0, z = 0, droppedAt = 100 },
					},
				},
			}, 100 + Tuning.SHADOW_RETURN_SECONDS + 1)
			expect(data.slots[1].shadow).to.equal(nil)
			expect(data.slots[1].banked).to.equal(45)
		end)

		it("an empty record becomes a valid default profile", function()
			local data = ProfileMigrations.prepare({})
			expect(#data.slots).to.equal(1)
			expect(data.cosmetics.weapon).to.equal("default")
			expect(data.records.dailyDay).to.equal(-1)
		end)
	end)

	describe("daily leaderboard (lower is better)", function()
		it("keeps the fastest time and sorts ascending", function()
			local ds = MockDataStore.new()
			local board = Leaderboard.new(ds)
			Leaderboard.submit(board, 1, 900)
			Leaderboard.submit(board, 1, 1200)
			Leaderboard.submit(board, 2, 700)
			expect(ds.data["1"]).to.equal(900)
			local top = Leaderboard.top(board, 10)
			expect(top[1].userId).to.equal(2)
			expect(top[2].value).to.equal(900)
		end)
	end)
end
