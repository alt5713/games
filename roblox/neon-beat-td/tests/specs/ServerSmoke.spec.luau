return function()
	-- 서버 서비스 모듈이 require 시점에 오류 없이 로드되는지 (경로 오타·순환 require 검출)
	local function services()
		return {
			Players = Mocks.Players.new(),
			MarketplaceService = Mocks.MarketplaceService.new(),
			DataStoreService = Mocks.DataStoreService.new(),
			RunService = { Heartbeat = Mocks.Signal.new() },
			Workspace = {},
		}
	end
	local globals = {
		Random = {
			new = function()
				return {
					NextNumber = function()
						return 0.5
					end,
				}
			end,
		},
	}

	describe("MapService builds real Instances", function()
		it("creates every part from MapBuilder with valid properties", function()
			local svc = services()
			svc.Workspace = Instance.new("Model")
			local ctx = Loader.new({ services = svc, globals = globals })
			local MapService = ctx:server("Services/MapService")
			local MapBuilder = ctx:shared("Maps/MapBuilder")
			local MapDefs = ctx:shared("Maps/MapDefs")
			for id, def in MapDefs do
				local model = MapService.build(id, Vector3.new(400, 0, 0))
				expect(#model:GetChildren()).to.equal(#MapBuilder.build(def))
				local ground = model:FindFirstChild("Ground")
				expect(ground.CFrame.Position.X).to.near(400 + (def.bounds.minX + def.bounds.maxX) / 2, 1e-3)
			end
		end)
	end)

	describe("MemoryDataStore", function()
		it("falls back only in Studio when DataStore is unavailable", function()
			local ctx = Loader.new({ services = services(), globals = globals })
			local MemoryDataStore = ctx:server("Services/MemoryDataStore")
			local real = Mocks.DataStoreService.new()
			expect(select(2, MemoryDataStore.resolve(real, true))).to.equal(false)
			real.failNext = 1
			local store, fallback = MemoryDataStore.resolve(real, true)
			expect(fallback).to.equal(true)
			local DataService = ctx:server("Services/DataService")
			local ds = DataService.new({ dataStoreService = store, jobId = "studio", now = os.time })
			expect(ds:load(1)).to.be.ok()
			real.failNext = 1
			expect(select(2, MemoryDataStore.resolve(real, false))).to.equal(false) -- 실서버는 대체하지 않음
		end)
	end)

	describe("Server modules load", function()
		for _, name in
			{
				"RemoteService",
				"TeleportStub",
				"LobbyService",
				"MatchService",
				"DataService",
				"MetaService",
				"ReceiptProcessor",
				"MonetizationService",
				"QuestService",
				"MapService",
				"MemoryDataStore",
			}
		do
			it(name, function()
				local ctx = Loader.new({ services = services(), globals = globals })
				local mod = ctx:server("Services/" .. name)
				expect(type(mod)).to.equal("table")
			end)
		end
	end)
end
