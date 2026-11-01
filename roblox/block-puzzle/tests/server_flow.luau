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
local function makePlayer(userId, name, character, joinData)
	return {
		UserId = userId,
		Name = name,
		DisplayName = name,
		Parent = {},
		Character = character,
		GetJoinData = function()
			return joinData or {}
		end,
		kicked = nil,
		Kick = function(self, reason)
			self.kicked = reason
		end,
	}
end

local datastores = {}
local MockDataStore -- 아래에서 로드

local ownedPasses = {}
local marketplace = {
	PromptGamePassPurchaseFinished = signal(),
	prompts = {},
	ownsCalls = 0,
	UserOwnsGamePassAsync = function(self, userId, passId)
		self.ownsCalls += 1
		return ownedPasses[userId .. ":" .. passId] == true
	end,
	PromptProductPurchase = function(self, player, id)
		table.insert(self.prompts, { player = player, id = id })
	end,
	PromptGamePassPurchase = function(self, player, id)
		table.insert(self.prompts, { player = player, id = id })
	end,
}

-- AnalyticsService 기록기(진짜 API 와 같은 이름·인자)
local analyticsLog = {}
local function recorder(method)
	return function(_self, player, ...)
		table.insert(
			analyticsLog,
			{ method = method, userId = player and player.UserId, args = table.pack(...) }
		)
	end
end
local analyticsStub = {}
for _, method in
	{
		"LogOnboardingFunnelStepEvent",
		"LogFunnelStepEvent",
		"LogCustomEvent",
		"LogProgressionStartEvent",
		"LogProgressionCompleteEvent",
		"LogProgressionFailEvent",
	}
do
	analyticsStub[method] = recorder(method)
end
local function analyticsCount(method, userId, first)
	local n = 0
	for _, e in analyticsLog do
		if
			e.method == method
			and (userId == nil or e.userId == userId)
			and (first == nil or e.args[1] == first)
		then
			n += 1
		end
	end
	return n
end

