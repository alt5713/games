return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Feel = require(Shared.Game.Config.Feel)
	local ButtonState = require(Shared.Game.ButtonState)
	local Milestones = require(Shared.Puzzle.Milestones)
	local Levels = require(Shared.Levels)
	local Solver = require(Shared.Puzzle.Solver)
	local Strings = require(Shared.Game.Locale.Strings)
	local Monetization = require(Shared.Game.Config.Monetization)

	describe("Feel config", function()
		it("uses only built-in Roblox sounds with sane volume and speed", function()
			local count = 0
			for name, def in Feel.SOUNDS do
				count += 1
				expect(def.id:sub(1, #Feel.BUILTIN_SOUND_PREFIX)).to.equal(Feel.BUILTIN_SOUND_PREFIX)
				expect(def.volume > 0 and def.volume <= 1).to.equal(true)
				expect(def.speed >= 0.5 and def.speed <= 2).to.equal(true)
				expect(type(name)).to.equal("string")
			end
			for _, key in { "pick", "rotate", "place", "layer", "clear", "star", "reward", "error" } do
				expect(Feel.SOUNDS[key]).to.be.ok()
			end
			expect(count >= 8).to.equal(true)
		end)

		it("lights stars one by one with rising pitch", function()
			expect(#Feel.starSequence(0)).to.equal(0)
			local seq = Feel.starSequence(3)
			expect(#seq).to.equal(3)
			for i = 2, 3 do
				expect(seq[i].delay > seq[i - 1].delay).to.equal(true)
				expect(seq[i].speed > seq[i - 1].speed).to.equal(true)
			end
			expect(#Feel.starSequence(9)).to.equal(3)
		end)

		it("keeps particles, punch and popups small enough for phones", function()
			for _, def in Feel.PARTICLES do
				expect(def.count > 0 and def.count <= 80).to.equal(true)
				expect(def.lifetime > 0 and def.lifetime <= 1.5).to.equal(true)
			end
			expect(Feel.PUNCH.scale > 1 and Feel.PUNCH.scale <= 1.3).to.equal(true)
			expect(Feel.popupScale(1)).to.equal(1)
			expect(Feel.popupScale(100)).to.equal(1.5)
			expect(Feel.INFO_REFRESH > 0 and Feel.INFO_REFRESH <= 0.5).to.equal(true)
		end)

		it("cooldowns are at least as long as the server rate limit refill", function()
			local Remotes = require(Shared.Game.Net.Remotes)
			expect(Feel.COOLDOWN.hint >= 1 / Remotes.Rules.RequestHint.refill).to.equal(true)
			expect(Feel.COOLDOWN.skip >= 1 / Remotes.Rules.UseSkip.refill - 2).to.equal(true)
		end)
	end)

	describe("ButtonState", function()
		it("hint: ready / short / cooldown / hidden, each with a different text", function()
			local ready = ButtonState.hint({ free = 2, tokens = 1, unlimited = false }, true, 0)
			expect(ready.state).to.equal("ready")
			expect(ready.args.count).to.equal(3)
			local short = ButtonState.hint({ free = 0, tokens = 0, unlimited = false }, true, 0)
			expect(short.state).to.equal("short")
			local cooldown = ButtonState.hint({ free = 2, tokens = 0, unlimited = false }, true, 1.2)
			expect(cooldown.state).to.equal("cooldown")
			expect(cooldown.args.sec).to.equal(2)
			expect(ButtonState.hint({ free = 0, tokens = 0, unlimited = true }, true, 0).state).to.equal(
				"ready"
			)
			expect(ButtonState.hint(ready :: any, false, 0).state).to.equal("hidden")
			expect(ButtonState.hint(nil, true, 0).state).to.equal("short")
			-- 상태마다 글자가 다르다(색만으로 구분하지 않음)
			expect(ready.textKey ~= short.textKey and short.textKey ~= cooldown.textKey).to.equal(true)
		end)

		it("skip: tokens, free skip after waiting, none", function()
			expect(ButtonState.skip({ tokens = 1, free = 0, waitLeft = 0 }, true, 0).state).to.equal("ready")
			expect(ButtonState.skip({ tokens = 0, free = 1, waitLeft = 30 }, true, 0).state).to.equal(
				"cooldown"
			)
			expect(ButtonState.skip({ tokens = 0, free = 1, waitLeft = 0 }, true, 0).textKey).to.equal(
				"btn.skip_free"
			)
			expect(ButtonState.skip({ tokens = 0, free = 0, waitLeft = 0 }, true, 0).state).to.equal("short")
			expect(ButtonState.skip(nil, false, 0).state).to.equal("hidden")
		end)

		it("purchase: not ready while id is 0, owned, two-step confirm", function()
			local def = { key = "x", id = 0 }
			expect(ButtonState.purchase(def, false, nil).state).to.equal("not_ready")
			expect(ButtonState.purchase(def, true, nil).state).to.equal("owned")
			local live = { key = "x", id = 123 }
			expect(ButtonState.purchase(live, false, nil).state).to.equal("ready")
			expect(ButtonState.purchase(live, false, "x").state).to.equal("armed")
			expect(ButtonState.purchase({ key = "x", id = 123, enabled = false }, false, nil).state).to.equal(
				"not_ready"
			)
			-- 지금은 모든 상품 id 가 0(예시 데이터) → 전부 "준비 중"
			for _, product in Monetization.products do
				expect(ButtonState.purchase(product :: any, false, nil).state).to.equal("not_ready")
			end
		end)

		it("claim: not done / ready / cooldown / claimed", function()
			expect(ButtonState.claim(false, false, 0).state).to.equal("short")
			expect(ButtonState.claim(true, false, 0).state).to.equal("ready")
			expect(ButtonState.claim(true, false, 0.5).state).to.equal("cooldown")
			expect(ButtonState.claim(true, true, 0).state).to.equal("owned")
		end)

		it("every state has a style and every text key exists in both languages", function()
			local views = {
				ButtonState.hint({ free = 1, tokens = 0, unlimited = false }, true, 0),
				ButtonState.hint({ free = 0, tokens = 0, unlimited = true }, true, 0),
				ButtonState.hint({ free = 0, tokens = 0, unlimited = false }, true, 0),
				ButtonState.hint(nil, true, 3),
				ButtonState.skip({ tokens = 1, free = 1, waitLeft = 0 }, true, 0),
				ButtonState.skip({ tokens = 0, free = 1, waitLeft = 0 }, true, 0),
				ButtonState.skip({ tokens = 0, free = 1, waitLeft = 9 }, true, 0),
				ButtonState.skip({ tokens = 0, free = 0, waitLeft = 0 }, true, 0),
				ButtonState.purchase({ key = "a", id = 0 }, false, nil),
				ButtonState.purchase({ key = "a", id = 1 }, false, "a"),
				ButtonState.purchase({ key = "a", id = 1 }, true, nil),
				ButtonState.purchase({ key = "a", id = 1 }, false, nil),
				ButtonState.claim(true, false, 0),
				ButtonState.claim(true, true, 0),
				ButtonState.claim(false, false, 0),
			}
			for _, v in views do
				expect(v.style).to.be.ok()
				expect(Strings.has(v.textKey, "ko")).to.equal(true)
				expect(Strings.has(v.textKey, "en")).to.equal(true)
			end
		end)
	end)

	describe("Milestones (layer complete)", function()
		it("reports each layer once as it gets completed, ignoring wrong pieces", function()
			local level = Levels.byId.t02_little_tower -- 2층 탑
			local target = Levels.target(level)
			local totals = Milestones.layerTotals(target)
			expect(totals[0]).to.equal(1)
			expect(totals[1]).to.equal(1)
			local none = Milestones.completedLayers(target, {})
			local first = { { piece = "cube", rot = 1, x = 0, y = 0, z = 0 } }
			local afterFirst = Milestones.completedLayers(target, first)
			expect(Milestones.newlyCompleted(none, afterFirst)[1]).to.equal(0)
			local both = { first[1], { piece = "cube", rot = 1, x = 0, y = 1, z = 0 } }
			local afterBoth = Milestones.completedLayers(target, both)
			local fresh = Milestones.newlyCompleted(afterFirst, afterBoth)
			expect(#fresh).to.equal(1)
			expect(fresh[1]).to.equal(1)
			local wrong = { { piece = "cube", rot = 1, x = 0, y = 0, z = 0, wrong = true } }
			expect(Milestones.completedLayers(target, wrong)[0]).to.equal(nil)
		end)

		it("a full solution completes every layer of every level", function()
			for _, level in Levels.list do
				local target = Levels.target(level)
				local result = Solver.solve(target, level.pieces, { minimize = false })
				local done = Milestones.completedLayers(target, result.placements)
				for y in Milestones.layerTotals(target) do
					expect(done[y]).to.equal(true)
				end
			end
		end)
	end)
end
