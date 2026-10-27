-- Phase 2 버그 수정 회귀 테스트: 저장 재시도·세션 잠금 인계·순서 뒤바뀐 저장, 퇴장 처리,
-- 손상 데이터 복구, 동시 판매·구매·영수증 경합, 순간이동 검사. 모든 수치는 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local SessionRegistry = require(ServerScriptService.Server.Engine.SessionRegistry)
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local MovementGuard = require(Engine.Movement.MovementGuard)
	local Actions = require(Game.Actions)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local Monetization = require(Game.Config.Monetization)
	local Upgrades = require(Game.Config.Upgrades)

	local NOW = 1800000000

	local function default()
		return { credits = 0 }
	end

	--[[
		UpdateAsync 를 바로 실행하지 않고 대기열에 넣는 저장소(Roblox 의 느린 요청을 흉내).
		호출한 코루틴은 멈추고, 테스트가 run(i) 로 원하는 순서대로 실행해 깨운다.
	]]
	local function deferredStore()
		local inner = MockDataStore.new()
		local queue = {}
		local store = { inner = inner, queue = queue }
		function store.UpdateAsync(_self, key, transform)
			table.insert(queue, { key = key, transform = transform, co = coroutine.running() })
			return coroutine.yield()
		end
		function store.run(index)
			local job = table.remove(queue, index)
			local result = inner:UpdateAsync(job.key, job.transform)
			coroutine.resume(job.co, result)
		end
		return store
	end

	describe("SessionStore: lock takeover and save ordering", function()
		it("takes over a lock that is never released after forceLoadAfter attempts", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local waits = 0
			local function make(jobId)
				return SessionStore.new({
					store = ds,
					jobId = jobId,
					now = function()
						return clock.t
					end,
					wait = function()
						waits += 1
					end,
					loadAttempts = 4,
					forceLoadAfter = 3,
				})
			end
			local a = make("A")
			local old = SessionStore.load(a, "p1", default)
			old.data.credits = 50
			SessionStore.save(a, old) -- 서버 A 는 저장만 하고 해제를 못 한 채 멈춤
			local b = make("B")
			local fresh = SessionStore.load(b, "p1", default)
			expect(fresh).to.be.ok()
			expect(fresh.tookOverLock).to.equal(true)
			expect(fresh.data.credits).to.equal(50)
			expect(waits).to.equal(3)
			-- 서버 A 가 뒤늦게 저장하려 해도 덮어쓰지 못한다
			old.data.credits = 9999
			expect(SessionStore.save(a, old)).to.equal(false)
			expect(old.lost).to.equal(true)
			expect(ds.data.p1.data.credits).to.equal(50)
		end)

		it("without forceLoadAfter keeps the old behaviour (reports locked)", function()
			local ds = MockDataStore.new()
			local clock = { t = 1000 }
			local options = {
				store = ds,
				jobId = "A",
				now = function()
					return clock.t
				end,
				loadAttempts = 2,
			}
			SessionStore.load(SessionStore.new(options), "p1", default)
			options.jobId = "B"
			local session, reason = SessionStore.load(SessionStore.new(options), "p1", default)
			expect(session).to.equal(nil)
			expect(reason).to.equal("locked")
		end)

		it("a slow older save never overwrites a newer one (data copied at write time)", function()
			local ds = deferredStore()
			local store = SessionStore.new({ store = ds, jobId = "A", now = os.time })
			local session
			local loader = coroutine.create(function()
				session = SessionStore.load(store, "p1", default)
			end)
			coroutine.resume(loader)
			ds.run(1)
			expect(session).to.be.ok()

			session.data.credits = 10
			local first = coroutine.create(function()
				SessionStore.save(store, session)
			end)
			coroutine.resume(first) -- 자동 저장: 대기열에서 멈춤
			session.data.credits = 25 -- 그 사이 영수증 지급
			local second = coroutine.create(function()
				SessionStore.save(store, session)
			end)
			coroutine.resume(second)
			ds.run(2) -- 나중 요청이 먼저 실행되고
			ds.run(1) -- 먼저 보낸 요청이 늦게 실행되어도
			expect(ds.inner.data.p1.data.credits).to.equal(25)
		end)

		it("retries a release save more times than a normal save", function()
			local ds = MockDataStore.new()
			local store = SessionStore.new({
				store = ds,
				jobId = "A",
				now = os.time,
				saveAttempts = 2,
				releaseAttempts = 4,
			})
			local session = SessionStore.load(store, "p1", default)
			session.data.credits = 3
			ds:failNext(2)
			expect(SessionStore.save(store, session)).to.equal(false)
			ds:failNext(3)
			expect(SessionStore.save(store, session, true)).to.equal(true)
			expect(ds.data.p1.data.credits).to.equal(3)
			expect(ds.data.p1.meta.lock).to.equal(nil)
		end)

		it("waits for request budget before calling the store", function()
			local ds = MockDataStore.new()
			local budget = 0
			local waits = 0
			local store = SessionStore.new({
				store = ds,
				jobId = "A",
				now = os.time,
				wait = function()
					waits += 1
					budget = 5
				end,
				budget = function()
					return budget
				end,
			})
			expect(SessionStore.load(store, "p1", default)).to.be.ok()
			expect(waits).to.equal(1)
		end)
	end)

	describe("SessionRegistry (DataService join/leave)", function()
		local function setup()
			local ds = MockDataStore.new()
			local store = SessionStore.new({ store = ds, jobId = "A", now = os.time })
			local env = { ds = ds, store = store, seen = {} }
			env.registry = SessionRegistry.new({
				store = store,
				onLeaving = function(owner)
					-- 퇴장 직전 정리 훅은 아직 프로필을 읽을 수 있어야 한다
					table.insert(env.seen, SessionRegistry.get(env.registry, owner))
				end,
			})
			return env
		end

		it("lets leave handlers read the profile, then releases exactly once", function()
			local env = setup()
			local session = SessionStore.load(env.store, "p1", default)
			SessionRegistry.add(env.registry, "u1", session)
			session.data.credits = 77
			expect(SessionRegistry.release(env.registry, "u1")).to.equal(true)
			expect(SessionRegistry.release(env.registry, "u1")).to.equal(false)
			expect(#env.seen).to.equal(1)
			expect(env.seen[1].credits).to.equal(77)
			expect(SessionRegistry.get(env.registry, "u1")).to.equal(nil)
			expect(env.ds.data.p1.meta.lock).to.equal(nil)
			expect(env.ds.data.p1.data.credits).to.equal(77)
		end)

		it(
			"keeps a releasing session readable and counted until its save finishes (shutdown waits)",
			function()
				local ds = deferredStore()
				local store = SessionStore.new({ store = ds, jobId = "A", now = os.time })
				local registry = SessionRegistry.new({ store = store })
				local session
				coroutine.resume(coroutine.create(function()
					session = SessionStore.load(store, "p1", default)
				end))
				ds.run(1)
				SessionRegistry.add(registry, "u1", session)
				session.data.credits = 9
				local done = false
				coroutine.resume(coroutine.create(function()
					done = SessionRegistry.release(registry, "u1")
				end))
				-- 해제 저장이 아직 대기열에 있다
				expect(SessionRegistry.count(registry)).to.equal(1)
				expect(SessionRegistry.get(registry, "u1").credits).to.equal(9)
				expect(SessionRegistry.save(registry, "u1")).to.equal(false)
				expect(SessionRegistry.release(registry, "u1")).to.equal(false)
				expect(SessionRegistry.releaseAll(registry)).to.equal(0)
				ds.run(1)
				expect(done).to.equal(true)
				expect(SessionRegistry.count(registry)).to.equal(0)
				expect(ds.inner.data.p1.data.credits).to.equal(9)
			end
		)

		it("keeps releasing when a leave handler errors", function()
			local env = setup()
			env.registry.onLeaving = function()
				error("handler bug")
			end
			SessionRegistry.add(env.registry, "u1", SessionStore.load(env.store, "p1", default))
			expect(SessionRegistry.release(env.registry, "u1")).to.equal(true)
			expect(env.ds.data.p1.meta.lock).to.equal(nil)
		end)

		it("autosave reports sessions whose lock was taken by another server", function()
			local env = setup()
			SessionRegistry.add(env.registry, "u1", SessionStore.load(env.store, "p1", default))
			env.ds.data.p1.meta.lock.sessionId = "someone-else"
			local lost = {}
			SessionRegistry.autosave(env.registry, function(owner)
				table.insert(lost, owner)
			end)
			expect(#lost).to.equal(1)
			expect(SessionRegistry.get(env.registry, "u1")).to.equal(nil)
		end)

		it("releaseAll (server shutdown) releases every session and counts them", function()
			local env = setup()
			SessionRegistry.add(env.registry, "u1", SessionStore.load(env.store, "p1", default))
			SessionRegistry.add(env.registry, "u2", SessionStore.load(env.store, "p2", default))
			local done = 0
			expect(SessionRegistry.count(env.registry)).to.equal(2)
			expect(SessionRegistry.releaseAll(env.registry, function()
				done += 1
			end)).to.equal(2)
			expect(done).to.equal(2)
			expect(SessionRegistry.count(env.registry)).to.equal(0)
			expect(env.ds.data.p2.meta.lock).to.equal(nil)
		end)
	end)

	describe("ProfileMigrations: corrupted data no longer bricks an account", function()
		it("repairs wrong types and NaN/inf numbers instead of failing to load", function()
			local data = ProfileTemplate.new() :: any
			data.ships = "broken"
			data.stats.collected = math.huge
			data.tutorial = 5
			data.credits = 0 / 0
			data.cargo = { items = "x", used = -3 }
			local ok, profile = pcall(ProfileMigrations.prepare, data)
			expect(ok).to.equal(true)
			expect(profile.ships.equipped).to.equal("sparrow")
			expect(profile.stats.collected).to.equal(0)
			expect(profile.tutorial.step).to.equal(1)
			expect(profile.credits).to.equal(0)
			expect(type(profile.cargo.items)).to.equal("table")
			expect(#ProfileMigrations.lastRepaired >= 4).to.equal(true)
		end)

		it("leaves healthy data and map entries alone", function()
			local data = ProfileTemplate.new() :: any
			data.credits = 123
			data.discovery = { stardust = 4 }
			local profile = ProfileMigrations.prepare(data)
			expect(profile.credits).to.equal(123)
			expect(profile.discovery.stardust).to.equal(4)
			expect(#ProfileMigrations.lastRepaired).to.equal(0)
		end)
	end)

	describe("Concurrent sell / buy / receipt", function()
		local function ctx(pad)
			return { now = NOW, passes = {}, atSellPad = pad, friendInServer = false }
		end

		it("a receipt granted while a save is in flight is not lost by a sale in between", function()
			local profile = ProfileTemplate.new()
			local pendingSave
			local processor = ReceiptProcessor.new({
				getProfile = function()
					return profile
				end,
				save = function()
					pendingSave = coroutine.running()
					return coroutine.yield() -- DataStore 저장 대기 중
				end,
				productKeyForId = function()
					return "credits_small"
				end,
				handlers = {
					credits_small = function(copy)
						return Actions.grantProduct(copy, "credits_small", NOW), nil
					end,
				},
			})
			local decision
			local co = coroutine.create(function()
				decision =
					ReceiptProcessor.process(processor, { PurchaseId = "R1", PlayerId = 1, ProductId = 9 })
			end)
			coroutine.resume(co)
			local pack = Monetization.productByKey.credits_small.credits :: number
			expect(profile.credits).to.equal(pack)
			-- 저장을 기다리는 동안 같은 영수증이 다시 와도 지급하지 않는다
			expect(ReceiptProcessor.process(processor, { PurchaseId = "R1", PlayerId = 1, ProductId = 9 })).to.equal(
				"NotProcessedYet"
			)
			-- 저장을 기다리는 동안 판매·업그레이드
			Actions.collect(profile, "stardust", ctx())
			local reason = Actions.sell(profile, ctx("meadow"))
			expect(reason).to.equal("ok")
			local before = profile.credits
			Actions.buyUpgrade(profile, "radius")
			expect(profile.credits).to.equal(before - Upgrades.byId.radius.baseCost)
			coroutine.resume(pendingSave, true)
			expect(decision).to.equal("PurchaseGranted")
			expect(profile.receipts[1]).to.equal("R1")
			expect(profile.credits >= pack - Upgrades.byId.radius.baseCost).to.equal(true)
			-- 구매 크레딧은 누적 획득(리더보드)에 들어가지 않는다
			expect(profile.totalEarned < pack).to.equal(true)
		end)

		it("random bursts of sell/buy requests keep the wallet consistent", function()
			local profile = ProfileTemplate.new()
			-- 고정 시드 선형 합동 난수(Lune 에는 Roblox Random 이 없음)
			local seed = 7
			local rng = {}
			function rng.NextInteger(_self, lo, hi)
				seed = (seed * 1103515245 + 12345) % 2147483648
				return lo + seed % (hi - lo + 1)
			end
			local items = { "stardust", "shiny_dust", "scrap_can" }
			local spentTotal = 0
			for _ = 1, 600 do
				local roll = rng:NextInteger(1, 10)
				if roll <= 6 then
					Actions.collect(profile, items[rng:NextInteger(1, #items)], ctx())
				elseif roll <= 8 then
					Actions.sell(profile, ctx("meadow"))
				else
					local axis = Upgrades.list[rng:NextInteger(1, #Upgrades.list)].id
					local credits = profile.credits
					local result, cost = Actions.buyUpgrade(profile, axis)
					if result == "ok" then
						expect(profile.credits).to.equal(credits - cost)
						spentTotal += cost
					else
						expect(profile.credits).to.equal(credits)
					end
				end
				expect(profile.credits >= 0).to.equal(true)
				expect(profile.credits % 1).to.equal(0)
				local used = 0
				for itemId, count in profile.cargo.items do
					used += require(Game.Config.Items).byId[itemId].weight * count
				end
				expect(profile.cargo.used).to.equal(used)
			end
			expect(profile.totalEarned).to.equal(profile.credits + spentTotal)
		end)

		it("a double-clicked purchase spends credits only once per level", function()
			local profile = ProfileTemplate.new()
			profile.credits = Upgrades.byId.radius.baseCost -- 정확히 1 레벨 값
			profile.tutorial.done = true
			expect((Actions.buyUpgrade(profile, "radius"))).to.equal("ok")
			expect((Actions.buyUpgrade(profile, "radius"))).to.equal("no_credits")
			expect(profile.credits).to.equal(0)
			expect(profile.upgrades.radius).to.equal(1)
		end)
	end)

	describe("MovementGuard.observeStrict (teleport during grace)", function()
		it("allows physics jitter during grace but resets a teleport", function()
			local t = MovementGuard.new()
			MovementGuard.grant(t, 10, 3)
			expect(MovementGuard.observeStrict(t, 30, 0.5, 40, 10.5)).to.equal("grace")
			expect(MovementGuard.observeStrict(t, 2000, 0.5, 40, 11)).to.equal("reset")
			-- 되돌린 뒤에는 유예가 끝나 정상 검사로 돌아간다
			expect(MovementGuard.observeStrict(t, 2000, 0.5, 40, 11.5)).to.equal("suspicious")
		end)

		it("matches observe outside grace and flags NaN", function()
			local t = MovementGuard.new()
			expect(MovementGuard.observeStrict(t, 20, 0.5, 40, 1)).to.equal("ok")
			MovementGuard.grant(t, 1, 3)
			expect(MovementGuard.observeStrict(t, 0 / 0, 0.5, 40, 2)).to.equal("reset")
		end)

		it("isPlausible is a pure single-step check", function()
			expect(MovementGuard.isPlausible(40, 0.5, 40)).to.equal(true)
			expect(MovementGuard.isPlausible(300, 0.5, 40)).to.equal(false)
			expect(MovementGuard.isPlausible(0 / 0, 0.5, 40)).to.equal(false)
		end)
	end)
end