local guidCounter = 0
local stubs = {
	AnalyticsService = analyticsStub,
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
		GetRequestBudgetForRequestType = function()
			return 100
		end,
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
Monetization.passByKey.skin_pack.id = 7001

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
		"RetentionService",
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
	local fails = analyticsCount("LogProgressionFailEvent", 101)
	Net.call(A, "UseSkip")
	assert(analyticsCount("LogProgressionFailEvent", 101) == fails, "skip is not logged as a failure")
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

check("server validates every placement (inventory, overlap, bounds, no board)", function()
	Net.call(A, "StartLevel", "t04_bench")
	local session = PuzzleService.session(A)
	Net.call(A, "Place", "bar4", 1, 0, 0, 0)
	assert(Net.last(A, "Notify") == "err.no_piece", "piece not given in this level")
	Net.call(A, "Place", "cube", 1, 0, 0, 0)
	Net.call(A, "Place", "cube", 1, 0, 0, 0)
	assert(Net.last(A, "Notify") == "err.overlap", "overlap")
	Net.call(A, "Place", "cube", 1, 20, 0, 0)
	assert(Net.last(A, "Notify") == "err.out_of_bounds", "outside the work table")
	Net.call(A, "Place", "cube", 1, 0, -1, 0)
	assert(Net.last(A, "Notify") == "err.out_of_bounds", "below the floor")
	assert(session.board.placedCount == 1 and session.board.inventory.cube == 1, "only one cube placed")
	-- 클라이언트가 남은 조각 수를 속여도 서버 인벤토리로만 판정한다
	Net.call(A, "Place", "cube", 1, 2, 0, 0)
	Net.call(A, "Place", "cube", 1, 1, 0, 0)
	assert(Net.last(A, "Notify") == "err.no_piece", "no third cube")
	Net.call(A, "LeaveBoard")
	Net.call(A, "Place", "cube", 1, 0, 0, 0)
	assert(Net.last(A, "Notify") == "err.no_board", "no board after leaving")
end)

check("reset keeps the hint star cap", function()
	Net.call(A, "StartLevel", "t02_little_tower")
	Net.call(A, "RequestHint")
	local hint = Net.last(A, "Hint")
	assert(hint and hint.kind == "place", "hint")
	Net.call(A, "ResetBoard")
	assert(PuzzleService.session(A).hintsUsed == 1, "hint count survives reset")
	solveCurrent(A)
	local result = Net.last(A, "Result")
	assert(result.levelId == "t02_little_tower" and result.stars == 2 and result.hintCapped, "capped")
	Net.call(A, "LeaveBoard")
	-- 나가기 → 같은 레벨 다시 열기로도 피할 수 없다(완성 전까지)
	Net.call(A, "StartLevel", "t04_bench")
	Net.call(A, "RequestHint")
	Net.call(A, "LeaveBoard")
	Net.call(A, "StartLevel", "t04_bench")
	assert(PuzzleService.session(A).hintsUsed == 1, "hint count survives leave + reopen")
	solveCurrent(A)
	assert(Net.last(A, "Result").stars == 2, "still capped after reopening")
	-- 완성한 뒤 다시 열면 새 판
	Net.call(A, "StartLevel", "t04_bench")
	assert(PuzzleService.session(A).hintsUsed == 0, "fresh after a clear")
	Net.call(A, "LeaveBoard")
end)

check("game pass purchase signal is verified before granting", function()
	local MonetizationService = virtualRequire(Server.Services.MonetizationService)
	MonetizationService.VERIFY_RETRY_DELAYS = { 0.02, 0.02 }
	local calls = marketplace.ownsCalls
	-- 가짜 '구매 완료' 신호(실제로는 안 삼): 몇 번 다시 확인해도 없으면 반영하지 않고 안내만
	marketplace.PromptGamePassPurchaseFinished.fire(A, 7001, true)
	task.wait(0.15)
	assert(
		marketplace.ownsCalls == calls + 3,
		"asked the API 3 times, got " .. (marketplace.ownsCalls - calls)
	)
	assert(MonetizationService.passesFor(A).skin_pack ~= true, "not granted without ownership")
	assert(Net.last(A, "Notify") == "msg.purchase_pending", "pending notice")
	-- 진짜 구매인데 보유 확인이 한 번 늦게 반영되는 경우
	local lagCalls = marketplace.ownsCalls
	marketplace.PromptGamePassPurchaseFinished.fire(A, 7001, true)
	ownedPasses["101:7001"] = true
	task.wait(0.15)
	assert(marketplace.ownsCalls == lagCalls + 2, "retried once after a lagging 'not owned'")
	assert(MonetizationService.passesFor(A).skin_pack == true, "granted after verification")
	assert(Net.last(A, "Notify") == "msg.purchase_thanks")
	-- 모르는 패스 id 는 무시
	marketplace.PromptGamePassPurchaseFinished.fire(A, 123456, true)
end)

check("concurrent receipts with a slow DataStore grant once per PurchaseId", function()
	local store = datastores[DataService.STORE_NAME]
	local before = DataService.get(A).hints.tokens
	store.delay = 0.05
	local results = {}
	for i, id in { "C-1", "C-1", "C-2" } do
		task.spawn(function()
			results[i] = marketplace.ProcessReceipt({ PurchaseId = id, PlayerId = 101, ProductId = 9001 })
		end)
	end
	task.wait(0.3)
	store.delay = nil
	local Decision = roblox.Enum.ProductPurchaseDecision
	assert(results[1] == Decision.PurchaseGranted, "first granted")
	assert(results[2] == Decision.NotProcessedYet, "duplicate in flight deferred")
	assert(results[3] == Decision.PurchaseGranted, "other purchase granted")
	assert(
		DataService.get(A).hints.tokens == before + 6,
		"two packs, got " .. DataService.get(A).hints.tokens
	)
	-- Roblox 가 미룬 영수증을 다시 부르면 중복 없이 확인만 한다
	assert(
		marketplace.ProcessReceipt({ PurchaseId = "C-1", PlayerId = 101, ProductId = 9001 })
			== Decision.PurchaseGranted
	)
	assert(DataService.get(A).hints.tokens == before + 6)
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

check("reconnect restores the board in progress (pieces, moves, hint cap)", function()
	Net.call(C, "StartLevel", "t01_first_piece")
	Net.call(C, "Place", "bar2", 1, 0, 0, 0)
	task.wait()
	Net.call(C, "StartLevel", "t02_little_tower")
	Net.call(C, "RequestHint")
	local p = Net.last(C, "Hint").placement
	Net.call(C, "Place", p.piece, p.rot, p.x, p.y, p.z)
	-- 접속 끊김(나가기 버튼이 아님)
	C.Parent = nil
	table.remove(players, table.find(players, C))
	playerRemoving.fire(C)
	task.wait()
	local record = datastores[DataService.STORE_NAME].data.player_103
	assert(record.meta.lock == nil, "released")
	assert(record.data.resume.levelId == "t02_little_tower", "resume saved")
	assert(#record.data.resume.items == 1 and record.data.resume.hintsUsed == 1, "pieces and hints saved")

	local character = {
		FindFirstChild = function()
			return nil
		end,
		FindFirstChildOfClass = function()
			return nil
		end,
	}
	local C2 = makePlayer(103, "Chan", character)
	table.insert(players, C2)
	playerAdded.fire(C2)
	task.wait(0.1)
	local session = PuzzleService.session(C2)
	assert(session and session.level.id == "t02_little_tower", "board reopened")
	assert(session.board.placedCount == 1 and session.hintsUsed == 1, "pieces and hints restored")
	assert(session.board.moves >= 1, "moves restored")
	assert(Net.count(C2, "Notify", "msg.resumed") == 1, "resume notice")
	solveCurrent(C2)
	local result = Net.last(C2, "Result")
	assert(result and result.stars == 2 and result.hintCapped, "hint cap carried over")
	assert(DataService.get(C2).resume.levelId == "", "resume cleared after clearing the level")
	Net.call(C2, "LeaveBoard")
end)

check("pressing leave forgets the board in progress", function()
	local C2 = players[#players]
	Net.call(C2, "StartLevel", "t03_stepping_stones")
	Net.call(C2, "Place", "cube", 1, 0, 0, 0)
	assert(DataService.get(C2).resume.levelId == "t03_stepping_stones")
	Net.call(C2, "LeaveBoard")
	assert(DataService.get(C2).resume.levelId == "", "cleared")
end)

check("tutorial: place -> clear -> rotated place, reward once, funnel steps once", function()
	local D = makePlayer(104, "Dami")
	table.insert(players, D)
	playerAdded.fire(D)
	task.wait()
	local profile = DataService.get(D)
	assert(profile.tutorial.step == 0 and not profile.tutorial.done, "fresh tutorial")
	assert(profile.stats.sessions == 1, "session counted")
	assert(analyticsCount("LogOnboardingFunnelStepEvent", 104, 1) == 1, "joined step")
	assert(analyticsCount("LogCustomEvent", 104, "NewUserSession") == 1, "new user session event")
	local tokens = profile.hints.tokens
	Net.call(D, "StartLevel", "t01_first_piece")
	Net.call(D, "Place", "bar2", 1, 0, 0, 0) -- 1 놓기 + 2 완성
	task.wait()
	assert(profile.tutorial.step == 2, "two steps, got " .. profile.tutorial.step)
	Net.call(D, "StartLevel", "t02_little_tower")
	Net.call(D, "Place", "cube", 1, 0, 0, 0) -- 회전 안 함 → 3단계 아님
	assert(profile.tutorial.step == 2, "unrotated place does not finish step 3")
	Net.call(D, "Place", "cube", 5, 0, 1, 0) -- 돌린 조각
	task.wait()
	assert(profile.tutorial.done and profile.tutorial.step == 3, "tutorial done")
	assert(profile.hints.tokens == tokens + Tuning.TUTORIAL_REWARD_HINTS, "reward")
	assert(Net.count(D, "Notify", "tut.done") == 1, "done notice once")
	-- 다시 해도 보상·퍼널이 늘지 않는다
	Net.call(D, "StartLevel", "t01_first_piece")
	Net.call(D, "Place", "bar2", 1, 0, 0, 0)
	task.wait()
	assert(profile.hints.tokens == tokens + Tuning.TUTORIAL_REWARD_HINTS, "no second reward")
	for step = 1, 4 do
		assert(
			analyticsCount("LogOnboardingFunnelStepEvent", 104, step) == 1,
			"onboarding step " .. step .. " once"
		)
	end
	assert(analyticsCount("LogProgressionStartEvent", 104, "Campaign") >= 2, "progression start")
	assert(analyticsCount("LogProgressionCompleteEvent", 104, "Campaign") >= 2, "progression complete")
	local state = (function()
		local StateService = virtualRequire(Server.Services.StateService)
		StateService.syncNow(D)
		return Net.last(D, "StateSync")
	end)()
	assert(state.tutorial.done == true and state.tutorial.text == nil, "snapshot tutorial")
end)

check("session metrics: 10 minutes today logged once, session length on leave", function()
	local D = players[#players]
	local RetentionService = virtualRequire(Server.Services.RetentionService)
	local profile = DataService.get(D)
	profile.stats.todaySeconds = 595 -- 오늘 9분 55초 플레이한 것으로
	task.wait(0.01)
	RetentionService.tick(D)
	-- 실제 시간 몇 ms 로는 10분을 넘지 않는다 → 직접 5초 더한다
	local Retention = virtualRequire(Shared.Game.Retention)
	local before = profile.stats.tenMinuteDays
	local result = Retention.addPlayTime(profile, os.time(), 6)
	assert(result.reachedTenMinutesToday and profile.stats.tenMinuteDays == before + 1, "10 min reached")
	assert(not Retention.addPlayTime(profile, os.time(), 60).reachedTenMinutesToday, "only once a day")
	D.Parent = nil
	table.remove(players, table.find(players, D))
	playerRemoving.fire(D)
	task.wait()
	assert(analyticsCount("LogCustomEvent", 104, "SessionLengthSeconds") == 1, "session length")
	local saved = datastores[DataService.STORE_NAME].data.player_104.data
	assert(saved.stats.sessions == 1 and saved.stats.tenMinuteDays >= 1, "stats saved")
end)

check("daily puzzle funnel: opened -> first piece -> cleared", function()
	local E = makePlayer(105, "Eun")
	table.insert(players, E)
	playerAdded.fire(E)
	task.wait()
	Net.call(E, "StartDaily")
	solveCurrent(E)
	assert(analyticsCount("LogFunnelStepEvent", 105, "DailyPuzzle") == 3, "three daily steps")
	Net.call(E, "LeaveBoard")
	Net.call(E, "StartDaily")
	assert(analyticsCount("LogFunnelStepEvent", 105, "DailyPuzzle") == 3, "same day not logged again")
	Net.call(E, "LeaveBoard")
end)

check("invite bonus is cosmetic only: new friend and inviter get the friend skin", function()
	local E = players[#players]
	local inviterProfile = DataService.get(E)
	local tokens, stars, skips = inviterProfile.hints.tokens, inviterProfile.levels, inviterProfile.skipTokens
	assert(not inviterProfile.invite.rewarded)
	Net.call(E, "SetSkin", "friend")
	assert(Net.last(E, "Notify") == "err.need_invite", "locked before invite")
	local F = makePlayer(106, "Fern", nil, { ReferredByPlayerId = 105 })
	table.insert(players, F)
	playerAdded.fire(F)
	task.wait()
	local friendProfile = DataService.get(F)
	assert(friendProfile.invite.rewarded and friendProfile.invite.referredBy == 105, "joiner rewarded")
	assert(inviterProfile.invite.rewarded and inviterProfile.invite.referrals == 1, "inviter credited")
	assert(Net.count(E, "Notify", "msg.invite_reward") == 1, "inviter notified")
	-- 외형만: 힌트·별·스킵은 그대로
	assert(
		inviterProfile.hints.tokens == tokens
			and inviterProfile.levels == stars
			and inviterProfile.skipTokens == skips
	)
	Net.call(E, "SetSkin", "friend")
	assert(inviterProfile.skin == "friend", "friend skin usable")
	-- 같은 친구가 다시 들어와도 한 번만 센다, 기존 유저는 초대 보상 없음
	local RetentionService = virtualRequire(Server.Services.RetentionService)
	RetentionService.credit(E, 106)
	assert(inviterProfile.invite.referrals == 1, "same friend counted once")
	local G = makePlayer(101, "Alice", nil, { ReferredByPlayerId = 105 }) -- 이미 플레이한 적 있는 유저
	table.insert(players, G)
	playerAdded.fire(G)
	task.wait()
	assert(DataService.get(G).invite.referredBy == 0, "returning user gets no referral")
end)

check("invite credit waits in a queue when the inviter is offline", function()
	local H = makePlayer(107, "Hana", nil, { ReferredByPlayerId = 108 })
	table.insert(players, H)
	playerAdded.fire(H)
	task.wait()
	assert(DataService.get(H).invite.rewarded, "joiner rewarded right away")
	local queue = datastores["StackWorkshopInvites_v1"]
	assert(
		queue and queue.data.inviter_108 and queue.data.inviter_108[1] == 107,
		"queued for the offline inviter"
	)
	local I = makePlayer(108, "Ivy")
	table.insert(players, I)
	playerAdded.fire(I)
	task.wait()
	local profile = DataService.get(I)
	assert(profile.invite.rewarded and profile.invite.referrals == 1, "credit claimed on next join")
	assert(#queue.data.inviter_108 == 0, "queue emptied")
end)

check("analytics failures never break the game", function()
	local RetentionService = virtualRequire(Server.Services.RetentionService)
	local a = RetentionService.analytics()
	local saved = analyticsStub.LogCustomEvent
	analyticsStub.LogCustomEvent = function()
		error("analytics down")
	end
	local Analytics = virtualRequire(Server.Engine.Analytics)
	assert(Analytics.custom(a, players[1], "Test", 1) == false, "returns false")
	assert(a.failed >= 1, "failure counted")
	analyticsStub.LogCustomEvent = saved
end)

check("free daily skip: waits on the board first, then works once a day without tokens", function()
	local A = makePlayer(109, "Iseul")
	table.insert(players, A)
	playerAdded.fire(A)
	task.wait()
	local profile = DataService.get(A)
	for n = 1, 3 do
		profile.levels[Levels.list[n].id] =
			{ stars = 1, bestTime = 1, bestMoves = 1, bestPieces = 1, clears = 1, skipped = false }
	end
	profile.skipTokens = 0
	Net.call(A, "StartLevel", "t04_bench")
	Net.call(A, "UseSkip")
	local note = Net.last(A, "Notify")
	assert(note == "err.skip_wait", "must try a while first: " .. tostring(note))
	assert(not profile.levels.t04_bench or not profile.levels.t04_bench.skipped, "not skipped yet")
	local session = PuzzleService.session(A)
	session.startedAt -= Tuning.FREE_SKIP_MIN_SECONDS + 1 -- 서버 시계로 2분 넘게 해 본 것처럼
	Net.call(A, "UseSkip")
	assert(profile.levels.t04_bench.skipped == true and profile.skipTokens == 0, "free skip used")
	Net.call(A, "StartLevel", "t05_tiny_house")
	Net.clock += 10 -- 건너뛰기 레이트 리밋(초당 0.2)이 다시 차도록
	PuzzleService.session(A).startedAt -= Tuning.FREE_SKIP_MIN_SECONDS + 1
	Net.call(A, "UseSkip")
	local last = Net.last(A, "Notify")
	assert(last == "err.no_skip", "only one free skip a day: " .. tostring(last))
	Net.call(A, "LeaveBoard")
end)

check("rewards: check-in and quest claims go through the server, welcome back after days away", function()
	local J = makePlayer(110, "Jun")
	table.insert(players, J)
	playerAdded.fire(J)
	task.wait()
	local profile = DataService.get(J)
	local tokens = profile.hints.tokens
	Net.call(J, "ClaimLogin")
	assert(profile.login.days == 1 and profile.hints.tokens > tokens, "check-in reward")
	Net.clock += 10
	Net.call(J, "ClaimLogin")
	assert(profile.login.days == 1 and Net.last(J, "Notify") == "err.claim_already", "once a day")
	Net.clock += 10
	Net.call(J, "ClaimQuest", 1)
	assert(Net.last(J, "Notify") == "err.claim_not_done", "quest not done yet")
	local DailyQuests = virtualRequire(Shared.Game.DailyQuests)
	local first = DailyQuests.byKey[profile.quests.keys[1]]
	Net.call(J, "StartLevel", "t01_first_piece")
	profile.quests.progress[1] = first.target - 1
	Net.call(J, "Place", "bar2", 1, 0, 0, 0) -- 놓기(+ 회전 없음) → 첫 퀘스트(놓기 계열) 완료
	task.wait()
	if first.event == "place" then
		assert(profile.quests.progress[1] == first.target, "quest progressed by a real placement")
		local before = profile.hints.tokens
		Net.clock += 10
		Net.call(J, "ClaimQuest", 1)
		assert(profile.hints.tokens == before + 1 and profile.quests.claimed[1], "quest reward")
	end
	assert(Net.call(J, "ClaimQuest", 7) == false, "out of range index rejected by the guard")
	Net.call(J, "LeaveBoard")
	-- 다시 들어오기: 마지막 접속을 5일 전으로 돌린다
	profile.stats.lastDay -= 5
	playerRemoving.fire(J)
	task.wait()
	playerAdded.fire(J)
	task.wait()
	assert(Net.last(J, "Welcome") ~= nil, "welcome back panel")
end)

check("Premium members get the aurora skin and one more save slot (cosmetic/comfort only)", function()
	local K = makePlayer(111, "Kai")
	K.MembershipType = roblox.Enum.MembershipType.Premium
	table.insert(players, K)
	playerAdded.fire(K)
	task.wait()
	local MonetizationService = virtualRequire(Server.Services.MonetizationService)
	assert(MonetizationService.passesFor(K).premium == true, "premium detected")
	local J = players[#players - 1] -- 앞 검사에서 다시 들어온 일반 회원(Jun)
	assert(J.UserId == 110 and MonetizationService.passesFor(J).premium == nil, "others are not")
	Net.call(K, "SetSkin", "aurora")
	assert(DataService.get(K).skin == "aurora", "premium skin")
	Net.clock += 10
	Net.call(J, "SetSkin", "aurora")
	assert(Net.last(J, "Notify") == "err.need_premium", "non-members can't use it")
	Net.call(K, "PromptPurchase", "hint_pack_10")
	assert(Net.last(K, "Notify") ~= "msg.purchase_thanks", "disabled product never prompts")
end)

print(("FLOW OK: %d checks"):format(checks))
process.exit(0)
