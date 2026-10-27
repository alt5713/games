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
	end)
end
