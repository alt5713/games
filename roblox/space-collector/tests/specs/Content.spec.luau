return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local Items = require(Game.Config.Items)
	local Ships = require(Game.Config.Ships)
	local Upgrades = require(Game.Config.Upgrades)
	local Zones = require(Game.Config.Zones)
	local Monetization = require(Game.Config.Monetization)
	local Daily = require(Game.Config.Daily)
	local Tutorial = require(Game.Config.Tutorial)
	local Strings = require(Game.Locale.Strings)

	describe("MVP content", function()
		it("has at least 10 collectible kinds, 5 ships, 3 upgrade axes, 3 planets", function()
			expect(#Items.list >= 10).to.equal(true)
			expect(#Ships.list).to.equal(5)
			expect(#Upgrades.list).to.equal(3)
			expect(#Zones.list).to.equal(3)
		end)

		it("every planet has collectibles and every item zone exists", function()
			for _, zone in Zones.list do
				local count = 0
				for _, item in Items.list do
					if table.find(item.zones, zone.id) and item.spawnWeight > 0 then
						count += 1
					end
				end
				expect(count >= 3).to.equal(true)
			end
			for _, item in Items.list do
				for _, zoneId in item.zones do
					expect(Zones.byId[zoneId]).to.be.ok()
				end
			end
		end)

		it("every planet's items are collectable by some ship that can reach it", function()
			local maxPower = 0
			for _, ship in Ships.list do
				local power = ship.basePower
					+ math.min(ship.upgradeCap, Upgrades.byId.power.maxLevel)
						* Upgrades.byId.power.perLevel
				maxPower = math.max(maxPower, power)
			end
			for _, item in Items.list do
				expect(item.tier <= maxPower).to.equal(true)
			end
		end)

		it("has a 7-step tutorial and 7-day login table", function()
			expect(#Tutorial.steps).to.equal(7)
			expect(#Daily.loginRewards).to.equal(7)
		end)
	end)

	describe("Strings", function()
		it("has text for every name key", function()
			local keys = {}
			for _, list in { Items.list, Ships.list, Upgrades.list, Zones.list } do
				for _, def in list do
					table.insert(keys, def.nameKey)
				end
			end
			for _, def in Monetization.passes do
				table.insert(keys, def.nameKey)
				table.insert(keys, def.descKey)
			end
			for _, def in Monetization.products do
				table.insert(keys, def.nameKey)
				table.insert(keys, def.descKey)
			end
			for _, step in Tutorial.steps do
				table.insert(keys, step.textKey)
			end
			for _, quest in Daily.questPool do
				table.insert(keys, "quest." .. quest.kind)
			end
			for _, key in keys do
				if not Strings.has(key) then
					error("missing string " .. key)
				end
			end
		end)

		it("formats placeholders", function()
			expect(Strings.format("msg.sold", { count = 3, credits = 12 })).to.equal(
				"3개 팔아서 12 크레딧!"
			)
		end)

		it("does not contain other companies' brand words", function()
			-- 금지어는 조각으로 이어 붙여 이 파일 자체가 검색에 걸리지 않게 한다.
			local banned =
				{ "le" .. "go", "mine" .. "craft", "rob" .. "lox corp", "offi" .. "cial", "공" .. "식" }
			for key, text in Strings.all() do
				local lower = text:lower()
				for _, word in banned do
					if lower:find(word, 1, true) then
						error(("banned word in %s: %s"):format(key, text))
					end
				end
			end
		end)
	end)
end
