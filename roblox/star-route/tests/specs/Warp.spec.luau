-- 예시 데이터: 연료·크레딧·시각은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local WarpRoute = require(Engine.Travel.WarpRoute)
	local Systems = require(game:GetService("ReplicatedStorage").Shared.Game.Config.Systems)
	local Actions = require(Game.Actions)
	local Ships = require(Game.Config.Ships)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local function unlockAll(p)
		p.zones.unlocked.sunset = true
		p.zones.unlocked.abyss = true
	end

	describe("Warp cost", function()
		it("fuel and time grow with jumps and depend on the ship", function()
			local p = H.veteran()
			local jumps, fuel, seconds = Actions.warpCost(p, "sunset")
			expect(jumps).to.equal(1)
			expect(fuel).to.equal(30)
			expect(seconds).to.equal(5.5)
			local j2, f2 = Actions.warpCost(p, "abyss")
			expect(j2).to.equal(2)
			expect(f2).to.equal(60)
			p.ships.owned.swallow = true
			p.ships.equipped = "swallow"
			local _, fast, quick = Actions.warpCost(p, "abyss")
			expect(fast).to.equal(38) -- 60 / 1.6
			expect(quick < 5).to.equal(true)
		end)
	end)

	describe("Warp flow", function()
		it("refuses locked, same and unknown systems", function()
			local p = H.veteran()
			local state = WarpRoute.newState()
			expect(Actions.beginWarp(p, "sunset", 0, state)).to.equal("locked")
			expect(Actions.beginWarp(p, "anchor", 0, state)).to.equal("same_zone")
			expect(Actions.beginWarp(p, "nowhere", 0, state)).to.equal("unknown_zone")
		end)

		it("spends fuel at start, arrives after the charge time", function()
			local p = H.veteran()
			unlockAll(p)
			local state = WarpRoute.newState()
			expect(Actions.beginWarp(p, "sunset", 100, state)).to.equal("ok")
			expect(p.fuel).to.equal(60)
			expect(p.zones.current).to.equal("anchor")
			expect(Actions.beginWarp(p, "abyss", 101, state)).to.equal("busy")
			expect(Actions.completeWarp(p, state, 103, H.ctx())).to.equal(nil)
			expect(Actions.completeWarp(p, state, 105.5, H.ctx())).to.equal("sunset")
			expect(p.zones.current).to.equal("sunset")
			expect(p.stats.warps).to.equal(1)
		end)

		it("needs enough fuel", function()
			local p = H.veteran()
			unlockAll(p)
			p.fuel = 20
			expect(Actions.beginWarp(p, "sunset", 0, WarpRoute.newState())).to.equal("no_fuel")
			expect(p.fuel).to.equal(20)
		end)

		it("unlocking a system needs the previous system, ship tier and credits", function()
			local p = H.veteran()
			expect(Actions.unlockZone(p, "abyss")).to.equal("requires_zone")
			expect(Actions.unlockZone(p, "sunset")).to.equal("requires_ship")
			p.ships.owned.mole = true
			expect(Actions.unlockZone(p, "sunset")).to.equal("no_credits")
			-- 항로 값은 Config/Progression(진행 곡선)에서 온다(예시 데이터)
			p.credits = Systems.byId.sunset.unlockCost
			expect(Actions.unlockZone(p, "sunset")).to.equal("ok")
			expect(p.credits).to.equal(0)
			expect(p.zones.unlocked.sunset).to.equal(true)
		end)
	end)

	describe("Fuel", function()
		it("refuels with credits at the station's fuel price", function()
			local p = H.veteran()
			p.fuel = 50
			p.credits = 500
			local reason, units, cost = Actions.refuel(p, H.docked("sunset_station"))
			expect(reason).to.equal("ok")
			expect(units).to.equal(40)
			expect(cost).to.equal(80)
			expect(p.fuel).to.equal(90)
			expect((Actions.refuel(p, H.docked()))).to.equal("full")
			expect((Actions.refuel(p, H.ctx()))).to.equal("not_docked")
		end)

		it("gives free rescue fuel when stranded without credits", function()
			local p = H.veteran()
			p.fuel = 0
			p.credits = 0
			local reason, units = Actions.refuel(p, H.docked("abyss_station"))
			expect(reason).to.equal("rescue")
			expect(units).to.equal(30)
			expect(p.fuel).to.equal(30)
		end)

		it("new ships come with a full tank and switching clamps fuel", function()
			local p = H.veteran()
			p.credits = 2600
			expect(Actions.buyShip(p, "turtle")).to.equal("ok")
			expect(p.fuel).to.equal(Ships.byId.turtle.fuelCapacity)
			expect(Actions.equipShip(p, "sparrow")).to.equal("ok")
			expect(p.fuel).to.equal(Ships.byId.sparrow.fuelCapacity)
		end)
	end)
end
