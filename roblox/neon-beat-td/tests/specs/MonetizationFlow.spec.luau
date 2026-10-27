return function()
	-- Main.server 전체 부팅 상태에서 MarketplaceService.ProcessReceipt 와 패스 혜택을 검증한다
	local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
	local RETRY = Enum.ProductPurchaseDecision.NotProcessedYet

	local function boot()
		local h = ServerHarness.new()
		local Config = h:shared("Monetization/Config")
		Config.productByKey("confetti_10").id = 7001
		Config.productByKey("glow_mint").id = 7002
		Config.passByKey("neonPack").id = 8001
		Config.passByKey("speed2x").id = 8002
		Config.passByKey("loadoutPresets").id = 8003
		h:boot()
		return h, Config
	end

	local function receipt(purchaseId, productId, userId)
		return { PlayerId = userId, ProductId = productId, PurchaseId = purchaseId, CurrencySpent = 25 }
	end

	describe("ProcessReceipt (booted server)", function()
		it("is registered once and grants each PurchaseId exactly once", function()
			local h = boot()
			local p = h:join(1001)
			local process = h.marketplace.ProcessReceipt
			expect(type(process)).to.equal("function")
			expect(process(receipt("P1", 7001, 1001))).to.equal(GRANTED)
			expect(process(receipt("P1", 7001, 1001))).to.equal(GRANTED)
			expect(h:invoke(p, "GetProfile").charges.confetti).to.equal(10)
			-- 저장까지 확정된 상태 (서버가 죽어도 유지)
			local saved = h.dataStores:GetDataStore("NBT_Profiles_v1").data["u_1001"].data
			expect(saved.charges.confetti).to.equal(10)
			expect(table.find(saved.purchaseHistory, "P1") ~= nil).to.equal(true)
		end)

		it("defers (NotProcessedYet) when the buyer is not on this server, grants after they join", function()
			local h = boot()
			local process = h.marketplace.ProcessReceipt
			expect(process(receipt("P2", 7002, 1002))).to.equal(RETRY)
			local p = h:join(1002)
			expect(process(receipt("P2", 7002, 1002))).to.equal(GRANTED)
			expect(h:invoke(p, "GetProfile").cosmetics.owned.glow_mint).to.equal(true)
		end)

		it("a receipt replayed on another server after a restart is not granted again", function()
			local h = boot()
			local p = h:join(1003)
			h.marketplace.ProcessReceipt(receipt("P3", 7001, 1003))
			h:leave(p)
			-- 같은 DataStore 를 쓰는 새 서버
			local h2 = ServerHarness.new({ dataStoreService = h.dataStores, jobId = "server-2" })
			local Config = h2:shared("Monetization/Config")
			Config.productByKey("confetti_10").id = 7001
			h2:boot()
			local p2 = h2:join(1003)
			expect(h2.marketplace.ProcessReceipt(receipt("P3", 7001, 1003))).to.equal(GRANTED)
			expect(h2:invoke(p2, "GetProfile").charges.confetti).to.equal(10)
		end)
	end)

	describe("Passes are convenience/cosmetic only", function()
		it("cosmetic pass unlocks cosmetics on join; gems are unchanged", function()
			local h = ServerHarness.new()
			local Config = h:shared("Monetization/Config")
			Config.passByKey("neonPack").id = 8001
			h.marketplace.owned["1101:8001"] = true
			h:boot()
			local p = h:join(1101)
			local prof = h:invoke(p, "GetProfile")
			expect(prof.cosmetics.owned.glow_sunset).to.equal(true)
			expect(prof.cosmetics.owned.trail_aurora).to.equal(true)
			expect(prof.passes.neonPack).to.equal(true)
			local Profile = h:shared("Meta/Profile")
			expect(prof.gems).to.equal(Profile.STARTING_GEMS)
		end)

		it("match rewards are identical with or without passes", function()
			local h = ServerHarness.new()
			local Config = h:shared("Monetization/Config")
			for _, pass in Config.passes do
				pass.id = 8100 + #pass.key
				h.marketplace.owned["1201:" .. pass.id] = true
			end
			h:boot()
			local payer = h:join(1201)
			local free = h:join(1202)
			local pad = h:shared("Config/GameConfig").MAPS[1] .. ":normal"
			h:fire(payer, "JoinQueue", pad)
			h:fire(free, "JoinQueue", pad)
			h:advance(12)
			local match = h:service("MatchService").getMatch(payer)
			match.state.wavesCleared = 4
			local g1 = h:invoke(payer, "GetProfile").gems
			local g2 = h:invoke(free, "GetProfile").gems
			match.state.status = "defeat"
			h:advance(0.2)
			expect(h:invoke(payer, "GetProfile").gems - g1).to.equal(h:invoke(free, "GetProfile").gems - g2)
		end)

		it("2x speed: only pass owners can turn it on, anyone can turn it off", function()
			local h = ServerHarness.new()
			local Config = h:shared("Monetization/Config")
			Config.passByKey("speed2x").id = 8002
			h.marketplace.owned["1301:8002"] = true
			h:boot()
			local owner = h:join(1301)
			local other = h:join(1302)
			local pad = h:shared("Config/GameConfig").MAPS[1] .. ":normal"
			h:fire(owner, "JoinQueue", pad)
			h:fire(other, "JoinQueue", pad)
			h:advance(12)
			local match = h:service("MatchService").getMatch(owner)
			h:fire(other, "ToggleSpeed")
			expect(match.state.speed).to.equal(1)
			h:fire(owner, "ToggleSpeed")
			expect(match.state.speed).to.equal(2)
			h:advance(2)
			h:fire(other, "ToggleSpeed")
			expect(match.state.speed).to.equal(1)
		end)

		it("confetti is a pure effect: consumes a charge, changes nothing else", function()
			local h = boot()
			local p = h:join(1401)
			h.marketplace.ProcessReceipt(receipt("C1", 7001, 1401))
			h:fire(p, "JoinQueue", h:shared("Config/GameConfig").MAPS[1] .. ":normal")
			h:advance(12)
			local match = h:service("MatchService").getMatch(p)
			local volts = match.state.players[1401].volts
			local lives = match.state.sim.lives
			h:fire(p, "UseConfetti")
			expect(#h:matchEvents(p, "confetti")).to.equal(1)
			expect(h:invoke(p, "GetProfile").charges.confetti).to.equal(9)
			expect(match.state.players[1401].volts).to.equal(volts)
			expect(match.state.sim.lives).to.equal(lives)
		end)

		it("loadout presets require the pass", function()
			local h = boot()
			local p = h:join(1501)
			h:fire(p, "LoadoutPreset", "save", 1)
			expect(next(h:invoke(p, "GetProfile").presets)).to.equal(nil)
			h.marketplace.PromptGamePassPurchaseFinished:Fire(p, 8003, true)
			h:advance(2)
			h:fire(p, "LoadoutPreset", "save", 1)
			expect(#h:invoke(p, "GetProfile").presets[1] > 0).to.equal(true)
		end)
	end)
end
