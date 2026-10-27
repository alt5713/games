return function()
	local ctx = Loader.new()
	local MatchFactory = ctx:shared("Match/MatchFactory")
	local MapDefs = ctx:shared("Maps/MapDefs")

	describe("MatchFactory", function()
		it("builds an area for every map and caches it", function()
			for id in MapDefs do
				local a = MatchFactory.area(id)
				expect(a.path.length > 0).to.equal(true)
				expect(MatchFactory.area(id)).to.equal(a)
			end
		end)
		it("creates a playable match", function()
			local m = MatchFactory.create("neon_avenue", "normal", {
				{ userId = 1, loadout = { { defId = "kick_drummer", evolved = false } } },
			})
			expect(m.sim.lives).to.equal(100)
			expect(m.players[1].volts).to.equal(600)
		end)
		it("rejects unknown maps", function()
			expect(function()
				MatchFactory.area("nowhere")
			end).to.throw("unknown map")
		end)
	end)
end
