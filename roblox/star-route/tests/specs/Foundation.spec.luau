-- 예시 데이터: 프로필·유저 id·상품 id 는 모두 테스트용 예시 데이터다.
-- 폴리싱 1단계에서 보강한 기반 테스트: 엔진 동기화 뒤의 호환, 로드 보정의 멱등·내구성, 성장 규칙의 빈틈.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local Engine = ReplicatedStorage.Shared.Engine
	local MovementGuard = require(Engine.Movement.MovementGuard)
	local Table = require(Engine.Util.Table)
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Monetization = require(Game.Config.Monetization)
	local ProfileMigrations = require(Game.Data.ProfileMigrations)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Remotes = require(Game.Net.Remotes)
	local Ships = require(Game.Config.Ships)
	local Snapshot = require(Game.Snapshot)
	local Upgrades = require(Game.Config.Upgrades)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local Validate = require(Engine.Security.Validate)

	local function validate(rule, args)
		return (Validate.args(rule.args, table.unpack(args)))
	end

	local function deepEqual(a, b)
		if type(a) ~= "table" or type(b) ~= "table" then
			return a == b
		end
		for k, v in a do
			if not deepEqual(v, b[k]) then
				return false
			end
		end
		for k in b do
			if a[k] == nil then
				return false
			end
		end
		return true
	end

	describe("Foundation: synced engine compatibility", function()
		it("the shared receipt wiring (forProducts) works with this game's product table", function()
			local profile = H.veteran()
			local saves = 0
			local products = {}
			for i, product in Monetization.products do
				table.insert(products, { key = product.key, id = 5000 + i })
			end
			local processor = ReceiptProcessor.forProducts({
				products = products,
				grant = function(copy, key)
					return Actions.grantProduct(copy, key, H.NOW)
				end,
				getProfile = function(userId)
					return if userId == 7 then profile else nil
				end,
				save = function()
					saves += 1
					return true
				end,
			})
			for i, product in Monetization.products do
				local receipt = { PurchaseId = "f" .. i, PlayerId = 7, ProductId = 5000 + i }
				expect(ReceiptProcessor.process(processor, receipt)).to.equal("PurchaseGranted")
				expect(ReceiptProcessor.process(processor, receipt)).to.equal("PurchaseGranted")
				expect(table.find(profile.receipts, "f" .. i) ~= nil).to.equal(true)
				expect(product.id).to.equal(0) -- 실제 id 는 아직 없음(예시 데이터)
			end
			-- 중복 영수증도 저장을 다시 확인한 뒤 Granted 를 돌려준다(지급은 한 번)
			expect(saves).to.equal(2 * #Monetization.products)
			expect(#profile.receipts).to.equal(#Monetization.products)
		end)

		it("products whose id is still 0 are never matched to a receipt", function()
			local processor = ReceiptProcessor.forProducts({
				products = Monetization.products :: any,
				grant = function()
					return true
				end,
				getProfile = function()
					return H.veteran()
				end,
				save = function()
					return true
				end,
			})
			local decision =
				ReceiptProcessor.process(processor, { PurchaseId = "z", PlayerId = 1, ProductId = 0 })
			expect(decision).to.equal("NotProcessedYet")
		end)

		it("strict movement checks accept every ship's top speed and reject teleports", function()
			for _, ship in Ships.list do
				local tracker = MovementGuard.new()
				expect(MovementGuard.observeStrict(tracker, ship.speed * 0.5, 0.5, ship.speed, 10)).to.equal(
					"ok"
				)
				expect(MovementGuard.isPlausible(ship.speed * 0.5, 0.5, ship.speed)).to.equal(true)
				expect(MovementGuard.isPlausible(ship.speed * 20, 0.5, ship.speed)).to.equal(false)
				MovementGuard.grant(tracker, 10, 3)
				expect(MovementGuard.observeStrict(tracker, 5000, 0.5, ship.speed, 11)).to.equal("reset")
			end
		end)
	end)

	describe("Foundation: load repair", function()
		it("preparing a fresh profile changes nothing and preparing twice is stable", function()
			local fresh = ProfileTemplate.new()
			local prepared = ProfileMigrations.prepare(Table.deepCopy(fresh))
			expect(deepEqual(prepared, fresh)).to.equal(true)
			local veteran = H.veteran()
			H.load(veteran, "iron_ore", 4)
			local once = ProfileMigrations.prepare(Table.deepCopy(veteran))
			local twice = ProfileMigrations.prepare(Table.deepCopy(once))
			expect(deepEqual(once, twice)).to.equal(true)
		end)

		it("an empty table loads as a usable new profile", function()
			local p = ProfileMigrations.prepare({})
			expect(p.version).to.equal(ProfileTemplate.VERSION)
			expect(p.ships.equipped).to.equal(Ships.STARTER)
			local snap = Snapshot.build(p, H.docked())
			expect(snap ~= nil).to.equal(true)
		end)
	end)

	describe("Foundation: growth rules", function()
		it("upgrade costs rise every level and stop at the ship's cap", function()
			for _, axis in Upgrades.list do
				local p = H.veteran()
				p.credits = 10 ^ 9
				local last = 0
				local levels = 0
				while true do
					local reason, cost = Actions.buyUpgrade(p, axis.id)
					if reason ~= "ok" then
						expect(reason == "ship_cap" or reason == "max_level").to.equal(true)
						break
					end
					expect(cost > last).to.equal(true)
					last = cost
					levels += 1
				end
				expect(levels).to.equal(math.min(axis.maxLevel, Ships.byId[Ships.STARTER].upgradeCap))
			end
		end)

		it(
			"ships need their previous ship, required system and credits; equipping needs ownership",
			function()
				local p = H.veteran()
				expect(Actions.buyShip(p, "mole")).to.equal("no_credits")
				expect(Actions.equipShip(p, "mole")).to.equal("not_owned")
				p.credits = 100000
				expect(Actions.buyShip(p, "whale") ~= "ok").to.equal(true)
				expect(Actions.buyShip(p, "swallow") ~= "ok").to.equal(true) -- 노을 성계 필요
				expect(Actions.buyShip(p, "mole")).to.equal("ok")
				expect(p.ships.equipped).to.equal("mole")
				expect(p.fuel).to.equal(Ships.byId.mole.fuelCapacity)
				expect(Actions.buyShip(p, "mole") ~= "ok").to.equal(true) -- 이미 있음
				expect(Actions.equipShip(p, "sparrow")).to.equal("ok")
				expect(p.fuel <= Ships.byId.sparrow.fuelCapacity).to.equal(true)
			end
		)

		it("ignores unknown trails, tutorial events and quest slots", function()
			local p = H.veteran()
			expect(Actions.setTrail(p, "nope", H.ctx())).to.equal(false)
			expect(Actions.setTrail(p, "gold", H.ctx())).to.equal(false) -- VIP 아님
			expect(Actions.setTrail(p, "gold", H.ctx({ passes = { vip = true } }))).to.equal(true)
			local fresh = H.profile()
			expect(Actions.tutorialClientEvent(fresh, "sell")).to.equal(false)
			expect(Actions.claimQuest(p, 99, H.ctx())).to.equal(nil)
		end)
	end)

	describe("Foundation: remote arguments", function()
		it("number arguments reject NaN, infinity, negatives, fractions and strings", function()
			local rule = Remotes.Rules.SellItem
			expect(validate(rule, { "iron_ore", 3 })).to.equal(true)
			for _, bad in { 0 / 0, math.huge, -1, 0, 1.5, "3", 1000 } do
				expect(validate(rule, { "iron_ore", bad })).to.equal(false)
			end
			expect(validate(Remotes.Rules.ClaimQuest, { 0 })).to.equal(false)
		end)

		it("id arguments reject tables, numbers and unknown ids", function()
			for _, name in { "BuyShip", "Warp", "BuyUpgrade", "AcceptContract", "PromptPurchase" } do
				local rule = Remotes.Rules[name]
				for _, bad in { {}, 1, "unknown_id", "" } do
					expect(validate(rule, { bad })).to.equal(false)
				end
			end
		end)
	end)
end
