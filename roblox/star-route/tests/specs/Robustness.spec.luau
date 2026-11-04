-- 예시 데이터: 저장 레코드·잡 id·시각·유저 id·시세는 모두 테스트용 예시 데이터다.
-- 폴리싱 2단계 버그 수정 회귀 테스트: 저장(버전 이전·손상 복구·재접속 잠금), 교역 동시 거래 경합·차익,
-- 해적 습격 악용 방지(신규 유저 보호·약탈 상한·안전 구역·보상 상한).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local SessionRegistry = require(ServerScriptService.Server.Engine.SessionRegistry)
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local MockDataStore = require(ServerStorage.Tests.Mocks.MockDataStore)
	local Engine = ReplicatedStorage.Shared.Engine
	local DynamicMarket = require(Engine.Economy.DynamicMarket)
	local GroupTarget = require(Engine.Events.GroupTarget)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Items = require(Game.Config.Items)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Raid = require(Game.Config.Raid)
	local RaidRules = require(Game.RaidRules)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	-- DataService 와 같은 잠금 설정(시도 6번, 5번 기다린 뒤 넘겨받기)
	local function makeStore(ds, jobId, clock)
		local n = 0
		return SessionStore.new({
			store = ds,
			jobId = jobId,
			now = function()
				return clock.t
			end,
			wait = function(seconds)
				clock.t += seconds
			end,
			newSessionId = function()
				n += 1
				return jobId .. ":" .. n
			end,
			loadAttempts = 6,
			retryDelay = 2,
			releaseAttempts = 5,
			forceLoadAfter = 5,
		})
	end

	local function load(store)
		return SessionStore.load(store, "p1", ProfileTemplate.new, ProfileMigrations.prepare)
	end

	local function record(data)
		return { data = data, meta = { createdAt = 0, saveCount = 1 } }
	end

	describe("Robustness: data version migration", function()
		it("a v1 veteran gets v2 fields without new-player protection", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local v1 = ProfileTemplate.new() :: any
			v1.version = 1
			v1.sessions = nil
			v1.raid = nil
			v1.tutorial.done = true
			v1.credits = 777
			ds.data.p1 = record(v1)
			local p = load(makeStore(ds, "A", clock)).data
			expect(p.version).to.equal(ProfileTemplate.VERSION)
			expect(p.credits).to.equal(777)
			expect(p.sessions.count).to.equal(0)
			expect(p.raid.protectionLeft).to.equal(0)
			expect(p.raid.rewardsToday).to.equal(0)
		end)

		it("a v1 player still in the tutorial keeps full protection", function()
			local v1 = ProfileTemplate.new() :: any
			v1.version = 1
			v1.raid = nil
			local p = ProfileMigrations.prepare(v1)
			expect(p.raid.protectionLeft).to.equal(ProfileTemplate.NEW_PLAYER_PROTECTION)
		end)

		it("a v0 record (no version field) walks every step", function()
			local p = ProfileMigrations.prepare({ credits = 50, ships = { owned = { sparrow = true } } })
			expect(p.version).to.equal(ProfileTemplate.VERSION)
			expect(p.credits).to.equal(50)
			expect(p.ships.equipped).to.equal("sparrow")
			expect(type(p.raid)).to.equal("table")
		end)

		it("corrupted field types and NaN are repaired instead of failing every load", function()
			local bad = ProfileTemplate.new() :: any
			bad.cargo = "broken"
			bad.stats = 5
			bad.raid = { protectionLeft = 0 / 0, rewardsToday = "x", plundered = -3, recovered = math.huge }
			bad.sessions.totalSeconds = 0 / 0
			bad.credits = 0 / 0
			bad.tutorial = "?"
			local p = ProfileMigrations.prepare(bad)
			expect(type(p.cargo.items)).to.equal("table")
			expect(p.cargo.used).to.equal(0)
			expect(p.stats.mined).to.equal(0)
			expect(p.raid.protectionLeft == p.raid.protectionLeft).to.equal(true)
			expect(p.raid.rewardsToday).to.equal(0)
			expect(p.raid.plundered).to.equal(0)
			expect(p.raid.recovered).to.equal(0)
			expect(p.sessions.totalSeconds).to.equal(0)
			expect(p.credits).to.equal(0)
			expect(type(p.tutorial.step)).to.equal("number")
		end)

		it("protection can never be loaded above the maximum", function()
			local p = ProfileTemplate.new() :: any
			p.raid.protectionLeft = 10 ^ 9
			expect(ProfileMigrations.prepare(p).raid.protectionLeft).to.equal(
				ProfileTemplate.NEW_PLAYER_PROTECTION
			)
		end)
	end)

	describe("Robustness: reconnect and session lock", function()
		it("leaving then rejoining right away (released lock) loads the saved data", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			local first = load(store)
			first.data.credits = 321
			expect(SessionStore.save(store, first, true)).to.equal(true)
			local again = load(store)
			expect(again ~= nil).to.equal(true)
			expect(again.data.credits).to.equal(321)
			expect(again.tookOverLock).to.equal(false)
		end)

		it(
			"rejoining while the old server never released takes over after the wait, old server stops saving",
			function()
				local ds, clock = MockDataStore.new(), { t = 0 }
				local old = makeStore(ds, "A", clock)
				local first = load(old)
				first.data.credits = 100
				SessionStore.save(old, first, false) -- 저장은 했지만 해제(퇴장 저장)는 실패한 상황
				local newServer = makeStore(ds, "B", clock)
				local second = load(newServer)
				expect(second ~= nil).to.equal(true)
				expect(second.tookOverLock).to.equal(true)
				expect(second.data.credits).to.equal(100)
				expect(clock.t < 60).to.equal(true) -- 30분이 아니라 몇 초 안에 들어온다
				first.data.credits = 999999 -- 옛 서버의 늦은 저장은 반영되지 않는다
				expect(SessionStore.save(old, first, true)).to.equal(false)
				expect(first.lost).to.equal(true)
				expect(ds.data.p1.data.credits).to.equal(100)
			end
		)

		it("a transient outage on release is retried so the next server does not wait", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			local first = load(store)
			ds:failNext(3)
			expect(SessionStore.save(store, first, true)).to.equal(true)
			expect(ds.data.p1.meta.lock).to.equal(nil)
		end)

		it("leaving twice (PlayerRemoving + shutdown) saves and fires the leave hook once", function()
			local ds, clock = MockDataStore.new(), { t = 0 }
			local store = makeStore(ds, "A", clock)
			local leaves = 0
			local registry = SessionRegistry.new({
				store = store,
				onLeaving = function()
					leaves += 1
				end,
				spawn = function(fn)
					fn()
				end,
			})
			local owner = {}
			SessionRegistry.add(registry, owner, load(store))
			local before = ds.data.p1.meta.saveCount
			SessionRegistry.release(registry, owner)
			SessionRegistry.release(registry, owner)
			SessionRegistry.releaseAll(registry)
			expect(leaves).to.equal(1)
			expect(ds.data.p1.meta.saveCount).to.equal(before + 1)
			expect(SessionRegistry.get(registry, owner)).to.equal(nil)
		end)
	end)

	describe("Robustness: concurrent trades", function()
		it("a stale quote is refused after another player crashed the price", function()
			local c = H.docked()
			local unit = DynamicMarket.sellPrice(c.market, "anchor_station", "blue_crystal")
			local other = H.veteran()
			H.load(other, "blue_crystal", 20, c)
			expect((Actions.sellItem(other, c, "blue_crystal", 20, unit))).to.equal("ok")
			local p = H.veteran()
			H.load(p, "blue_crystal", 5, c)
			local creditsBefore = p.credits
			local reason = Actions.sellItem(p, c, "blue_crystal", 5, unit)
			local now = DynamicMarket.sellPrice(c.market, "anchor_station", "blue_crystal")
			if now < unit * (1 - Actions.QUOTE_TOLERANCE) then
				expect(reason).to.equal("price_moved")
				expect(p.cargo.items.blue_crystal).to.equal(5)
				expect(p.credits).to.equal(creditsBefore)
				-- 새 시세로 다시 확인하면 팔린다
				expect((Actions.sellItem(p, c, "blue_crystal", 5, now))).to.equal("ok")
			else
				expect(reason).to.equal("ok")
			end
		end)

		it("a small move within tolerance still trades, and buying refuses a stale low quote", function()
			local c = H.docked()
			local p = H.veteran()
			H.load(p, "iron_ore", 3, c)
			local unit = DynamicMarket.sellPrice(c.market, "anchor_station", "iron_ore")
			expect((Actions.sellItem(p, c, "iron_ore", 1, unit))).to.equal("ok")
			expect((Actions.sellItem(p, c, "iron_ore", 1, unit))).to.equal("ok")
			local buyer = H.veteran()
			buyer.credits = 5000
			local quoted = DynamicMarket.buyPrice(c.market, "anchor_station", "supply_tea")
			expect((Actions.buyGood(buyer, c, "supply_tea", 1, math.floor(quoted * 0.5)))).to.equal(
				"price_moved"
			)
			expect(buyer.credits).to.equal(5000)
			expect((Actions.buyGood(buyer, c, "supply_tea", 1, quoted))).to.equal("ok")
		end)

		it(
			"my own quick repeated taps with a stale quote still trade (only others' moves are refused)",
			function()
				local c = H.docked()
				local p = H.veteran()
				p.ships.owned.whale = true
				p.ships.equipped = "whale"
				p.cargo.items.void_pearl = 6
				p.cargo.used = 6 * Items.byId.void_pearl.weight
				local quoted = DynamicMarket.sellPrice(c.market, "anchor_station", "void_pearl")
				for _ = 1, 6 do
					expect((Actions.sellItem(p, c, "void_pearl", 1, quoted))).to.equal("ok")
				end
				local buyer = H.veteran()
				buyer.credits = 10 ^ 6
				buyer.ships.owned.whale = true
				buyer.ships.equipped = "whale"
				local buyQuote = DynamicMarket.buyPrice(c.market, "anchor_station", "supply_tea")
				for _ = 1, 6 do
					expect((Actions.buyGood(buyer, c, "supply_tea", 5, buyQuote))).to.equal("ok")
				end
			end
		)

		it("selling in one batch pays exactly the same as selling one by one", function()
			local a, b = H.veteran(), H.veteran()
			local ca, cb = H.docked(), H.docked()
			H.load(a, "blue_crystal", 12, ca)
			H.load(b, "blue_crystal", 12, cb)
			Actions.sellItem(a, ca, "blue_crystal", 12)
			for _ = 1, 12 do
				Actions.sellItem(b, cb, "blue_crystal", 1)
			end
			expect(a.credits).to.equal(b.credits)
		end)

		it("filling the biggest hold and selling back at the same station never profits", function()
			for _, stationId in { "anchor_station", "sunset_station" } do
				for _, def in Items.list do
					local c = H.docked(stationId, { passes = { cargo_plus = true } })
					if def.kind == "good" and DynamicMarket.canBuy(c.market, stationId, def.id) then
						local p = H.veteran()
						p.ships.owned.whale = true
						p.ships.equipped = "whale"
						p.credits = 10 ^ 7
						local reason, n = Actions.buyGood(p, c, def.id, 999)
						expect(reason).to.equal("ok")
						expect(n > 50).to.equal(true)
						Actions.sellItem(p, c, def.id, n)
						expect(p.credits < 10 ^ 7).to.equal(true)
						expect(p.stats.tradeVolume).to.equal(0)
					end
				end
			end
		end)

		it("two colluding accounts cannot pump a station and profit together", function()
			local c = H.docked("anchor_station")
			local pumper, seller = H.veteran(), H.veteran()
			pumper.credits, seller.credits = 10 ^ 6, 10 ^ 6
			Actions.buyGood(seller, c, "supply_tea", 10) -- 먼저 싸게 사 둔다
			Actions.buyGood(pumper, c, "supply_tea", 999) -- 다른 계정이 시세를 끌어올림
			Actions.sellItem(seller, c, "supply_tea", 10)
			Actions.sellItem(pumper, c, "supply_tea", 999)
			expect(pumper.credits + seller.credits < 2 * 10 ^ 6).to.equal(true)
		end)
	end)

	describe("Robustness: pirate raid abuse", function()
		local function loaded(units, itemId)
			local p = H.veteran()
			p.raid.protectionLeft = 0
			p.ships.owned.turtle = true
			p.ships.equipped = "turtle"
			H.load(p, itemId or "iron_ore", units)
			return p
		end

		it("new players (tutorial or protection time left) are never plundered", function()
			local fresh = H.profile()
			H.load(fresh, "iron_ore", 10)
			local ledger = RaidRules.newLedger()
			expect(Actions.plunderOne(fresh, ledger)).to.equal(nil)
			local veteranProtected = H.veteran()
			H.load(veteranProtected, "iron_ore", 10)
			expect(veteranProtected.raid.protectionLeft > 0).to.equal(true)
			expect(Actions.plunderOne(veteranProtected, ledger)).to.equal(nil)
			expect(veteranProtected.cargo.items.iron_ore).to.equal(10)
		end)

		it("protection runs down with play time only", function()
			local p = H.veteran()
			expect(Actions.tickProtection(p, ProfileTemplate.NEW_PLAYER_PROTECTION - 1)).to.equal(false)
			expect(RaidRules.isProtected(p)).to.equal(true)
			expect(Actions.tickProtection(p, 5)).to.equal(true)
			expect(RaidRules.isProtected(p)).to.equal(false)
			expect(Actions.tickProtection(p, 5)).to.equal(false)
			expect(p.raid.protectionLeft).to.equal(0)
		end)

		it("safe zones: the green system everywhere, yellow systems near the station", function()
			expect(RaidRules.inSafeZone("anchor", 9999)).to.equal(true)
			expect(RaidRules.inSafeZone("sunset", Raid.SAFE_RADIUS - 1)).to.equal(true)
			expect(RaidRules.inSafeZone("sunset", Raid.SAFE_RADIUS + 1)).to.equal(false)
			expect(RaidRules.inSafeZone("abyss", 0 / 0)).to.equal(true)
		end)

		it("plunder is capped by units, cargo share and value, and takes the cheapest ore", function()
			local p = loaded(40)
			H.load(p, "blue_crystal", 10)
			local ledger = RaidRules.newLedger()
			local taken = {}
			for _ = 1, 50 do
				local itemId = Actions.plunderOne(p, ledger)
				if itemId then
					table.insert(taken, itemId)
				end
			end
			expect(#taken).to.equal(Raid.PLUNDER_MAX_UNITS)
			for _, itemId in taken do
				expect(itemId).to.equal("iron_ore") -- 가장 싼 광석
			end
			expect(ledger.value <= Raid.PLUNDER_MAX_VALUE).to.equal(true)
			expect(p.raid.plundered).to.equal(Raid.PLUNDER_MAX_UNITS)
			local small = loaded(Raid.PLUNDER_MIN_ORE - 1)
			expect(Actions.plunderOne(small, RaidRules.newLedger())).to.equal(nil)
			local share = loaded(10) -- 20% of 10 = 2
			local l2 = RaidRules.newLedger()
			local n = 0
			for _ = 1, 10 do
				if Actions.plunderOne(share, l2) then
					n += 1
				end
			end
			expect(n).to.equal(math.floor(10 * Raid.PLUNDER_MAX_FRACTION))
		end)

		it("never takes goods, contract crates or credits", function()
			local p = H.veteran()
			p.raid.protectionLeft = 0
			p.credits = 5000
			Actions.buyGood(p, H.docked(), "supply_tea", 6)
			Actions.acceptContract(p, "c01_iron", H.docked())
			local credits = p.credits
			local ledger = RaidRules.newLedger()
			expect(Actions.plunderOne(p, ledger)).to.equal(nil)
			expect(p.cargo.items.supply_tea).to.equal(6)
			expect(p.credits).to.equal(credits)
		end)

		it("winning the raid returns everything; a full hold gets credits instead", function()
			local p = loaded(20)
			local ledger = RaidRules.newLedger()
			Actions.plunderOne(p, ledger)
			Actions.plunderOne(p, ledger)
			expect(p.cargo.items.iron_ore).to.equal(18)
			local returned, credits = Actions.returnPlunder(p, ledger, H.ctx())
			expect(returned).to.equal(2)
			expect(credits).to.equal(0)
			expect(p.cargo.items.iron_ore).to.equal(20)
			expect(p.raid.recovered).to.equal(2)

			local full = loaded(10)
			local l2 = RaidRules.newLedger()
			Actions.plunderOne(full, l2)
			local stats = Actions.stats(full, H.ctx())
			while Actions.freeCapacity(full, H.ctx()) >= Items.byId.iron_ore.weight do
				if not H.load(full, "iron_ore", 1) then
					break
				end
			end
			expect(stats.capacity > 0).to.equal(true)
			local before = full.credits
			local back, paid = Actions.returnPlunder(full, l2, H.ctx())
			expect(back + (if paid > 0 then 1 else 0)).to.equal(1)
			if paid > 0 then
				expect(full.credits).to.equal(before + Items.byId.iron_ore.value)
			end
		end)

		it("hit-and-run participants below the minimum contribution get nothing", function()
			local state = GroupTarget.newState()
			GroupTarget.start(state, 1000, 0, Raid.DURATION)
			GroupTarget.hit(state, 1, 300, 1)
			GroupTarget.hit(state, 2, Raid.MIN_CONTRIBUTION - 1, 1)
			GroupTarget.update(state, Raid.DURATION + 1)
			local payouts = RaidRules.payouts(state)
			expect(#payouts).to.equal(1)
			expect(payouts[1].userId).to.equal(1)
		end)

		it("raid credits stop after the daily cap but wins are still counted", function()
			local p = H.veteran()
			local total = 0
			for _ = 1, Raid.REWARDS_PER_DAY do
				local paid, capped = Actions.grantRaidReward(p, 100, true, H.NOW)
				expect(capped).to.equal(false)
				total += paid
			end
			local paid, capped = Actions.grantRaidReward(p, 100, true, H.NOW)
			expect(paid).to.equal(0)
			expect(capped).to.equal(true)
			expect(p.credits).to.equal(total)
			expect(p.stats.raidsWon).to.equal(Raid.REWARDS_PER_DAY + 1)
			local tomorrow, cappedTomorrow = Actions.grantRaidReward(p, 100, false, H.NOW + 86400)
			expect(tomorrow).to.equal(100)
			expect(cappedTomorrow).to.equal(false)
		end)
	end)
end
