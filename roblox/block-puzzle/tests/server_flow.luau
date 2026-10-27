--!nonstrict
--[[
	서버 통합 테스트: 진짜 서버 서비스(Main.server.luau 와 같은 순서)를 띄우고, 가짜 플레이어 두 명이
	원격 요청을 보내는 것처럼 핸들러를 불러 전체 흐름을 확인한다.
	  캠페인 완성·별점·잠금 → 힌트(별 최대 2개) → 영수증 중복 방지 → 스킵 → 자유 모드 저장·전시·좋아요
	  → 친구 대결 → 주간 대결 리더보드 → 오늘의 퍼즐 → 잘못된 인자 거부 → 퇴장 시 저장·잠금 해제
	DataStore 는 MockDataStore, 원격은 tests/lib/FakeNetService(진짜 RemoteGuard 사용)로 바꾼다.
	사용: lune run tests/server_flow.luau
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local VirtualGame = require("./lib/VirtualGame")

local real = roblox.Instance.new("DataModel")
local realWorkspace = real:GetService("Workspace")

local function signal()
	local callbacks = {}
	return {
		callbacks = callbacks,
		Connect = function(_self, fn)
			table.insert(callbacks, fn)
			return { Disconnect = function() end }
		end,
		fire = function(...)
			for _, fn in callbacks do
				fn(...)
			end
		end,
	}
end

roblox.implementProperty("ProximityPrompt", "Triggered", function()
	return signal()
end)
roblox.implementMethod("Model", "GetExtentsSize", function()
	return roblox.Vector3.new(10, 10, 10)
end)
roblox.implementMethod("Model", "ScaleTo", function() end)
roblox.implementMethod("Model", "GetPivot", function()
	return roblox.CFrame.new()
end)
roblox.implementMethod("Model", "PivotTo", function() end)

local playerAdded, playerRemoving = signal(), signal()
local players = {}
local function makePlayer(userId, name)
	return {
		UserId = userId,
		Name = name,
		DisplayName = name,
		Parent = {},
		Character = nil,
		kicked = nil,
		Kick = function(self, reason)
			self.kicked = reason
		end,
	}
end

local datastores = {}
local MockDataStore -- 아래에서 로드

local marketplace = {
	PromptGamePassPurchaseFinished = signal(),
	prompts = {},
	UserOwnsGamePassAsync = function()
		return false
	end,
	PromptProductPurchase = function(self, player, id)
		table.insert(self.prompts, { player = player, id = id })
	end,
	PromptGamePassPurchase = function(self, player, id)
		table.insert(self.prompts, { player = player, id = id })
	end,
}

local guidCounter = 0
local stubs = {
	Players = {
		PlayerAdded = playerAdded,
		PlayerRemoving = playerRemoving,
		GetPlayers = function()
			return table.clone(players)
		end,
		GetPlayerByUserId = function(_self, id)
			for _, p in players do
				if p.UserId == id then
					return p
				end
			end
			return nil
		end,
		GetNameFromUserIdAsync = function(_self, id)
			return "user" .. id
		end,
	},
	RunService = {
		Heartbeat = signal(),
		IsStudio = function()
			return true
		end,
	},
	MarketplaceService = marketplace,
	DataStoreService = {
		GetDataStore = function(_self, name)
			datastores[name] = datastores[name] or MockDataStore.new()
			return datastores[name]
		end,
		GetOrderedDataStore = function(_self, name)
			datastores[name] = datastores[name] or MockDataStore.new()
			return datastores[name]
		end,
	},
	HttpService = {
		GenerateGUID = function()
			guidCounter += 1
			return "guid-" .. guidCounter
		end,
	},
	Lighting = real:GetService("Lighting"),
}

local virtualGame, virtualRequire
local bindToClose = {}
local gameProxy = {
	JobId = "job-1",
	GetService = function(_self, name)
		if name == "Workspace" then
			return realWorkspace
		elseif stubs[name] then
			return stubs[name]
		end
		return virtualGame:GetService(name)
	end,
	BindToClose = function(_self, fn)
		table.insert(bindToClose, fn)
	end,
}

virtualGame, virtualRequire = VirtualGame.create(process.cwd, "test.project.json", {
	game = gameProxy,
	workspace = realWorkspace,
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
	task = task,
	warn = function(...)
		print("[warn]", ...)
	end,
})

local Server = virtualGame:GetService("ServerScriptService").Server
local Shared = virtualGame:GetService("ReplicatedStorage").Shared
local Tests = virtualGame:GetService("ServerStorage").Tests
MockDataStore = virtualRequire(Tests.mocks.MockDataStore)

-- 원격 대체 + 테스트용 상품 id(예시)
rawset(Server.Services.NetService, "_filePath", process.cwd .. "/tests/lib/FakeNetService.luau")
local Monetization = virtualRequire(Shared.Game.Config.Monetization)
Monetization.productByKey.hint_pack_3.id = 9001
Monetization.productByKey.skip_token.id = 9002

local Levels = virtualRequire(Shared.Levels)
local Solver = virtualRequire(Shared.Puzzle.Solver)
local Tuning = virtualRequire(Shared.Game.Config.Tuning)

local checks = 0
local function check(name, fn)
	local ok, err = pcall(fn)
	checks += 1
	if not ok then
		print("FLOW FAIL " .. name .. ": " .. tostring(err))
		process.exit(1)
	end
	print("ok  " .. name)
end

local order = {}
for _, name in
	{
		"NetService",
		"WorldService",
		"DataService",
		"MonetizationService",
		"PuzzleService",
		"SandboxService",
		"VersusService",
		"LeaderboardService",
		"StateService",
	}
do
	table.insert(order, virtualRequire(Server.Services[name]))
end
for _, s in order do
	if s.init then
		s.init()
	end
end
for _, s in order do
	if s.start then
		s.start()
	end
end

local Net = virtualRequire(Server.Services.NetService)
local DataService = virtualRequire(Server.Services.DataService)
local PuzzleService = virtualRequire(Server.Services.PuzzleService)

local A = makePlayer(101, "Alice")
local B = makePlayer(102, "Bora")
local C = makePlayer(103, "Chan")
for _, p in { A, B, C } do
	table.insert(players, p)
	playerAdded.fire(p)
end
task.wait(0.05)

local function solveCurrent(player)
	local session = PuzzleService.session(player)
	local level = session.level
	local result = Solver.solve(Levels.target(level), level.pieces, { minimize = true })
	for _, p in result.placements do
		Net.call(player, "Place", p.piece, p.rot, p.x, p.y, p.z)
	end
	task.wait()
end

check("profiles load with a session lock", function()
	assert(DataService.get(A) and DataService.get(B), "profiles")
	local store = datastores[DataService.STORE_NAME]
	assert(store.data.player_101.meta.lock ~= nil, "lock")
	assert(A.kicked == nil)
end)

check("campaign: solve level 1 for 3 stars, level 3 stays locked", function()
	Net.call(A, "StartLevel", "t01_first_piece")
	local board = Net.last(A, "BoardSync")
	assert(board and board.mode == "campaign" and board.levelId == "t01_first_piece", "board sync")
	Net.call(A, "Place", "bar2", 1, 0, 0, 0)
	task.wait()
	local result = Net.last(A, "Result")
	assert(result and result.stars == 3, "3 stars, got " .. tostring(result and result.stars))
	assert(DataService.get(A).levels.t01_first_piece.stars == 3)
	-- 완성 후에는 더 놓을 수 없다
	local before = #Net.sent
	Net.call(A, "Place", "bar2", 1, 0, 1, 0)
	assert(Net.last(A, "BoardSync").placements[2] == nil)
	assert(#Net.sent == before, "no messages after finish")
	Net.call(A, "StartLevel", "t03_stepping_stones")
	assert(Net.last(A, "Notify") == "err.locked", "locked notice")
end)

check("hints: free hint used, stars capped at 2", function()
	Net.call(A, "StartLevel", "t02_little_tower")
	local free = DataService.get(A).hints.freeUsed
	for _ = 1, 3 do
		local session = PuzzleService.session(A)
		if session.finished then
			break
		end
		Net.call(A, "RequestHint")
		local hint = Net.last(A, "Hint")
		assert(hint and hint.kind == "place", "hint")
		local p = hint.placement
		Net.call(A, "Place", p.piece, p.rot, p.x, p.y, p.z)
		task.wait()
	end
	local result = Net.last(A, "Result")
	assert(result.levelId == "t02_little_tower" and result.stars == 2 and result.hintCapped, "hint cap")
	assert(DataService.get(A).hints.freeUsed > free, "free hint consumed")
end)

check("receipt: hint pack granted once per PurchaseId", function()
	local receipt = { PurchaseId = "R-1", PlayerId = 101, ProductId = 9001 }
	local first = marketplace.ProcessReceipt(receipt)
	local second = marketplace.ProcessReceipt(receipt)
	assert(first == roblox.Enum.ProductPurchaseDecision.PurchaseGranted, "granted")
	assert(second == roblox.Enum.ProductPurchaseDecision.PurchaseGranted, "granted again (already recorded)")
	assert(DataService.get(A).hints.tokens == 3, "tokens " .. DataService.get(A).hints.tokens)
	local offline = marketplace.ProcessReceipt({ PurchaseId = "R-2", PlayerId = 999, ProductId = 9001 })
	assert(offline == roblox.Enum.ProductPurchaseDecision.NotProcessedYet)
	-- 구매 창: id 가 있는 상품만 열린다
	Net.call(A, "PromptPurchase", "skip_token")
	assert(#marketplace.prompts == 1)
	Net.call(A, "PromptPurchase", "hint_unlimited")
	assert(Net.last(A, "Notify") == "shop.not_ready")
end)

check("skip token opens the next level with 0 stars", function()
	marketplace.ProcessReceipt({ PurchaseId = "S-1", PlayerId = 101, ProductId = 9002 })
	Net.call(A, "StartLevel", "t03_stepping_stones")
	Net.call(A, "UseSkip")
	local profile = DataService.get(A)
	assert(profile.levels.t03_stepping_stones.skipped == true and profile.skipTokens == 0)
	assert(PuzzleService.session(A) == nil, "left board")
	Net.call(A, "StartLevel", "t04_bench")
	assert(PuzzleService.session(A).level.id == "t04_bench", "level 4 open")
	Net.call(A, "LeaveBoard")
end)

check("sandbox: save, publish to showcase, receive a like", function()
	Net.call(A, "OpenSandbox")
	local board = Net.last(A, "BoardSync")
	assert(board.mode == "sandbox" and board.unlimited, "sandbox board")
	Net.call(A, "Place", "roof2", 1, 0, 0, 0) -- 아직 못 얻은 조각
	assert(Net.last(A, "Notify") == "err.locked_piece")
	Net.call(A, "Place", "cube", 1, 0, 0, 0)
	Net.call(A, "Place", "bar2", 1, 0, 1, 0)
	Net.call(A, "SaveBuild", "slot1", "house")
	Net.call(A, "PublishBuild", "slot1")
	local list = Net.last(nil, "Showcase")
	assert(list and #list == 1 and list[1].userId == 101 and list[1].pieces == 2, "showcase list")
	Net.call(B, "LikeBuild", 101)
	Net.call(B, "LikeBuild", 101)
	assert(DataService.get(A).likes.received == 1, "one like per day")
	Net.call(A, "LikeBuild", 101)
	assert(Net.last(A, "Notify") == "err.like_self")
	-- 신고 1건으로는 숨기지 않는다(서로 다른 2명 필요)
	Net.call(B, "ReportBuild", 101)
	Net.call(B, "ReportBuild", 101)
	assert(Net.last(B, "Notify") == "msg.reported")
	assert(#Net.last(nil, "Showcase") == 1, "still shown after one reporter")
	Net.call(C, "ReportBuild", 101)
	assert(#Net.last(nil, "Showcase") == 0, "hidden after two different reporters")
	Net.call(A, "LeaveBoard")
end)

check("versus: same level, countdown, first finisher wins", function()
	Net.call(A, "VersusInvite", 102, "t01_first_piece")
	local invite = Net.last(B, "VersusInvited")
	assert(invite and invite.fromUserId == 101, "invite")
	Net.call(B, "VersusRespond", 101, true)
	assert(PuzzleService.session(A).mode == "versus" and PuzzleService.session(B).mode == "versus")
	assert(PuzzleService.session(A).locked, "locked during countdown")
	Net.call(A, "RequestHint")
	task.wait(Tuning.VERSUS_COUNTDOWN + 0.6)
	assert(not PuzzleService.session(A).locked, "unlocked after countdown")
	Net.call(A, "RequestHint")
	assert(Net.last(A, "Notify") == "err.hint_disabled", "no hints in versus")
	Net.call(A, "Place", "bar2", 1, 0, 0, 0)
	task.wait(0.1)
	Net.call(B, "LeaveBoard")
	task.wait(0.4)
	local state = Net.last(A, "VersusState")
	assert(state.state == "done" and state.winner == 101, "winner " .. tostring(state.winner))
	assert(DataService.get(A).versus.wins == 1 and DataService.get(A).versus.played == 1)
	Net.call(A, "LeaveBoard")
end)

check("weekly: scripted instant solve is not ranked", function()
	Net.call(B, "StartWeekly")
	solveCurrent(B)
	local result = Net.last(B, "Result")
	assert(result and result.mode == "weekly" and result.weeklyRejected, "rejected")
	assert(DataService.get(B).weekly.bestTime == 0, "no record")
end)

check("weekly: no hints, record goes to the leaderboard", function()
	Net.call(B, "StartWeekly")
	Net.call(B, "RequestHint")
	assert(Net.last(B, "Notify") == "err.hint_disabled")
	PuzzleService.session(B).startedAt -= 60 -- 사람이 푼 것처럼 60초 전에 시작한 것으로
	solveCurrent(B)
	local result = Net.last(B, "Result")
	assert(result and result.mode == "weekly" and result.weeklyImproved, "weekly result")
	task.wait(2.3)
	local board = Net.last(nil, "Leaderboard")
	assert(board and #board.rows == 1 and board.rows[1].name == "Bora", "leaderboard row")
	Net.call(B, "LeaveBoard")
end)

check("daily: first clear gives streak and a hint token", function()
	local tokens = DataService.get(B).hints.tokens
	Net.call(B, "StartDaily")
	solveCurrent(B)
	assert(DataService.get(B).daily.streak == 1, "streak")
	assert(DataService.get(B).hints.tokens == tokens + Tuning.DAILY_REWARD_HINTS)
	Net.call(B, "LeaveBoard")
end)

check("invalid remote arguments are rejected", function()
	Net.call(A, "StartLevel", "t01_first_piece")
	local session = PuzzleService.session(A)
	assert(Net.call(A, "Place", "bar2", 99, 0, 0, 0) == false)
	assert(Net.call(A, "Place", "bar2", 1, 0.5, 0, 0) == false)
	assert(Net.call(A, "Place", "hack", 1, 0, 0, 0) == false)
	assert(Net.call(A, "StartLevel", "nope") == false)
	assert(Net.call(A, "LikeBuild", "101") == false)
	assert(session.board.placedCount == 0)
	Net.call(A, "LeaveBoard")
end)

check("state sync carries progress", function()
	task.wait(Tuning.SYNC_THROTTLE + 0.1)
	local state = Net.last(A, "StateSync")
	assert(state and state.levels.t01_first_piece.stars == 3, "state")
	assert(state.receipts == nil)
end)

check("leaving saves and releases the lock", function()
	playerRemoving.fire(A)
	task.wait()
	local store = datastores[DataService.STORE_NAME]
	local record = store.data.player_101
	assert(record.meta.lock == nil, "lock released")
	assert(record.data.levels.t01_first_piece.stars == 3, "saved progress")
	assert(table.find(record.data.receipts, "R-1"), "receipt id saved with the grant")
end)

print(("FLOW OK: %d checks"):format(checks))
process.exit(0)
