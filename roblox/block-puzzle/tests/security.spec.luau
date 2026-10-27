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
