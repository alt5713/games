return function()
	local ctx = Loader.new()
	local Profile = ctx:shared("Meta/Profile")
	local Inventory = ctx:shared("Meta/Inventory")
	local Summon = ctx:shared("Meta/Summon")
	local Evolution = ctx:shared("Meta/Evolution")
	local UnitDefs = ctx:shared("Units/UnitDefs")
	local Rng = ctx:shared("Util/Rng")

	describe("Profile", function()
		it("default profile has starter units equipped", function()
			local d = Profile.default(5)
			expect(d.gems).to.equal(Profile.STARTING_GEMS)
			expect(#d.loadout).to.equal(2)
			expect(d.units[d.loadout[1]].defId).to.equal("kick_drummer")
		end)
		it("reconcile fills missing fields and keeps existing values", function()
			local d = Profile.reconcile({
				gems = 999,
				units = { u7 = { defId = "prism_diva", evolved = true, obtainedAt = 1 } },
				loadout = { "u7" },
				stats = { kills = 5 },
			})
			expect(d.gems).to.equal(999)
			expect(d.stats.kills).to.equal(5)
			expect(d.stats.wins).to.equal(0)
			expect(d.units.u7.defId).to.equal("prism_diva")
			expect(d.units.u1).to.equal(nil) -- 기존 인벤토리에 기본 유닛을 섞지 않음
			expect(d.version).to.equal(Profile.VERSION)
		end)
		it("reconcile handles garbage and empty inventories", function()
			expect(Profile.reconcile(nil).gems).to.equal(Profile.STARTING_GEMS)
			local d = Profile.reconcile({ units = {}, loadout = {} })
			expect(#d.loadout).to.equal(2)
		end)
		it("purchase history is capped and public copy hides it", function()
			local d = Profile.default()
			for i = 1, Profile.PURCHASE_HISTORY_LIMIT + 5 do
				Profile.recordPurchase(d, "p" .. i)
			end
			expect(#d.purchaseHistory).to.equal(Profile.PURCHASE_HISTORY_LIMIT)
			expect(Profile.hasPurchase(d, "p1")).to.equal(false)
			expect(Profile.hasPurchase(d, "p" .. (Profile.PURCHASE_HISTORY_LIMIT + 5))).to.equal(true)
			expect(Profile.public(d).purchaseHistory).to.equal(nil)
		end)
	end)

	describe("Inventory", function()
		it("adds units with unique uids", function()
			local d = Profile.default()
			local a = Inventory.addUnit(d, "synth_caster")
			local b = Inventory.addUnit(d, "synth_caster")
			expect(a ~= b).to.equal(true)
			expect(select(2, Inventory.addUnit(d, "fake_unit"))).to.equal("bad_unit")
		end)
		it("equips into slots, prevents duplicate kinds, respects slot count", function()
			local d = Profile.default()
			local s1 = Inventory.addUnit(d, "synth_caster")
			local s2 = Inventory.addUnit(d, "synth_caster")
			expect(Inventory.equip(d, s1, 3, 4)).to.equal(true)
			expect(#d.loadout).to.equal(3)
			expect(Inventory.equip(d, s2, 1, 4)).to.equal(true)
			expect(table.find(d.loadout, s1)).to.equal(nil) -- 같은 종류 교체
			expect(d.loadout[1]).to.equal(s2)
			expect(select(2, Inventory.equip(d, s1, 5, 4))).to.equal("bad_slot")
			expect(select(2, Inventory.equip(d, "nope", 1, 4))).to.equal("bad_unit")
			expect(select(2, Inventory.equip(d, s1, 0.5, 4))).to.equal("bad_slot")
		end)
		it("everyone has the same slot count; extra slots cannot be bought", function()
			local d = Profile.default()
			for _, id in { "synth_caster", "bass_golem", "echo_sniper", "chorus_angel" } do
				local uid = Inventory.addUnit(d, id)
				expect(select(2, Inventory.equip(d, uid, Inventory.BASE_SLOTS + 1, Inventory.slotCount()))).to.equal(
					"bad_slot"
				)
				Inventory.equip(
					d,
					uid,
					math.min(#d.loadout + 1, Inventory.slotCount()),
					Inventory.slotCount()
				)
			end
			expect(#d.loadout <= Inventory.BASE_SLOTS).to.equal(true)
			expect(#Inventory.loadoutEntries(d, Inventory.slotCount())).to.equal(Inventory.BASE_SLOTS)
		end)
		it("loadout presets save and restore only units still owned", function()
			local d = Profile.default()
			local s = Inventory.addUnit(d, "synth_caster")
			Inventory.equip(d, s, 3, Inventory.slotCount())
			expect(Inventory.savePreset(d, 1)).to.equal(true)
			Inventory.unequip(d, s)
			expect(Inventory.loadPreset(d, 1)).to.equal(true)
			expect(table.find(d.loadout, s) ~= nil).to.equal(true)
			Inventory.removeUnit(d, s)
			Inventory.loadPreset(d, 1)
			expect(table.find(d.loadout, s)).to.equal(nil)
			expect(select(2, Inventory.loadPreset(d, 2))).to.equal("empty_preset")
			expect(select(2, Inventory.savePreset(d, 9))).to.equal("bad_preset")
			expect(select(2, Inventory.savePreset(d, 0.5))).to.equal("bad_preset")
		end)
		it("unequip keeps at least one unit", function()
			local d = Profile.default()
			expect(Inventory.unequip(d, "u1")).to.equal(true)
			expect(Inventory.unequip(d, "u2")).to.equal(false)
		end)
	end)

	describe("Summon", function()
		it("published rates sum to 100% and every unit is listed", function()
			local rates = Summon.ratesTable("standard")
			local total, unitTotal, units = 0, 0, 0
			for _, r in rates do
				total += r.percent
				for _, u in r.units do
					unitTotal += u.percent
					units += 1
				end
			end
			expect(total).to.near(100, 1e-9)
			expect(unitTotal).to.near(100, 1e-9)
			expect(units).to.equal(#UnitDefs.list)
		end)
		it("observed distribution matches the published rates", function()
			local rng = Rng.new(2026)
			local banner = Summon.banners.standard
			local counts = { common = 0, rare = 0, epic = 0, legendary = 0 }
			local N = 20000
			for _ = 1, N do
				local _, rarity = Summon.roll(rng, banner, 0) -- 천장 없이 순수 확률
				counts[rarity] += 1
			end
			for _, entry in banner.rates do
				local observed = counts[entry.rarity] / N
				expect(math.abs(observed - entry.weight) < 0.012).to.equal(true)
			end
		end)
		it("pity guarantees a legendary within the limit", function()
			local alwaysCommon = {
				next = function()
					return 0
				end,
			}
			local banner = Summon.banners.standard
			local pity = 0
			local gotAt = nil
			for i = 1, banner.pity do
				local _, rarity, newPity = Summon.roll(alwaysCommon, banner, pity)
				pity = newPity
				if rarity == "legendary" then
					gotAt = i
					break
				end
			end
			expect(gotAt).to.equal(banner.pity)
			expect(pity).to.equal(0)
		end)
		it("perform charges gems, uses tickets first, and adds units", function()
			local d = Profile.default()
			d.gems = 1000
			d.summonTickets = 3
			local ok, results = Summon.perform(d, Rng.new(1), "standard", 10)
			expect(ok).to.equal(true)
			expect(#results).to.equal(10)
			expect(d.summonTickets).to.equal(0)
			expect(d.gems).to.equal(1000 - 7 * 50)
			expect(Inventory.count(d)).to.equal(12)
			local ok10 = Summon.perform(d, Rng.new(1), "standard", 10)
			expect(ok10).to.equal(true)
			expect(d.gems).to.equal(1000 - 350 - 450) -- 10회 할인가
		end)
		it("perform rejects bad input and insufficient gems", function()
			local d = Profile.default()
			d.gems = 10
			expect(select(2, Summon.perform(d, Rng.new(1), "standard", 1))).to.equal("not_enough")
			expect(select(2, Summon.perform(d, Rng.new(1), "standard", 5))).to.equal("bad_count")
			expect(select(2, Summon.perform(d, Rng.new(1), "nope", 1))).to.equal("bad_banner")
			expect(d.gems).to.equal(10)
		end)
	end)

	describe("Evolution", function()
		it("consumes unequipped duplicates and gems", function()
			local d = Profile.default()
			d.gems = 500
			local base = "u1" -- 장착된 킥 드러머
			Inventory.addUnit(d, "kick_drummer")
			expect(select(2, Evolution.canEvolve(d, base))).to.equal("need_dupes")
			Inventory.addUnit(d, "kick_drummer")
			expect(Evolution.evolve(d, base)).to.equal(true)
			expect(d.units[base].evolved).to.equal(true)
			expect(d.gems).to.equal(400)
			expect(Inventory.count(d)).to.equal(2)
			expect(select(2, Evolution.evolve(d, base))).to.equal("already_evolved")
		end)
		it("does not consume equipped duplicates", function()
			local d = Profile.default()
			d.gems = 9999
			local a = Inventory.addUnit(d, "synth_caster")
			local b = Inventory.addUnit(d, "synth_caster")
			Inventory.equip(d, b, 3, 4)
			expect(#Inventory.duplicates(d, a)).to.equal(0)
		end)
		it("requires gems", function()
			local d = Profile.default()
			d.gems = 0
			Inventory.addUnit(d, "kick_drummer")
			Inventory.addUnit(d, "kick_drummer")
			expect(select(2, Evolution.evolve(d, "u1"))).to.equal("not_enough")
			expect(select(2, Evolution.evolve(d, 42))).to.equal("bad_unit")
		end)
	end)
end
