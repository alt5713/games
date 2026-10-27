return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)

	local function makeStore(store, jobId, clock)
		return SessionStore.new({
			store = store,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			retryDelay = 1,
			loadAttempts = 3,
		})
	end

	local function default()
		return { credits = 0 }
	end

	describe("SessionStore", function()
		it("creates default data and takes the lock", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local session = SessionStore.load(makeStore(ds, "A", clock), "p1", default)
			expect(session).to.be.ok()
			expect(session.data.credits).to.equal(0)
			expect(ds.data.p1.meta.lock.jobId).to.equal("A")
		end)

		it("refuses to load while another server holds a fresh lock", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			SessionStore.load(makeStore(ds, "A", clock), "p1", default)
			local session, reason = SessionStore.load(makeStore(ds, "B", clock), "p1", default)
			expect(session).to.equal(nil)
			expect(reason).to.equal("locked")
		end)

		it("steals a stale lock after the timeout (crashed server)", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			SessionStore.load(makeStore(ds, "A", clock), "p1", default)
			clock.t += 31 * 60
			local session = SessionStore.load(makeStore(ds, "B", clock), "p1", default)
			expect(session).to.be.ok()
			expect(ds.data.p1.meta.lock.jobId).to.equal("B")
		end)

		it("saves, releases and lets the next server load the data", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local a = makeStore(ds, "A", clock)
			local session = SessionStore.load(a, "p1", default)
			session.data.credits = 42
			expect(SessionStore.save(a, session, true)).to.equal(true)
			expect(session.active).to.equal(false)
			expect(ds.data.p1.meta.lock).to.equal(nil)
			local next = SessionStore.load(makeStore(ds, "B", clock), "p1", default)
			expect(next.data.credits).to.equal(42)
		end)

		it("does not overwrite after losing the lock", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local a = makeStore(ds, "A", clock)
			local session = SessionStore.load(a, "p1", default)
			clock.t += 31 * 60
			local b = makeStore(ds, "B", clock)
			local other = SessionStore.load(b, "p1", default)
			other.data.credits = 7
			SessionStore.save(b, other)
			session.data.credits = 999
			expect(SessionStore.save(a, session)).to.equal(false)
			expect(session.lost).to.equal(true)
			expect(ds.data.p1.data.credits).to.equal(7)
		end)

		it("does not let a quick rejoin on the same server steal a live session", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local old = SessionStore.load(store, "p1", default)
			old.data.credits = 10
			-- 이전 세션의 해제 저장이 끝나기 전에 같은 서버에서 다시 로드
			local _, reason = SessionStore.load(store, "p1", default)
			expect(reason).to.equal("locked")
			SessionStore.save(store, old, true)
			local fresh = SessionStore.load(store, "p1", default)
			expect(fresh.data.credits).to.equal(10)
			fresh.data.credits = 11
			expect(SessionStore.save(store, fresh)).to.equal(true)
			expect(fresh.lost).to.equal(false)
		end)

		it("releases the lock and fails cleanly when prepare throws", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session, reason = SessionStore.load(store, "p1", default, function()
				error("bad migration")
			end)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
			expect(ds.data.p1.meta.lock).to.equal(nil)
		end)

		it("retries transient DataStore errors", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			ds:failNext(2)
			local session = SessionStore.load(makeStore(ds, "A", clock), "p1", default)
			expect(session).to.be.ok()
			ds:failNext(1)
			session.data.credits = 5
			expect(SessionStore.save(makeStore(ds, "A", clock), session)).to.equal(true)
			expect(ds.data.p1.data.credits).to.equal(5)
		end)

		it("gives up with 'error' after repeated failures", function()
			local ds = MockDataStore.new()
			ds:failNext(10)
			local session, reason = SessionStore.load(makeStore(ds, "A", { t = 0 }), "p1", default)
			expect(session).to.equal(nil)
			expect(reason).to.equal("error")
		end)

		it("does not share table references with the stored copy", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local store = makeStore(ds, "A", clock)
			local session = SessionStore.load(store, "p1", default)
			session.data.credits = 1
			SessionStore.save(store, session)
			session.data.credits = 2
			expect(ds.data.p1.data.credits).to.equal(1)
		end)
	end)
end
