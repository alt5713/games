-- 예시 데이터: 첫 5분 튜토리얼을 실제 규칙으로 끝까지 진행한다(값은 예시 데이터).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local WarpRoute = require(Engine.Travel.WarpRoute)
	local Actions = require(Game.Actions)
	local Snapshot = require(Game.Snapshot)
	local Tutorial = require(Game.Config.Tutorial)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local function stepId(p)
		local step = Tutorial.steps[p.tutorial.step]
		return if p.tutorial.done then "done" else step.id
	end

	describe("First five minutes", function()
		it("walks every tutorial step with real game actions", function()
			local p = H.profile()
			local c = H.ctx()
			expect(stepId(p)).to.equal("launch")
			expect(Actions.tutorialClientEvent(p, "launch")).to.equal(true)
			expect(stepId(p)).to.equal("first_break")

			local verdict, yields = Actions.mine(p, "rock_iron", 0.45, c, H.roll(0.5))
			expect(verdict).to.equal("ok")
			expect(stepId(p)).to.equal("scoop")
			for itemId, count in yields do
				for _ = 1, count do
					Actions.collect(p, itemId, c)
				end
			end
			if stepId(p) == "scoop" then
				H.load(p, "iron_ore", 4, c)
			end
			expect(stepId(p)).to.equal("sell")

			expect((Actions.sellAll(p, H.docked()))).to.equal("ok")
			expect(stepId(p)).to.equal("upgrade")
			expect(Actions.isUpgradeFree(p, "power")).to.equal(true)
			expect(Actions.isUpgradeFree(p, "capacity")).to.equal(false)
			local credits = p.credits
			local reason, cost = Actions.buyUpgrade(p, "power")
			expect(reason).to.equal("ok")
			expect(cost).to.equal(0)
			expect(p.credits).to.equal(credits)
			expect(stepId(p)).to.equal("contract")

			expect(Actions.acceptContract(p, "c01_iron", H.docked())).to.equal("ok")
			expect(stepId(p)).to.equal("starmap")
			-- the client can only send its own confirmation events
			expect(Actions.tutorialClientEvent(p, "sell")).to.equal(false)
			expect(Actions.tutorialClientEvent(p, "open_starmap")).to.equal(true)
			expect(p.tutorial.done).to.equal(true)
		end)

		it("client events cannot skip server steps", function()
			local p = H.profile()
			Actions.tutorialClientEvent(p, "launch")
			expect(Actions.tutorialClientEvent(p, "open_starmap")).to.equal(false)
			expect(stepId(p)).to.equal("first_break")
		end)

		it("skipping the tutorial works at any step", function()
			local p = H.profile()
			Actions.skipTutorial(p)
			expect(p.tutorial.done).to.equal(true)
			expect(Actions.isUpgradeFree(p, "power")).to.equal(false)
		end)
	end)

	describe("A first trade run", function()
		it("mine → sell → unlock → warp → trade goods → leaderboard volume grows", function()
			local p = H.veteran()
			p.credits = 6000
			p.ships.owned.mole = true
			p.ships.equipped = "mole"
			expect(Actions.unlockZone(p, "sunset")).to.equal("ok")
			Actions.buyGood(p, H.docked("anchor_station"), "supply_tea", 10)
			local state = WarpRoute.newState()
			expect(Actions.beginWarp(p, "sunset", 0, state)).to.equal("ok")
			expect(Actions.completeWarp(p, state, 100, H.ctx())).to.equal("sunset")
			local cost = p.cargoCost.supply_tea
			local _, sale = Actions.sellItem(p, H.docked("sunset_station"), "supply_tea", 10)
			expect(sale.earned > cost).to.equal(true)
			expect(p.stats.tradeVolume).to.equal(sale.earned - cost)
		end)
	end)

	describe("Snapshot", function()
		it("shows live prices only where docked, last-seen elsewhere", function()
			local p = H.veteran()
			H.load(p, "iron_ore", 1)
			Actions.sellItem(p, H.docked("sunset_station"), "iron_ore", 1)
			local s = Snapshot.build(p, H.docked("anchor_station"))
			expect(s.livePrices.anchor_station).to.equal(true)
			expect(s.livePrices.sunset_station).to.equal(nil)
			expect(s.prices.sunset_station.iron_ore.sell > 0).to.equal(true)
			expect(s.prices.abyss_station).to.equal(nil)
			expect(s.prices.anchor_station.supply_tea.buy > 0).to.equal(true)
		end)

		it("market intel shows every station live", function()
			local p = H.veteran()
			Actions.grantProduct(p, "market_intel", H.NOW)
			local s = Snapshot.build(p, H.ctx())
			for _, station in { "anchor_station", "sunset_station", "abyss_station" } do
				expect(s.livePrices[station]).to.equal(true)
			end
			expect(s.intelSeconds).to.equal(30 * 60)
		end)

		it("includes laser windows, warp costs, contracts and the tutorial", function()
			local p = H.profile()
			local s = Snapshot.build(p, H.docked())
			expect(s.laser.rock_iron.ok).to.equal(true)
			expect(s.laser.rock_pearl.ok).to.equal(false)
			expect(s.systems[2].fuel).to.equal(30)
			expect(s.safety).to.equal("green")
			expect(#s.contracts.board >= 2).to.equal(true)
			expect(s.tutorial.stepId).to.equal("launch")
			expect(s.fuelCapacity).to.equal(90)
			expect(s.discoveryTotal >= 6).to.equal(true)
		end)
	end)
end
