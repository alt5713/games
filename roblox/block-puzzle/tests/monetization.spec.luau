--[[
	폴리싱 Phase 5 테스트: 수익화 원칙(편의·외형만, 페이투윈·유료 가챠 없음, 정하지 않은 가격은 예시 데이터)과
	MarketplaceService.ProcessReceipt 멱등 처리(같은 영수증을 몇 번 받아도 한 번만 지급).
	가격·id 는 모두 테스트용 예시 데이터다.
]]

return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local ReceiptProcessor = require(ServerScriptService.Server.Engine.ReceiptProcessor)
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Monetization = require(Shared.Game.Config.Monetization)
	local Skins = require(Shared.Game.Config.Skins)
	local Strings = require(Shared.Game.Locale.Strings)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Stars = require(Shared.Puzzle.Stars)
	local Levels = require(Shared.Levels)

	local function allItems()
		local list = {}
		for _, pass in Monetization.passes do
			table.insert(list, pass)
		end
		for _, product in Monetization.products do
			table.insert(list, product)
		end
		return list
	end

	describe("monetization rules", function()
		it("every item is convenience or cosmetic with an example price", function()
			for _, item in allItems() do
				expect(item.kind == "convenience" or item.kind == "cosmetic").to.equal(true)
				-- 아직 아무 가격도 확정하지 않았다: 전부 예시 데이터로 표시
				expect(item.priceStatus).to.equal("example")
				expect(item.examplePriceRobux > 0 and item.examplePriceRobux % 1 == 0).to.equal(true)
				expect(Strings.has(item.nameKey)).to.equal(true)
				expect(Strings.has(item.descKey)).to.equal(true)
			end
		end)

		it("products only have fixed, allowed effects (no random fields)", function()
			local base = {
				key = true,
				id = true,
				nameKey = true,
				descKey = true,
				kind = true,
				examplePriceRobux = true,
				priceStatus = true,
			}
			for _, product in Monetization.products do
				local effects = 0
				for field, value in product do
					if not base[field] then
						expect(Monetization.ALLOWED_EFFECTS[field]).to.equal(true)
						expect(type(value) == "number" and value > 0 and value % 1 == 0).to.equal(true)
						effects += 1
					end
				end
				expect(effects).to.equal(1)
			end
		end)

		it("has no gacha / loot box wording anywhere in the shop", function()
			local banned = {
				"random",
				"gacha",
				"loot",
				"lucky",
				"chance",
				"뽑기",
				"확률",
				"가챠",
				"랜덤",
				"상자",
			}
			for _, item in allItems() do
				local text = (
					item.key
					.. " "
					.. Strings.get(item.nameKey)
					.. " "
					.. Strings.get(item.descKey)
				):lower()
				for _, word in banned do
					expect(text:find(word, 1, true)).to.equal(nil)
				end
			end
		end)

		it("paid hints cannot buy 3 stars, skips give 0 stars", function()
			local level = Levels.list[5]
			local perfect = { pieces = level.stars.pieces, moves = 1, time = 1, hintsUsed = 1 }
			expect(Stars.compute(level.stars, perfect).stars).to.equal(2)
			local profile = ProfileTemplate.new()
			for i = 1, 4 do
				profile.levels[Levels.list[i].id] =
					{ stars = 1, bestTime = 1, bestMoves = 1, bestPieces = 1, clears = 1, skipped = false }
			end
			Progress.grantProduct(profile, "skip_token")
			local before = Progress.totalStars(profile)
			expect(Progress.useSkip(profile, level)).to.equal(true)
			expect(Progress.totalStars(profile)).to.equal(before)
		end)

		it("cosmetic skins change colour/material only and the invite skin is not for sale", function()
			for _, skin in Skins.list do
				expect(#skin.palette).to.equal(#Skins.list[1].palette)
				if skin.pass then
					expect(Monetization.passByKey[skin.pass].kind).to.equal("cosmetic")
				end
			end
			expect(Skins.byKey.friend.pass).to.equal(nil)
		end)
	end)

	describe("ProcessReceipt idempotency", function()
		local HINT, SKIP = 501, 502

		local function processorFor(env)
			return ReceiptProcessor.new({
				getProfile = function(userId)
					return env.profiles[userId]
				end,
				save = function(userId)
					env.saves += 1
					if env.saveOk then
						env.stored[userId] = SessionStore.deepCopy(env.profiles[userId])
					end
					return env.saveOk
				end,
				productKeyForId = function(id)
					return if id == HINT then "hint_pack_3" elseif id == SKIP then "skip_token" else nil
				end,
				handlers = env.handlers or {
					hint_pack_3 = function(copy)
						return Progress.grantProduct(copy, "hint_pack_3"), nil
					end,
					skip_token = function(copy)
						return Progress.grantProduct(copy, "skip_token"), nil
					end,
				},
				maxReceipts = env.maxReceipts,
			})
		end

		local function newEnv()
			return { profiles = { [1] = ProfileTemplate.new() }, stored = {}, saves = 0, saveOk = true }
		end

		local function receipt(id, product)
			return { PurchaseId = id, PlayerId = 1, ProductId = product or HINT }
		end

		it("grants exactly the defined amount for each product", function()
			local env = newEnv()
			local p = processorFor(env)
			expect(ReceiptProcessor.process(p, receipt("a", HINT))).to.equal("PurchaseGranted")
			expect(ReceiptProcessor.process(p, receipt("b", SKIP))).to.equal("PurchaseGranted")
			expect(env.profiles[1].hints.tokens).to.equal(Monetization.productByKey.hint_pack_3.hintTokens)
			expect(env.profiles[1].skipTokens).to.equal(Monetization.productByKey.skip_token.skipTokens)
		end)

		it("ten retries of the same receipt grant once", function()
			local env = newEnv()
			local p = processorFor(env)
			for _ = 1, 10 do
				expect(ReceiptProcessor.process(p, receipt("same"))).to.equal("PurchaseGranted")
			end
			expect(env.profiles[1].hints.tokens).to.equal(3)
			expect(#env.profiles[1].receipts).to.equal(1)
		end)

		it("a handler error or refusal changes nothing and is retried later", function()
			local env = newEnv()
			local fail = true
			env.handlers = {
				hint_pack_3 = function(copy)
					copy.hints.tokens += 3
					if fail then
						error("boom")
					end
					return true, nil
				end,
			}
			local p = processorFor(env)
			expect(ReceiptProcessor.process(p, receipt("h"))).to.equal("NotProcessedYet")
			expect(env.profiles[1].hints.tokens).to.equal(0) -- 사본에서 실패 → 원본 그대로
			expect(#env.profiles[1].receipts).to.equal(0)
			fail = false
			expect(ReceiptProcessor.process(p, receipt("h"))).to.equal("PurchaseGranted")
			expect(env.profiles[1].hints.tokens).to.equal(3)
		end)

		it("a new server that loads the saved profile does not grant again", function()
			local env = newEnv()
			ReceiptProcessor.process(processorFor(env), receipt("x"))
			-- 다른 서버: 저장된 프로필을 불러와 새 처리기로 같은 영수증을 받는다
			local other = {
				profiles = { [1] = SessionStore.deepCopy(env.stored[1]) },
				stored = {},
				saves = 0,
				saveOk = true,
			}
			expect(ReceiptProcessor.process(processorFor(other), receipt("x"))).to.equal("PurchaseGranted")
			expect(other.profiles[1].hints.tokens).to.equal(3)
		end)

		it("a grant that was never saved is granted again on the next server (no loss)", function()
			local env = newEnv()
			env.saveOk = false
			expect(ReceiptProcessor.process(processorFor(env), receipt("y"))).to.equal("NotProcessedYet")
			-- 저장 실패한 채 서버가 꺼짐 → 다음 서버는 옛 프로필(영수증 없음)을 불러온다
			local other = newEnv()
			expect(ReceiptProcessor.process(processorFor(other), receipt("y"))).to.equal("PurchaseGranted")
			expect(other.profiles[1].hints.tokens).to.equal(3)
		end)

		it("keeps the newest receipts when the list is trimmed", function()
			local env = newEnv()
			env.maxReceipts = 5
			local p = processorFor(env)
			for i = 1, 8 do
				ReceiptProcessor.process(p, receipt("r" .. i))
			end
			local receipts = env.profiles[1].receipts
			expect(#receipts).to.equal(5)
			expect(receipts[1]).to.equal("r4")
			expect(receipts[5]).to.equal("r8")
			ReceiptProcessor.process(p, receipt("r8"))
			expect(env.profiles[1].hints.tokens).to.equal(24)
		end)

		it("an afterCommit error does not undo or repeat the grant", function()
			local env = newEnv()
			env.handlers = {
				hint_pack_3 = function(copy)
					return Progress.grantProduct(copy, "hint_pack_3"),
						function()
							error("notify failed")
						end
				end,
			}
			local p = processorFor(env)
			expect(ReceiptProcessor.process(p, receipt("c"))).to.equal("PurchaseGranted")
			expect(ReceiptProcessor.process(p, receipt("c"))).to.equal("PurchaseGranted")
			expect(env.profiles[1].hints.tokens).to.equal(3)
		end)

		it("a numeric PurchaseId is treated the same as its string form", function()
			local env = newEnv()
			local p = processorFor(env)
			ReceiptProcessor.process(p, { PurchaseId = 777 :: any, PlayerId = 1, ProductId = HINT })
			ReceiptProcessor.process(p, receipt("777"))
			expect(env.profiles[1].hints.tokens).to.equal(3)
		end)
	end)
end
