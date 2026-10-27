return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Catalog = require(ReplicatedStorage.Shared.Trainees.Catalog)
	local Gacha = require(ReplicatedStorage.Shared.Trainees.Gacha)
	local Strings = require(ReplicatedStorage.Shared.Locale.Strings)

	local function seq(values)
		local i = 0
		return function()
			i += 1
			return values[i]
		end
	end

	describe("Trainee catalog", function()
		it("has names in both languages and every rarity populated", function()
			for _, t in Catalog.list do
				expect(Strings.tables.ko[t.nameKey] ~= nil).to.equal(true)
				expect(Strings.tables.en[t.nameKey] ~= nil).to.equal(true)
			end
			for _, rarity in Catalog.RARITIES do
				expect(#Catalog.byRarity[rarity] > 0).to.equal(true)
			end
		end)

		it("levels up on duplicates and caps at MAX_LEVEL", function()
			local trainees = {}
			expect(Catalog.add(trainees, "t_dotori")).to.equal("new")
			expect(Catalog.add(trainees, "t_dotori")).to.equal("levelup")
			expect(trainees.t_dotori.level).to.equal(2)
			expect(Catalog.add(trainees, "t_dotori")).to.equal("copy")
			for _ = 1, 50 do
				Catalog.add(trainees, "t_dotori")
			end
			expect(trainees.t_dotori.level).to.equal(Catalog.MAX_LEVEL)
		end)

		it("scales power with rarity and level", function()
			expect(Catalog.power("t_dotori", 1)).to.equal(1)
			expect(Catalog.power("t_aurora", 1)).to.equal(20)
			expect(Catalog.power("t_aurora", 3)).to.equal(40)
			expect(Catalog.power("nope", 1)).to.equal(0)
		end)
	end)

	describe("Gacha", function()
		it("publishes odds that sum to 100% for each pool", function()
			for poolName in Gacha.POOLS do
				local total = 0
				for _, row in Gacha.oddsTable(poolName) do
					expect(row.probability > 0).to.equal(true)
					total += row.probability
				end
				expect(total).to.be.near(1, 1e-9)
			end
		end)

		it("never gives common trainees from the lucky pool", function()
			for _, row in Gacha.oddsTable("lucky") do
				expect(row.rarity ~= "common").to.equal(true)
			end
		end)

		it("rolls deterministically with an injected rng", function()
			expect(Gacha.roll("standard", seq({ 0 }))).to.equal("t_dotori")
			expect(Catalog.get(Gacha.roll("standard", seq({ 0.999999 }))).rarity).to.equal("legendary")
			expect(Catalog.get(Gacha.roll("lucky", seq({ 0 }))).rarity).to.equal("rare")
		end)

		it("matches published odds over many rolls", function()
			-- 결정적 난수(Park–Miller LCG): Lune 에는 Random 이 없다.
			local state = 1234
			local function nextNumber()
				state = (state * 48271) % 2147483647
				return state / 2147483647
			end
			local counts = { common = 0, rare = 0, epic = 0, legendary = 0 }
			local n = 20000
			for _ = 1, n do
				local id = Gacha.roll("standard", nextNumber)
				local rarity = Catalog.get(id).rarity
				counts[rarity] += 1
			end
			expect(counts.common / n).to.be.near(0.70, 0.02)
			expect(counts.rare / n).to.be.near(0.24, 0.02)
			expect(counts.epic / n).to.be.near(0.05, 0.01)
			expect(counts.legendary / n).to.be.near(0.01, 0.005)
		end)

		it("prices fan draws from income with a floor and formats percents", function()
			expect(Gacha.standardCost(0)).to.equal(200)
			expect(Gacha.standardCost(10)).to.equal(1200)
			expect(Gacha.standardCost(10, 0)).to.equal(0)
			expect(Gacha.standardCost(10, 1)).to.equal(1200)
			expect(Gacha.percent(0.175)).to.equal("17.5%")
			expect(Gacha.percent(0.0025)).to.equal("0.25%")
			expect(Gacha.percent(0.7 / 4)).to.equal("17.5%")
		end)
	end)
end
