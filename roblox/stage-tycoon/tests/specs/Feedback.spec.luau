-- 품질 Phase 2: 스냅샷 차이 → 연출 이벤트, 연출 파라미터(Config/Effects)
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Feedback = require(ReplicatedStorage.Shared.UI.Feedback)
	local Effects = require(ReplicatedStorage.Shared.Config.Effects)

	local function kinds(events)
		local list = {}
		for _, event in events do
			table.insert(list, event.kind .. (if event.id then ":" .. event.id else ""))
		end
		return table.concat(list, ",")
	end

	local base = { fans = 100, pending = 0, owned = { "stage_practice", "dropper_mic" }, rebirths = 0 }

	describe("Feedback.diff", function()
		it("stays quiet on the first snapshot", function()
			expect(#Feedback.diff({}, base)).to.equal(0)
			expect(#Feedback.diff(nil, base)).to.equal(0)
		end)

		it("detects instant purchases and upgrades in catalog order", function()
			local nextSnap = table.clone(base)
			nextSnap.owned = { "stage_practice", "dropper_mic", "upgrade_mirror", "conveyor_basic" }
			nextSnap.fans = 0
			expect(kinds(Feedback.diff(base, nextSnap))).to.equal(
				"purchase:conveyor_basic,upgrade:upgrade_mirror"
			)
		end)

		it("detects construction start and completion", function()
			local building = table.clone(base)
			building.construction = { id = "stage_small_theater", remaining = 20 }
			expect(kinds(Feedback.diff(base, building))).to.equal("construct:stage_small_theater")
			local done = table.clone(base)
			done.owned = { "stage_practice", "dropper_mic", "stage_small_theater" }
			expect(kinds(Feedback.diff(building, done))).to.equal("built:stage_small_theater")
		end)

		it("reports the collected amount", function()
			local full = table.clone(base)
			full.pending = 250
			local emptied = table.clone(base)
			emptied.fans = 350
			local events = Feedback.diff(full, emptied)
			expect(kinds(events)).to.equal("collect")
			expect(events[1].amount).to.equal(250)
		end)

		it("does not mistake a pending reset by purchase for a collect", function()
			local full = table.clone(base)
			full.pending = 250
			local spent = table.clone(base)
			spent.fans = 25
			spent.pending = 0
			expect(#Feedback.diff(full, spent)).to.equal(0)
		end)

		it("reports auto-collect income and only a rebirth on rebirth", function()
			local auto = table.clone(base)
			auto.autoCollect = true
			auto.fans = 130
			local events = Feedback.diff(base, auto)
			expect(kinds(events)).to.equal("autoIncome")
			expect(events[1].amount).to.equal(30)
			local reborn =
				{ fans = 0, pending = 0, owned = { "stage_practice", "dropper_mic" }, rebirths = 1 }
			local rich = table.clone(base)
			rich.pending = 500
			expect(kinds(Feedback.diff(rich, reborn))).to.equal("rebirth")
		end)
	end)

	describe("Effects config", function()
		it("has a punch, sound and particle count for every feedback kind", function()
			for _, kind in { "purchase", "built", "upgrade" } do
				local punch = Effects.PUNCH[kind]
				expect(punch.scale > 1 and punch.scale < 1.5).to.equal(true)
				expect(punch.upTime + punch.downTime < 1).to.equal(true)
				expect(Effects.PARTICLES[kind] > 0).to.equal(true)
				expect(Effects.SOUNDS[kind]).to.be.ok()
			end
			expect(Effects.SOUNDS.collect).to.be.ok()
		end)

		it("only uses sounds bundled with the Roblox client", function()
			for kind, sound in Effects.SOUNDS do
				expect(sound.id:sub(1, #"rbxasset://sounds/") == "rbxasset://sounds/" or kind).to.equal(true)
				expect(sound.volume > 0 and sound.volume <= 1).to.equal(true)
			end
		end)

		it("caps effect parts with a budget", function()
			expect(Effects.budget(0, 40)).to.equal(40)
			expect(Effects.budget(Effects.MAX_ACTIVE_PARTS - 10, 40)).to.equal(10)
			expect(Effects.budget(Effects.MAX_ACTIVE_PARTS + 5, 40)).to.equal(0)
		end)
	end)
end
