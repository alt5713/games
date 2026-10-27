return function()
	local ctx = Loader.new()
	local PlaceConfig = ctx:shared("Places/PlaceConfig")

	describe("PlaceConfig.getRole", function()
		it("unknown/zero place id runs combined (Studio)", function()
			expect(PlaceConfig.getRole(0)).to.equal("combined")
			expect(PlaceConfig.getRole(123, { lobby = 0, match = 0 })).to.equal("combined")
		end)
		it("detects lobby and match places", function()
			local ids = { lobby = 111, match = 222 }
			expect(PlaceConfig.getRole(111, ids)).to.equal("lobby")
			expect(PlaceConfig.getRole(222, ids)).to.equal("match")
			expect(PlaceConfig.getRole(333, ids)).to.equal("combined")
		end)
		it("canTeleport only when both ids set", function()
			expect(PlaceConfig.canTeleport({ lobby = 1, match = 0 })).to.equal(false)
			expect(PlaceConfig.canTeleport({ lobby = 1, match = 2 })).to.equal(true)
			expect(PlaceConfig.canTeleport()).to.equal(false) -- 플레이스홀더 0
		end)
	end)
end
