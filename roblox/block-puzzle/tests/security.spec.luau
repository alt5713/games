return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Remotes = require(Shared.Game.Net.Remotes)
	local Validate = require(Shared.Engine.Security.Validate)
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)

	local function check(name, ...)
		return (Validate.args(Remotes.Rules[name].args, ...))
	end

	describe("remote argument validation", function()
		it("every ToServer remote has a rule", function()
			for name in Remotes.ToServer do
				expect(Remotes.Rules[name]).to.be.ok()
			end
		end)

		it("Place accepts only known pieces, rotations 1..24 and integer coordinates", function()
			expect(check("Place", "cube", 1, 0, 0, 0)).to.equal(true)
			expect(check("Place", "brick", 1, 0, 0, 0)).to.equal(false)
			expect(check("Place", "cube", 0, 0, 0, 0)).to.equal(false)
			expect(check("Place", "cube", 25, 0, 0, 0)).to.equal(false)
			expect(check("Place", "cube", 1, 0.5, 0, 0)).to.equal(false)
			expect(check("Place", "cube", 1, 0, 999, 0)).to.equal(false)
			expect(check("Place", "cube", 1, 0, 0 / 0, 0)).to.equal(false)
			expect(check("Place", "cube", 1, 0, 0, 0, "extra")).to.equal(false)
			expect(check("Place", { "cube" }, 1, 0, 0, 0)).to.equal(false)
		end)

		it("StartLevel and purchases accept only known ids", function()
			expect(check("StartLevel", "t01_first_piece")).to.equal(true)
			expect(check("StartLevel", "../../hack")).to.equal(false)
			expect(check("PromptPurchase", "hint_pack_3")).to.equal(true)
			expect(check("PromptPurchase", "free_robux")).to.equal(false)
			expect(check("SaveBuild", "slot1", "house")).to.equal(true)
			expect(check("SaveBuild", "slot1", "직접 쓴 이름")).to.equal(false)
		end)
	end)

	describe("quality phase 8: new remotes and limits", function()
		it("ClaimQuest takes only an integer 1..3; ClaimLogin takes nothing", function()
			expect(check("ClaimQuest", 1)).to.equal(true)
			expect(check("ClaimQuest", 3)).to.equal(true)
			for _, bad in { 0, 4, 1.5, "1", 0 / 0, math.huge, -1, {} } do
				expect(check("ClaimQuest", bad)).to.equal(false)
			end
			expect(check("ClaimQuest", 1, 2)).to.equal(false)
			expect(check("ClaimLogin")).to.equal(true)
			expect(check("ClaimLogin", "please")).to.equal(false)
		end)

		it("save slots: all seven slots are valid names, nothing else", function()
			expect(check("SaveBuild", "slot7", "house")).to.equal(true)
			expect(check("SaveBuild", "slot8", "house")).to.equal(false)
			expect(check("LoadBuild", "slot0")).to.equal(false)
		end)

		it("every rule has a sane rate limit and a validator per argument", function()
			for name, rule in Remotes.Rules do
				expect(Remotes.ToServer[name]).to.be.ok()
				expect(rule.capacity >= 1 and rule.capacity <= 12).to.equal(true)
				expect(rule.refill > 0 and rule.refill <= 6).to.equal(true)
				for _, validator in rule.args do
					expect(type(validator)).to.equal("function")
				end
			end
			-- 보상 받기는 버튼 연타로도 서버에 몰리지 않는다
			expect(Remotes.Rules.ClaimLogin.capacity <= 2).to.equal(true)
		end)

		it("server-to-client remotes include Welcome and are never trusted from the client", function()
			expect(Remotes.ToClient.Welcome).to.be.ok()
			expect(Remotes.Rules.Welcome).to.equal(nil)
		end)

		it("rate limiting the claim remote stops a spam loop", function()
			local clock = { t = 0 }
			local guard = RemoteGuard.new({
				now = function()
					return clock.t
				end,
			})
			local calls = 0
			local handler = RemoteGuard.wrap(guard, "ClaimLogin", Remotes.Rules.ClaimLogin, function()
				calls += 1
			end)
			for _ = 1, 50 do
				handler({ UserId = 3 })
			end
			expect(calls).to.equal(Remotes.Rules.ClaimLogin.capacity)
			expect(RemoteGuard.violationCount(guard, { UserId = 3 })).to.equal(50 - calls)
		end)
	end)

	describe("client frame cost (HoverCache)", function()
		local HoverCache = require(Shared.Game.HoverCache)
		it("skips the raycast when nothing moved", function()
			local a = HoverCache.key(100, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 1, 0, 4)
			expect(HoverCache.same(nil, a)).to.equal(false)
			expect(HoverCache.same(a, HoverCache.key(100.2, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 1, 0, 4))).to.equal(
				true
			)
		end)
		it("recomputes when the pointer, camera, piece, rotation, layer or board changes", function()
			local a = HoverCache.key(100, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 1, 0, 4)
			local changes = {
				HoverCache.key(110, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 1, 0, 4),
				HoverCache.key(100, 200, { 1, 2, 4, 0, 0, -1 }, "cube", 1, 0, 4),
				HoverCache.key(100, 200, { 1, 2, 3, 0, 0, -1 }, "bar2", 1, 0, 4),
				HoverCache.key(100, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 2, 0, 4),
				HoverCache.key(100, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 1, 1, 4),
				HoverCache.key(100, 200, { 1, 2, 3, 0, 0, -1 }, "cube", 1, 0, 5),
			}
			for _, b in changes do
				expect(HoverCache.same(a, b)).to.equal(false)
			end
		end)
	end)

	describe("RemoteGuard", function()
		it("rate limits and kicks after repeated abuse", function()
			local clock = { t = 0 }
			local kicked = 0
			local guard = RemoteGuard.new({
				now = function()
					return clock.t
				end,
				onAbuse = function()
					kicked += 1
				end,
				abuseThreshold = 5,
			})
			local calls = 0
			local handler = RemoteGuard.wrap(guard, "Place", Remotes.Rules.Place, function()
				calls += 1
			end)
			local player = { UserId = 7 }
			for _ = 1, 20 do
				handler(player, "cube", 1, 0, 0, 0)
			end
			expect(calls).to.equal(Remotes.Rules.Place.capacity)
			expect(kicked).to.equal(1)
			clock.t += 10
			expect(handler(player, "cube", 1, 0, 0, 0)).to.equal(true)
			expect(handler(player, "cube", 1, 0, 0)).to.equal(false)
		end)
	end)
end
