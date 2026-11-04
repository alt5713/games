return function()
	local function setup(jobId, store)
		local ds = store or Mocks.DataStoreService.new()
		local clock = Mocks.Clock.new(1000)
		local ctx = Loader.new()
		local DataService = ctx:server("Services/DataService")
		local svc = DataService.new({ dataStoreService = ds, jobId = jobId or "jobA", now = clock.now })
		return svc, ds, clock, DataService
	end

	describe("DataService", function()
		it("creates a default profile and takes the session lock", function()
			local svc, ds = setup()
			local data = svc:load(1)
			expect(data).to.be.ok()
			expect(data.gems).to.equal(300)
			local record = ds:GetDataStore("NBT_Profiles_v1").data["u_1"]
			expect(record.lock.jobId).to.equal("jobA")
		end)

		it("persists changes across sessions after release", function()
			local svc, ds = setup()
			svc:load(1)
			svc:update(1, function(d)
				d.gems = 777
				return true
			end)
			expect(svc:release(1)).to.equal(true)
			local svc2 = setup("jobB", ds)
			expect(svc2:load(1).gems).to.equal(777)
		end)

		it("refuses to load while another server holds a fresh lock", function()
			local svcA, ds = setup("jobA")
			svcA:load(1)
			local svcB = setup("jobB", ds)
			local data, err = svcB:load(1)
			expect(data).to.equal(nil)
			expect(err).to.equal("session_locked")
		end)

		it("takes over a stale lock", function()
			local svcA, ds, _, DataService = setup("jobA")
			svcA:load(1)
			local clockB = Mocks.Clock.new(1000 + DataService.LOCK_TIMEOUT + 1)
			local svcB = DataService.new({ dataStoreService = ds, jobId = "jobB", now = clockB.now })
			expect(svcB:load(1)).to.be.ok()
			-- 원래 서버는 이제 저장하면 안 된다
			local ok, err = svcA:save(1)
			expect(ok).to.equal(false)
			expect(err).to.equal("lock_lost")
		end)

		it("retries transient DataStore failures", function()
			local svc, ds = setup()
			ds.failNext = 2
			expect(svc:load(1)).to.be.ok()
		end)

		it("reports persistent DataStore failures", function()
			local svc, ds = setup()
			ds.failNext = 99
			local data, err = svc:load(1)
			expect(data).to.equal(nil)
			expect(string.find(err, "datastore_error", 1, true) ~= nil).to.equal(true)
		end)

		it("save without load fails; update marks dirty; autosave clears it", function()
			local svc = setup()
			expect(select(2, svc:save(5))).to.equal("not_loaded")
			svc:load(5)
			svc:update(5, function(d)
				d.gems += 1
				return true
			end)
			expect(svc.dirty[5]).to.equal(true)
			svc:autosave()
			expect(svc.dirty[5]).to.equal(nil)
		end)

		it("releaseAll saves and unlocks everyone", function()
			local svc, ds = setup()
			svc:load(1)
			svc:load(2)
			svc:releaseAll()
			local store = ds:GetDataStore("NBT_Profiles_v1")
			expect(store.data["u_1"].lock).to.equal(nil)
			expect(store.data["u_2"].lock).to.equal(nil)
			expect(svc:get(1)).to.equal(nil)
		end)

		it("backoff grows exponentially with jitter and a cap", function()
			local svc, _, _, DataService = setup()
			svc.random = function()
				return 0.5 -- 지터 중앙값 → 정확히 base
			end
			expect(svc:backoff(1)).to.equal(DataService.BACKOFF_BASE)
			expect(svc:backoff(2)).to.equal(DataService.BACKOFF_BASE * 2)
			expect(svc:backoff(3)).to.equal(DataService.BACKOFF_BASE * 4)
			expect(svc:backoff(10)).to.equal(DataService.BACKOFF_MAX)
			svc.random = function()
				return 1
			end
			expect(svc:backoff(10)).to.equal(DataService.BACKOFF_MAX * 1.25)
		end)

		it("waits between retries and counts them", function()
			local ds = Mocks.DataStoreService.new()
			local waits = {}
			local DataService = Loader.new():server("Services/DataService")
			local svc = DataService.new({
				dataStoreService = ds,
				jobId = "jobA",
				now = function()
					return 1000
				end,
				wait = function(t)
					table.insert(waits, t)
				end,
				random = function()
					return 0.5
				end,
			})
			ds.failNext = 3
			expect(svc:load(1)).to.be.ok()
			expect(#waits).to.equal(3)
			expect(waits[1] < waits[2] and waits[2] < waits[3]).to.equal(true)
			expect(svc.stats.retries).to.equal(3)
		end)
	end)

	describe("DataService session lock edge cases", function()
		it("does not overwrite data after another server took over and released", function()
			local svcA, ds, _, DataService = setup("jobA")
			local lost = {}
			svcA.onLockLost = function(userId)
				table.insert(lost, userId)
			end
			svcA:load(1)
			-- 서버 B 가 오래된 락을 인수 → 저장 → 해제 (락 없음 상태)
			local svcB = DataService.new({
				dataStoreService = ds,
				jobId = "jobB",
				now = function()
					return 1000 + DataService.LOCK_TIMEOUT + 5
				end,
			})
			svcB:load(1)
			svcB:update(1, function(d)
				d.gems = 5000
				return true
			end)
			svcB:release(1)
			-- A 의 늦은 저장은 거부되고 메모리 프로필도 버린다
			svcA:update(1, function(d)
				d.gems = 1
				return true
			end)
			local ok, err = svcA:save(1)
			expect(ok).to.equal(false)
			expect(err).to.equal("lock_lost")
			expect(svcA:get(1)).to.equal(nil)
			expect(lost[1]).to.equal(1)
			expect(ds:GetDataStore("NBT_Profiles_v1").data["u_1"].data.gems).to.equal(5000)
		end)

		it("same server, new session: a stale in-memory session cannot clobber", function()
			local svc, ds = setup("jobA")
			svc:load(1)
			local record = ds:GetDataStore("NBT_Profiles_v1").data["u_1"]
			record.lock.session = "jobA#999" -- 같은 jobId 의 다른 세션(재접속)
			expect(select(2, svc:save(1))).to.equal("lock_lost")
		end)

		it("concurrent loads of the same user share one lock acquisition", function()
			local ds = Mocks.DataStoreService.new()
			local store = ds:GetDataStore("NBT_Profiles_v1")
			local inner = store.UpdateAsync
			local calls = 0
			store.UpdateAsync = function(s, k, fn)
				calls += 1
				coroutine.yield() -- 네트워크 대기 흉내
				return inner(s, k, fn)
			end
			local DataService = Loader.new():server("Services/DataService")
			local svc = DataService.new({
				dataStoreService = ds,
				jobId = "jobA",
				now = function()
					return 1000
				end,
				wait = function()
					coroutine.yield()
				end,
			})
			local results = {}
			local co1 = coroutine.create(function()
				results[1] = svc:load(7)
			end)
			local co2 = coroutine.create(function()
				results[2] = svc:load(7)
			end)
			for _ = 1, 10 do
				for _, co in { co1, co2 } do
					if coroutine.status(co) == "suspended" then
						assert(coroutine.resume(co))
					end
				end
			end
			expect(results[1]).to.be.ok()
			expect(results[1]).to.equal(results[2])
			expect(calls).to.equal(1)
		end)

		it("a save requested during an in-flight save is merged and ordered", function()
			local ds = Mocks.DataStoreService.new()
			local store = ds:GetDataStore("NBT_Profiles_v1")
			local inner = store.UpdateAsync
			local DataService = Loader.new():server("Services/DataService")
			local svc = DataService.new({
				dataStoreService = ds,
				jobId = "jobA",
				now = function()
					return 1000
				end,
				wait = function()
					coroutine.yield()
				end,
			})
			svc:load(3)
			local writes = 0
			store.UpdateAsync = function(s, k, fn)
				coroutine.yield()
				writes += 1
				return inner(s, k, fn)
			end
			local autosave = coroutine.create(function()
				svc:save(3, false)
			end)
			assert(coroutine.resume(autosave)) -- 저장 진행 중(yield)
			svc:update(3, function(d)
				d.gems = 4242
				return true
			end)
			local leave = coroutine.create(function()
				svc:release(3)
			end)
			assert(coroutine.resume(leave))
			for _ = 1, 10 do
				for _, co in { autosave, leave } do
					if coroutine.status(co) == "suspended" then
						assert(coroutine.resume(co))
					end
				end
			end
			local record = store.data["u_3"]
			expect(record.lock).to.equal(nil) -- 마지막 쓰기는 해제
			expect(record.data.gems).to.equal(4242)
			expect(writes).to.equal(2)
		end)
	end)

	describe("Profile versions", function()
		it("migrates v1 data (no tutorial/sessions) to the current version", function()
			local svc, ds = setup()
			ds:GetDataStore("NBT_Profiles_v1").data["u_9"] = {
				data = {
					version = 1,
					gems = 123,
					stats = { matches = 4, playSeconds = 600 },
					units = { u1 = { defId = "kick_drummer", evolved = false, obtainedAt = 0 } },
					loadout = { "u1" },
				},
			}
			local data = svc:load(9)
			local Profile = Loader.new():shared("Meta/Profile")
			expect(data.version).to.equal(Profile.VERSION)
			expect(data.gems).to.equal(123)
			expect(data.tutorial.done).to.equal(true) -- 매치 경험이 있으면 튜토리얼 생략
			expect(data.sessions.totalSeconds).to.equal(600)
		end)

		it("treats data without a version as v1", function()
			local Profile = Loader.new():shared("Meta/Profile")
			local d = Profile.migrate({ gems = 5, stats = { matches = 0 } }, 1)
			expect(d.version).to.equal(Profile.VERSION)
			expect(d.tutorial.done).to.equal(false)
		end)

		it("refuses to load (and never overwrites) data from a newer version", function()
			local svc, ds = setup()
			local Profile = Loader.new():shared("Meta/Profile")
			local stored = { data = { version = Profile.VERSION + 1, gems = 99, future = true } }
			ds:GetDataStore("NBT_Profiles_v1").data["u_8"] = stored
			local data, err = svc:load(8)
			expect(data).to.equal(nil)
			expect(err).to.equal("newer_version")
			local after = ds:GetDataStore("NBT_Profiles_v1").data["u_8"]
			expect(after.data.future).to.equal(true)
			expect(after.lock).to.equal(nil)
		end)

		it("every version below the current one has a migration", function()
			local Profile = Loader.new():shared("Meta/Profile")
			for v = 1, Profile.VERSION - 1 do
				expect(type(Profile.MIGRATIONS[v])).to.equal("function")
			end
		end)
	end)
end
