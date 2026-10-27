-- 예시 데이터: 설정 표 검사(수치는 모두 예시 데이터).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Benefits = require(Engine.Monetization.Benefits)
	local ContractBook = require(Engine.Contracts.ContractBook)
	local DynamicMarket = require(Engine.Economy.DynamicMarket)
	local MiningNode = require(Engine.Extensions.MiningNode)
	local WarpRoute = require(Engine.Travel.WarpRoute)
	local ZoneRules = require(Engine.Zones.ZoneRules)
	local Config = Game.Config
	local Contracts = require(Config.Contracts)
	local Daily = require(Config.Daily)
	local Items = require(Config.Items)
	local Market = require(Config.Market)
	local Monetization = require(Config.Monetization)
	local Nodes = require(Config.Nodes)
	local Ships = require(Config.Ships)
	local Sites = require(Config.Sites)
	local Stations = require(Config.Stations)
	local Systems = require(Config.Systems)
	local Tutorial = require(Config.Tutorial)
	local Upgrades = require(Config.Upgrades)
	local Strings = require(Game.Locale.Strings)

	describe("Content: world", function()
		it("has 3 star systems, each with a station and 2-3 mining sites", function()
			expect(#Systems.list).to.equal(3)
			for _, zone in Systems.list do
				local info = Systems.info[zone.id]
				expect(Stations.byId[info.station].system).to.equal(zone.id)
				expect(#info.sites >= 2 and #info.sites <= 3).to.equal(true)
				for _, siteId in info.sites do
					expect(Sites.byId[siteId].system).to.equal(zone.id)
				end
			end
			expect(#Sites.list).to.equal(8)
		end)

		it("zones pass the engine PvE check and are all reachable by warp", function()
			expect(#ZoneRules.validateCatalog(Systems.byId)).to.equal(0)
			for _, zone in Systems.list do
				expect(zone.pvp).to.equal(false)
				expect(WarpRoute.jumps(Systems.links, Systems.START, zone.id) ~= nil).to.equal(true)
			end
			expect(Systems.info[Systems.START].safety).to.equal("green")
		end)

		it("every site only spawns known nodes whose ores belong to that system", function()
			for _, site in Sites.list do
				for nodeId, weight in site.nodes do
					local node = Nodes.byId[nodeId]
					expect(node ~= nil and weight > 0).to.equal(true)
					for _, yield in node.yields do
						local item = Items.byId[yield.itemId]
						expect(item.kind).to.equal("ore")
						expect(table.find(item.zones, site.system) ~= nil).to.equal(true)
					end
				end
			end
		end)
	end)

	describe("Content: ores, nodes, ships", function()
		it("has at least 6 ores across all five rarities", function()
			expect(#Items.ores >= 6).to.equal(true)
			local rarities = {}
			for _, def in Items.ores do
				rarities[def.rarity] = true
			end
			for _, rarity in Items.RARITY_ORDER do
				expect(rarities[rarity]).to.equal(true)
			end
		end)

		it("every ore can be mined somewhere", function()
			for _, def in Items.ores do
				local found = false
				for _, node in Nodes.list do
					for _, yield in node.yields do
						if yield.itemId == def.id and yield.max > 0 then
							found = true
						end
					end
				end
				expect(found).to.equal(true)
			end
		end)

		it("node definitions pass the engine validator and get harder with rarity", function()
			for _, node in Nodes.list do
				local ok, field = MiningNode.validate(node)
				expect(ok).to.equal(true)
				expect(field).to.equal(nil)
			end
			expect(Nodes.byId.rock_pearl.hardness > Nodes.byId.rock_iron.hardness).to.equal(true)
		end)

		it("has 5 ships covering mining, cargo and fast roles", function()
			expect(#Ships.list).to.equal(5)
			local roles = {}
			for _, def in Ships.list do
				roles[def.role] = true
				expect(def.fuelCapacity > 0 and def.warpEfficiency > 0 and def.warpSpeed > 0).to.equal(true)
				for _, req in def.requires do
					expect(Ships.byId[req] ~= nil).to.equal(true)
				end
			end
			expect(roles.mining and roles.cargo and roles.fast).to.equal(true)
			expect(Ships.byId[Ships.STARTER].price).to.equal(0)
		end)

		it("the hardest node is reachable with some ship's upgrade cap", function()
			local axis = Upgrades.byId.power
			local best = 0
			for _, ship in Ships.list do
				best =
					math.max(best, ship.basePower + math.min(axis.maxLevel, ship.upgradeCap) * axis.perLevel)
			end
			for _, node in Nodes.list do
				expect(best >= node.hardness).to.equal(true)
			end
		end)
	end)

	describe("Content: market and contracts", function()
		it("market config is valid and every ore and good is traded at every station", function()
			expect(#DynamicMarket.validate(Market.config)).to.equal(0)
			local market = Market.new()
			for _, station in Stations.list do
				for _, def in Items.list do
					expect(DynamicMarket.canTrade(market, station.id, def.id)).to.equal(
						def.kind ~= "contract"
					)
				end
			end
		end)

		it("each good is cheaper to buy somewhere than it sells elsewhere (trade loop exists)", function()
			local market = Market.new()
			for _, good in Items.goods do
				local bestBuy, bestSell = math.huge, 0
				for _, station in Stations.list do
					local buy = DynamicMarket.buyPrice(market, station.id, good.id)
					if buy > 0 then
						bestBuy = math.min(bestBuy, buy)
					end
					bestSell = math.max(bestSell, DynamicMarket.sellPrice(market, station.id, good.id))
				end
				expect(bestSell > bestBuy).to.equal(true)
			end
		end)

		it("has at least 10 valid transport contracts using real cargo", function()
			expect(#Contracts.list >= 10).to.equal(true)
			expect(#ContractBook.validate(Contracts.list, Stations.byId)).to.equal(0)
			local delivers = 0
			for _, def in Contracts.list do
				local item = Items.byId[def.itemId]
				expect(item ~= nil).to.equal(true)
				if def.kind == "deliver" then
					delivers += 1
					expect(item.kind).to.equal("contract")
				else
					expect(item.kind ~= "contract").to.equal(true)
				end
				for _, zoneId in def.requiresZones or {} do
					expect(Systems.byId[zoneId] ~= nil).to.equal(true)
				end
			end
			expect(delivers >= 4).to.equal(true)
			expect(Contracts.byId[Contracts.TUTORIAL_CONTRACT].to).to.equal("anchor_station")
		end)
	end)

	describe("Content: monetization rules", function()
		it("has 3 game passes and 3 developer products, no paid random items", function()
			expect(#Monetization.passes).to.equal(3)
			expect(#Monetization.products).to.equal(3)
			for _, product in Monetization.products do
				for field in product do
					local lowered = string.lower(field)
					expect(lowered:find("random") == nil and lowered:find("chance") == nil).to.equal(true)
				end
			end
		end)

		it("pass effects never sell power, speed or prices", function()
			expect(#Benefits.validateEffects(Monetization.passEffects, Monetization.EXTRA_EFFECTS)).to.equal(
				0
			)
			for _, pass in Monetization.passes do
				for field in pass.effect do
					expect(Benefits.FORBIDDEN[field]).to.equal(nil)
				end
			end
		end)

		it("ships, upgrades and systems are not sold for Robux", function()
			local keys = {}
			for _, pass in Monetization.passes do
				keys[pass.key] = true
			end
			for _, product in Monetization.products do
				keys[product.key] = true
			end
			for _, ship in Ships.list do
				expect(keys[ship.id]).to.equal(nil)
			end
			for _, axis in Upgrades.list do
				expect(keys[axis.id]).to.equal(nil)
			end
			for _, zone in Systems.list do
				expect(keys[zone.id]).to.equal(nil)
			end
		end)

		it("all ids start at 0 until created on Creator Hub", function()
			for _, pass in Monetization.passes do
				expect(pass.id).to.equal(0)
			end
			for _, product in Monetization.products do
				expect(product.id).to.equal(0)
			end
		end)
	end)

	describe("Content: text", function()
		it("every name key referenced by config exists", function()
			local missing = {}
			local function need(key)
				if not Strings.has(key) then
					table.insert(missing, key)
				end
			end
			for _, list in
				{ Items.list, Nodes.list, Ships.list, Upgrades.list, Systems.list, Sites.list, Stations.list }
			do
				for _, def in list do
					need(def.nameKey)
				end
			end
			for _, def in Ships.list do
				need("role." .. def.role)
			end
			for _, rarity in Items.RARITY_ORDER do
				need("rarity." .. rarity)
			end
			for _, pass in Monetization.passes do
				need(pass.nameKey)
				need(pass.descKey)
			end
			for _, product in Monetization.products do
				need(product.nameKey)
				need(product.descKey)
			end
			for _, step in Tutorial.steps do
				need(step.textKey)
			end
			for _, quest in Daily.questPool do
				need("quest." .. quest.kind)
			end
			for trailId in Monetization.trails do
				need("trail." .. trailId)
			end
			for _, def in Contracts.list do
				need("contract." .. def.kind)
			end
			expect(table.concat(missing, ",")).to.equal("")
		end)

		it("every failure reason the server can send has a message", function()
			local Text = require(Game.Locale.Text)
			local reasons = {
				-- Actions 교역·연료, 엔진 Shipyard·UpgradeTree·ZoneRules·WarpRoute
				"not_docked",
				"unknown_item",
				"contract_cargo",
				"not_traded",
				"empty",
				"not_sold_here",
				"no_space",
				"no_credits",
				"full",
				"unknown_ship",
				"owned",
				"not_owned",
				"requires_ship",
				"requires_zone",
				"unknown_axis",
				"max_level",
				"ship_cap",
				"unknown_zone",
				"unlocked",
				"locked",
				"same_zone",
				"unknown_route",
				"no_fuel",
				"busy",
				-- 서비스가 직접 보내는 것
				"not_seated",
				"warping",
				"cooling",
				"rate_limited",
				"not_vip",
				"generic",
				"too_hard",
			}
			for _, reason in reasons do
				expect(Strings.has("err." .. reason)).to.equal(true)
			end
			-- 엔진 ContractBook 사유("full" 은 계약 수 전용 문구로 바꿔 보낸다)
			for _, reason in
				{
					"unknown",
					"active",
					"not_active",
					"cooldown",
					"wrong_station",
					"locked",
					"full",
					"no_space",
					"missing_cargo",
				}
			do
				expect(Strings.has(Text.contractReasonKey(reason))).to.equal(true)
			end
			expect(Text.contractReasonKey("full")).to.equal("err.contracts_full")
		end)

		it("in-game text avoids banned words and other companies' names", function()
			-- 금지어를 그대로 쓰지 않도록 조각으로 이어 붙인다
			local banned = {
				"offi" .. "cial",
				"공" .. "식",
				"le" .. "go",
				"미니" .. "피규어",
				"스타 " .. "시티즌",
				"star " .. "citizen",
				"mini" .. "fig",
			}
			for _, language in Strings.LANGUAGES do
				for key, text in Strings.all(language) do
					local lowered = string.lower(text)
					for _, word in banned do
						if lowered:find(word, 1, true) then
							error(("banned word in %s (%s)"):format(key, language))
						end
					end
				end
			end
			expect(Strings.get("game.studio"):find("StarRoad", 1, true) ~= nil).to.equal(true)
		end)
	end)
end
