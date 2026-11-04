return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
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
			session.data.hints.tokens = 4
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.player_1.data.hints.tokens).to.equal(4)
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
			-- 잠금을 잃은 서버는 더 이상 덮어쓰지 않는다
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
			expect(ds.data.p.data.version).to.equal(ProfileTemplate.VERSION + 1)
		end)
	end)
end
