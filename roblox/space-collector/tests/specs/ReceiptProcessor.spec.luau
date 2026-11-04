return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)

	local PRODUCT_ID = 555

	local function setup(overrides)
		overrides = overrides or {}
		local env = {
			profiles = { [1] = { credits = 0, receipts = {} } },
			saveResult = true,
			saves = 0,
			afterCalls = 0,
		}
		env.processor = ReceiptProcessor.new({
			getProfile = function(userId)
				return env.profiles[userId]
			end,
			save = function()
				env.saves += 1
				return env.saveResult
			end,
			productKeyForId = function(id)
				return if id == PRODUCT_ID then "credits_small" else nil
			end,
			handlers = overrides.handlers or {
				credits_small = function(profile)
					profile.credits += 100
					return true, function()
						env.afterCalls += 1
					end
				end,
			},
			maxReceipts = overrides.maxReceipts,
		})
		return env
	end

	local function receipt(purchaseId, playerId, productId)
		return { PurchaseId = purchaseId, PlayerId = playerId or 1, ProductId = productId or PRODUCT_ID }
	end

	describe("ReceiptProcessor", function()
		it("grants once and records the PurchaseId", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("PurchaseGranted")
			expect(env.profiles[1].credits).to.equal(100)
			expect(env.profiles[1].receipts[1]).to.equal("A")
			expect(env.afterCalls).to.equal(1)
		end)

		it("does not grant twice for the same PurchaseId", function()
			local env = setup()
			ReceiptProcessor.process(env.processor, receipt("A"))
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("PurchaseGranted")
			expect(env.profiles[1].credits).to.equal(100)
			expect(env.afterCalls).to.equal(1)
		end)

		it("grants separately for different PurchaseIds", function()
			local env = setup()
			ReceiptProcessor.process(env.processor, receipt("A"))
			ReceiptProcessor.process(env.processor, receipt("B"))
			expect(env.profiles[1].credits).to.equal(200)
		end)

		it("returns NotProcessedYet when the player is not in the server", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("A", 999))).to.equal("NotProcessedYet")
		end)

		it("returns NotProcessedYet for unknown products", function()
			local env = setup()
			expect(ReceiptProcessor.process(env.processor, receipt("A", 1, 1))).to.equal("NotProcessedYet")
			expect(#env.profiles[1].receipts).to.equal(0)
		end)

		it("leaves the profile untouched when the handler fails", function()
			local env = setup({
				handlers = {
					credits_small = function(profile)
						profile.credits += 100
						error("boom")
					end,
				},
			})
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("NotProcessedYet")
			expect(env.profiles[1].credits).to.equal(0)
			expect(#env.profiles[1].receipts).to.equal(0)
		end)

		it("leaves the profile untouched when the handler declines", function()
			local env = setup({
				handlers = {
					credits_small = function(profile)
						profile.credits += 100
						return false
					end,
				},
			})
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("NotProcessedYet")
			expect(env.profiles[1].credits).to.equal(0)
		end)

		it("returns NotProcessedYet when saving fails, then grants on retry without double grant", function()
			local env = setup()
			env.saveResult = false
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("NotProcessedYet")
			expect(env.profiles[1].credits).to.equal(100)
			env.saveResult = true
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("PurchaseGranted")
			expect(env.profiles[1].credits).to.equal(100)
		end)

		it("keeps the same profile table identity after commit", function()
			local env = setup()
			local before = env.profiles[1]
			ReceiptProcessor.process(env.processor, receipt("A"))
			expect(env.profiles[1]).to.equal(before)
		end)

		it("trims the receipt history to maxReceipts", function()
			local env = setup({ maxReceipts = 3 })
			for i = 1, 5 do
				ReceiptProcessor.process(env.processor, receipt("P" .. i))
			end
			local receipts = env.profiles[1].receipts
			expect(#receipts).to.equal(3)
			expect(receipts[1]).to.equal("P3")
			expect(receipts[3]).to.equal("P5")
		end)

		it("rejects a concurrent duplicate while the first is in flight", function()
			local env = setup()
			local inner
			env.processor.options.handlers.credits_small = function(profile)
				inner = ReceiptProcessor.process(env.processor, receipt("A"))
				profile.credits += 1
				return true
			end
			expect(ReceiptProcessor.process(env.processor, receipt("A"))).to.equal("PurchaseGranted")
			expect(inner).to.equal("NotProcessedYet")
			expect(env.profiles[1].credits).to.equal(1)
		end)
	end)
end
