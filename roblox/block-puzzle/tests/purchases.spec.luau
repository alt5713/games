return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local GamePassCache = require(ServerScriptService.Server.Engine.GamePassCache)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local MockMarketplace = require(script.Parent.mocks.MockMarketplace)

	local HINT_ID, SKIP_ID = 1001, 1002 -- 테스트용 예시 id

	local function setup()
		local env = { profile = ProfileTemplate.new(), saveOk = true, saves = 0 }
		env.processor = ReceiptProcessor.new({
			getProfile = function(userId)
				return if userId == 1 then env.profile else nil
			end,
			save = function()
				env.saves += 1
				return env.saveOk
			end,
			productKeyForId = function(id)
				return if id == HINT_ID then "hint_pack_3" elseif id == SKIP_ID then "skip_token" else nil
			end,
			handlers = {
				hint_pack_3 = function(copy)
					return Progress.grantProduct(copy, "hint_pack_3"), nil
				end,
				skip_token = function(copy)
					return Progress.grantProduct(copy, "skip_token"), nil
				end,
			},
		})
		return env
	end

	local function receipt(id, product)
		return { PurchaseId = id, PlayerId = 1, ProductId = product }
	end

	describe("ProcessReceipt (single callback + PurchaseId dedupe)", function()
		it("grants a hint pack once per PurchaseId", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("P1", HINT_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(ReceiptProcessor.process(env.processor, receipt("P1", HINT_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(env.profile.hints.tokens).to.equal(3)
			expect(ReceiptProcessor.process(env.processor, receipt("P2", HINT_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(env.profile.hints.tokens).to.equal(6)
		end)

		it("save failure → NotProcessedYet, retry does not grant twice", function()
			local env = setup()
			env.saveOk = false
			expect(ReceiptProcessor.process(env.processor, receipt("S1", SKIP_ID))).to.equal(
				"NotProcessedYet"
			)
			expect(env.profile.skipTokens).to.equal(1)
			env.saveOk = true
			expect(ReceiptProcessor.process(env.processor, receipt("S1", SKIP_ID))).to.equal(
				"PurchaseGranted"
			)
			expect(env.profile.skipTokens).to.equal(1)
		end)

		it("unknown product or offline player is not granted", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("U1", 9))).to.equal("NotProcessedYet")
			local offline = ReceiptProcessor.process(
				env.processor,
				{ PurchaseId = "U2", PlayerId = 2, ProductId = HINT_ID }
			)
			expect(offline).to.equal("NotProcessedYet")
			expect(#env.profile.receipts).to.equal(0)
		end)

		it("keeps the PurchaseId inside the profile that gets saved", function()
			local env = setup()
			ReceiptProcessor.process(env.processor, receipt("K1", HINT_ID))
			expect(table.find(env.profile.receipts, "K1") ~= nil).to.equal(true)
		end)
	end)

	describe("GamePassCache", function()
		it("caches ownership and retries failures", function()
			local market = MockMarketplace.new({ [1] = { [77] = true } })
			local cache = GamePassCache.new({ marketplace = market, attempts = 2 })
			market:failNext(1)
			local owns, known = GamePassCache.owns(cache, 1, 77)
			expect(owns).to.equal(true)
			expect(known).to.equal(true)
			GamePassCache.owns(cache, 1, 77)
			expect(market.calls).to.equal(2)
			-- id 0(아직 없음)은 API 를 부르지 않고 미보유
			expect(GamePassCache.owns(cache, 1, 0)).to.equal(false)
			expect(market.calls).to.equal(2)
		end)
	end)
end
