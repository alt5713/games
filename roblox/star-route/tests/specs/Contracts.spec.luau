-- 예시 데이터: 계약·화물·시각은 모두 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Game = ReplicatedStorage.Shared.Game
	local Actions = require(Game.Actions)
	local Contracts = require(Game.Config.Contracts)
	local Snapshot = require(Game.Snapshot)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	describe("Transport contracts", function()
		it("supply: accept on the board, bring ore, get paid and trade volume", function()
			local p = H.veteran()
			local c = H.docked("anchor_station")
			expect(Actions.acceptContract(p, "c01_iron", c)).to.equal("ok")
			expect((Actions.deliverContract(p, "c01_iron", c))).to.equal("missing_cargo")
			H.load(p, "iron_ore", 6)
			local reason, reward = Actions.deliverContract(p, "c01_iron", c)
			expect(reason).to.equal("ok")
			expect(reward).to.equal(Contracts.byId.c01_iron.reward)
			expect(p.cargo.items.iron_ore).to.equal(nil)
			expect(p.stats.contractsDone).to.equal(1)
			expect(p.stats.tradeVolume).to.equal(reward)
		end)

		it("deliver: loads crates at the origin and pays at the destination", function()
			local p = H.veteran()
			p.zones.unlocked.sunset = true
			local origin = H.docked("anchor_station")
			expect(Actions.acceptContract(p, "c03_letters", origin)).to.equal("ok")
			expect(p.cargo.items.crate_letter).to.equal(4)
			expect((Actions.deliverContract(p, "c03_letters", origin))).to.equal("wrong_station")
			local dest = H.docked("sunset_station", { now = H.NOW + 100 })
			local reason, reward, fast = Actions.deliverContract(p, "c03_letters", dest)
			expect(reason).to.equal("ok")
			expect(fast).to.equal(true)
			expect(reward).to.equal(320 + 80)
			expect(p.cargo.items.crate_letter).to.equal(nil)
			expect(p.cargo.used).to.equal(0)
		end)

		it("locked contracts are hidden and need the system unlocked", function()
			local p = H.veteran()
			expect(Actions.contractStatus(p, "c03_letters", H.docked())).to.equal("locked")
			local snap = Snapshot.build(p, H.docked())
			for _, entry in snap.contracts.board do
				expect(entry.id ~= "c03_letters").to.equal(true)
			end
		end)

		it("needs cargo space for deliver crates", function()
			local p = H.veteran()
			p.zones.unlocked.sunset = true
			H.load(p, "iron_ore", 22)
			expect(Actions.acceptContract(p, "c04_medicine", H.docked())).to.equal("no_space")
			expect(p.contracts.active.c04_medicine).to.equal(nil)
		end)

		it("at most two active contracts", function()
			local p = H.veteran()
			p.zones.unlocked.sunset = true
			local c = H.docked()
			expect(Actions.acceptContract(p, "c01_iron", c)).to.equal("ok")
			expect(Actions.acceptContract(p, "c02_crystal", c)).to.equal("ok")
			expect(Actions.acceptContract(p, "c03_letters", c)).to.equal("full")
		end)

		it("abandoning unloads crates without any penalty", function()
			local p = H.veteran()
			p.zones.unlocked.sunset = true
			p.credits = 77
			Actions.acceptContract(p, "c03_letters", H.docked())
			expect(Actions.abandonContract(p, "c03_letters")).to.equal("ok")
			expect(p.cargo.items.crate_letter).to.equal(nil)
			expect(p.credits).to.equal(77)
		end)

		it("completed contracts cool down before they reappear", function()
			local p = H.veteran()
			local c = H.docked()
			Actions.acceptContract(p, "c01_iron", c)
			H.load(p, "iron_ore", 6)
			Actions.deliverContract(p, "c01_iron", c)
			expect(Actions.contractStatus(p, "c01_iron", c)).to.equal("cooldown")
			local later = H.docked(nil, { now = H.NOW + Contracts.byId.c01_iron.cooldownSeconds })
			expect(Actions.contractStatus(p, "c01_iron", later)).to.equal("ok")
		end)

		it("supply contracts with bought goods keep cost accounting consistent", function()
			local p = H.veteran()
			p.zones.unlocked.sunset = true
			p.zones.unlocked.abyss = true
			p.ships.owned.turtle = true
			p.ships.equipped = "turtle"
			p.credits = 5000
			Actions.buyGood(p, H.docked("sunset_station"), "repair_parts", 10)
			local abyss = H.docked("abyss_station")
			expect(Actions.acceptContract(p, "c13_parts", abyss)).to.equal("ok")
			expect((Actions.deliverContract(p, "c13_parts", abyss))).to.equal("ok")
			expect(p.cargo.items.repair_parts).to.equal(2)
			expect(p.cargoCost.repair_parts > 0).to.equal(true)
		end)
	end)
end
