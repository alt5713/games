return function()
	-- 폴리싱 P7 셀프 리뷰에서 재현된 버그들의 회귀 테스트
	local function firstPad(h)
		return h:shared("Config/GameConfig").MAPS[1] .. ":normal"
	end

	-- UpdateAsync 를 가상 시간으로 지연/실패시키는 DataStore 래퍼
	local function slowStores(getHarness)
		local base = Mocks.DataStoreService.new()
		local svc = { delay = 0, failNext = 0, base = base }
		function svc.GetDataStore(_, name, scope)
			local s = base:GetDataStore(name, scope)
			local w = { data = s.data }
			function w.UpdateAsync(_, k, fn)
				if svc.delay > 0 then
					getHarness().task.wait(svc.delay)
				end
				if svc.failNext > 0 then
					svc.failNext -= 1
					error("simulated 502")
				end
				return s:UpdateAsync(k, fn)
			end
			function w.GetAsync(_, k)
				return s:GetAsync(k)
			end
			function w.SetAsync(_, k, v)
				return s:SetAsync(k, v)
			end
			return w
		end
		return svc
	end

	describe("DataService review fixes", function()
		it(
			"rejoining while the leave-save is in flight loads a fresh, saveable session (no lost gems)",
			function()
				local h
				local svc = slowStores(function()
					return h
				end)
				h = ServerHarness.new({ dataStoreService = svc }):boot()
				local p = h:join(900)
				h:fire(p, "JoinQueue", firstPad(h))
				h:advance(12)
				local MS = h:service("MatchService")
				local match = MS.getMatch(p)
				match.state.wavesCleared = 2
				svc.delay = 3
				h:leave(p)
				h:advance(1)
				local p2 = h:join(900)
				h:advance(8)
				expect(MS.getMatch(p2)).to.equal(match)
				expect(h:invoke(p2, "GetProfile")).to.be.ok()
				local stored = svc.base:GetDataStore("NBT_Profiles_v1").data["u_900"]
				expect(stored.lock ~= nil).to.equal(true) -- 새 세션이 락을 갖고 있다
				match.state.wavesCleared = 5
				match.state.status = "victory"
				h:advance(1)
				local result = h:matchEvents(p2, "result")[1]
				expect(result.gems > 0).to.equal(true)
				h:advance(5)
				h:leave(p2)
				h:advance(10)
				local ModeDefs = h:shared("Sim/ModeDefs")
				local Profile = h:shared("Meta/Profile")
				local m = ModeDefs[match.modeId]
				expect(svc.base:GetDataStore("NBT_Profiles_v1").data["u_900"].data.gems).to.equal(
					Profile.STARTING_GEMS + 5 * m.gemsPerWave + m.gemsOnWin
				)
			end
		)

		it("after a failed leave-save the player can still load on the same server", function()
			local h
			local svc = slowStores(function()
				return h
			end)
			h = ServerHarness.new({ dataStoreService = svc }):boot()
			local p = h:join(901)
			svc.failNext = 20 -- 해제 저장 전부 실패 → 이 서버의 락이 남는다
			h:leave(p)
			h:advance(40)
			svc.failNext = 0
			expect(svc.base:GetDataStore("NBT_Profiles_v1").data["u_901"].lock ~= nil).to.equal(true)
			local p2 = h:join(901)
			h:advance(30)
			expect(p2.kicked).to.equal(nil)
			expect(h:invoke(p2, "GetProfile")).to.be.ok()
		end)

		it("a save merged into an in-flight one reports the real (failed) result", function()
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
				retries = 2,
			})
			svc:load(3)
			local n = 0
			store.UpdateAsync = function(s, k, fn)
				n += 1
				if n >= 2 then
					coroutine.yield()
					error("502")
				end
				local r = inner(s, k, fn)
				coroutine.yield()
				return r
			end
			local autosave = coroutine.create(function()
				svc:save(3, false)
			end)
			assert(coroutine.resume(autosave))
			svc:update(3, function(d)
				d.gems = 4242
				return true
			end)
			local res = {}
			local receipt = coroutine.create(function()
				res = { svc:save(3) }
			end)
			assert(coroutine.resume(receipt))
			for _ = 1, 30 do
				for _, co in { autosave, receipt } do
					if coroutine.status(co) == "suspended" then
						assert(coroutine.resume(co))
					end
				end
			end
			expect(res[1]).to.equal(false) -- 예전: true (영수증이 저장 안 된 채 Granted 될 수 있었음)
			expect(store.data["u_3"].data.gems ~= 4242).to.equal(true)
		end)
	end)

	describe("ReceiptProcessor review fixes", function()
		it("rollback undoes only this grant, keeping changes made while the save was pending", function()
			local ds = Mocks.DataStoreService.new()
			local ctx = Loader.new()
			local DataService = ctx:server("Services/DataService")
			local ReceiptProcessor = ctx:server("Services/ReceiptProcessor")
			local Config = ctx:shared("Monetization/Config")
			local data = DataService.new({
				dataStoreService = ds,
				jobId = "job",
				now = function()
					return 1
				end,
			})
			local profile = data:load(1)
			profile.charges.confetti = 3
			local proc = ReceiptProcessor.new({
				data = data,
				receiptStore = ds:GetDataStore("NBT_Receipts_v1"),
				isPlayerInGame = function()
					return true
				end,
				now = function()
					return 1
				end,
				productById = function()
					return Config.productByKey("confetti_10")
				end,
			})
			-- 저장 도중(대기 중) 플레이어가 폭죽 1개를 쓰고 외형을 장착했다고 가정한 뒤 저장 실패
			data.save = function()
				profile.charges.confetti -= 1
				profile.cosmetics.owned.glow_gold = true
				return false, "datastore_error"
			end
			proc:process({ PlayerId = 1, ProductId = 1, PurchaseId = "RB1" })
			expect(profile.charges.confetti).to.equal(2) -- 3 + 10 - 1 - 10
			expect(profile.cosmetics.owned.glow_gold).to.equal(true)
		end)
	end)

	describe("Engagement review fixes", function()
		it("pending referral credits are re-queued if the profile vanished mid-claim", function()
			local h
			local svc = slowStores(function()
				return h
			end)
			h = ServerHarness.new({ dataStoreService = svc }):boot()
			svc.base:GetDataStore("NBT_Referrals_v1").data["r_950"] = { pending = { 951, 952 } }
			svc.delay = 2
			local p = h:join(950)
			h:advance(2.5) -- 프로필 로드 완료, 초대 수령 UpdateAsync 대기 중
			h:leave(p)
			h:advance(20)
			local rec = svc.base:GetDataStore("NBT_Referrals_v1").data["r_950"]
			local saved = svc.base:GetDataStore("NBT_Profiles_v1").data["u_950"].data
			-- 프로필에 들어갔거나, 아니면 대기열에 다시 남아 있어야 한다 (둘 다 아니면 유실)
			local credited = saved.invites.count == 2
			local requeued = rec ~= nil and #rec.pending == 2
			expect(credited or requeued).to.equal(true)
		end)

		it("BindToClose pays the mid-match gems before releasing profiles", function()
			local h = ServerHarness.new():boot()
			local p = h:join(960)
			h:fire(p, "JoinQueue", firstPad(h))
			h:advance(12)
			local match = h:service("MatchService").getMatch(p)
			match.state.wavesCleared = 3
			h:shutdown()
			local ModeDefs = h:shared("Sim/ModeDefs")
			local Profile = h:shared("Meta/Profile")
			local saved = h.dataStores:GetDataStore("NBT_Profiles_v1").data["u_960"]
			expect(saved.lock).to.equal(nil)
			expect(saved.data.gems).to.equal(Profile.STARTING_GEMS + 3 * ModeDefs[match.modeId].gemsPerWave)
		end)
	end)
end
