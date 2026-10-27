--!strict
--[[
	퍼즐·자유 모드 판 진행(서버 권한).
	  - 클라이언트는 "이 조각을 이 회전·위치에 놓아 줘"만 보낸다. 겹침·범위·남은 조각·완성·별점은 서버가 판정한다.
	  - 시간은 서버 시계로 잰다(클라이언트가 보낸 시간은 믿지 않음).
	  - 모드: campaign(레벨) · daily(오늘의 퍼즐) · weekly(주간 대결) · versus(친구 대결) · sandbox(자유 모드)
	  - 힌트: campaign·daily 에서만. 쓰면 그 판 별 최대 2개(Stars).
	  - 스킵: campaign 에서만, 스킵 토큰 1개.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local BoardRenderer = require(script.Parent.BoardRenderer)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local WorldService = require(script.Parent.WorldService)

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Levels)
local Board = require(Shared.Puzzle.Board)
local Hint = require(Shared.Puzzle.Hint)
local Solver = require(Shared.Puzzle.Solver)
local Stars = require(Shared.Puzzle.Stars)
local Progress = require(Shared.Game.Progress)
local Sandbox = require(Shared.Game.Sandbox)
local Visual = require(Shared.Game.Visual)

local PuzzleService = {}

export type Session = {
	mode: string,
	level: Levels.Level?,
	board: Board.Board,
	origin: Vector3,
	render: BoardRenderer.Handle,
	startedAt: number,
	hintsUsed: number,
	finished: boolean,
	locked: boolean,
	matchId: number?,
}

local sessions: { [Player]: Session } = {}
local solutionCache: { [string]: { Solver.Placement } } = {}

local HINT_MODES = { campaign = true, daily = true }

local function referenceSolution(level: Levels.Level): { Solver.Placement }?
	local cached = solutionCache[level.id]
	if cached == nil then
		local result =
			Solver.solve(Levels.target(level), level.pieces, { minimize = true, maxNodes = 500000 })
		if not result.solved then
			return nil
		end
		cached = result.placements
		solutionCache[level.id] = cached
	end
	return cached
end

local function skinOf(player: Player): string
	local profile = DataService.get(player)
	if profile == nil then
		return "basic"
	end
	return Progress.skinFor(profile, MonetizationService.passesFor(player))
end

local function elapsed(session: Session): number
	if session.locked then
		return 0
	end
	return os.clock() - session.startedAt
end

local function payload(session: Session): { [string]: any }
	local board = session.board
	local placements = {}
	for _, id in board.order do
		local p = board.placements[id]
		table.insert(placements, {
			id = id,
			piece = p.piece,
			rot = p.rot,
			x = p.x,
			y = p.y,
			z = p.z,
			wrong = board.target ~= nil and not Board.fitsTarget(board, p),
		})
	end
	local level = session.level
	return {
		mode = session.mode,
		levelId = if level then level.id else nil,
		origin = session.origin,
		bounds = board.bounds,
		inventory = table.clone(board.inventory),
		unlimited = board.unlimited,
		allowed = board.allowed,
		maxPieces = board.maxPieces,
		placements = placements,
		moves = board.moves,
		elapsed = elapsed(session),
		filled = Board.filledCount(board),
		total = if board.target then board.target.count else 0,
		finished = session.finished,
		locked = session.locked,
		hintsAllowed = HINT_MODES[session.mode] == true,
		skipAllowed = session.mode == "campaign",
		hintsUsed = session.hintsUsed,
	}
end

function PuzzleService.sync(player: Player)
	local session = sessions[player]
	NetService.fire(player, "BoardSync", if session then payload(session) else nil)
end

function PuzzleService.session(player: Player): Session?
	return sessions[player]
end

local function teardown(player: Player)
	local session = sessions[player]
	if session == nil then
		return
	end
	BoardRenderer.destroy(session.render)
	sessions[player] = nil
	WorldService.setFrozen(player, false)
	Bus.boardLeft:fire(player, session.mode, session.matchId)
end

function PuzzleService.leave(player: Player)
	teardown(player)
	PuzzleService.sync(player)
end

local function begin(
	player: Player,
	mode: string,
	level: Levels.Level?,
	board: Board.Board,
	size: { x: number, z: number }
)
	local plot = WorldService.plotFor(player)
	if plot == nil then
		NetService.notify(player, "err.busy")
		return nil
	end
	teardown(player)
	local cell = Visual.CELL
	local origin = plot.center - Vector3.new(math.floor(size.x / 2) * cell, 0, math.floor(size.z / 2) * cell)
	local render =
		BoardRenderer.create(player, origin, board, mode, skinOf(player), WorldService.boardsFolder())
	local session: Session = {
		mode = mode,
		level = level,
		board = board,
		origin = origin,
		render = render,
		startedAt = os.clock(),
		hintsUsed = 0,
		finished = false,
		locked = false,
		matchId = nil,
	}
	sessions[player] = session
	WorldService.teleport(player, plot.standCFrame)
	WorldService.setFrozen(player, true)
	BoardRenderer.update(render, board, render.skin)
	return session
end

function PuzzleService.startLevel(
	player: Player,
	mode: string,
	level: Levels.Level,
	matchId: number?
): boolean
	local target = Levels.target(level)
	local board = Board.newPuzzle(target, level.pieces)
	local session = begin(player, mode, level, board, { x = target.size.x, z = target.size.z })
	if session == nil then
		return false
	end
	if matchId then
		session.matchId = matchId
		session.locked = true
	end
	PuzzleService.sync(player)
	return true
end

function PuzzleService.openSandbox(player: Player): boolean
	local profile = DataService.get(player)
	if profile == nil then
		return false
	end
	local passes = MonetizationService.passesFor(player)
	local board = Sandbox.newBoard(passes, Progress.unlockedPieces(profile))
	local size = Sandbox.config(passes).size
	local session = begin(player, "sandbox", nil, board, { x = size.x, z = size.z })
	if session == nil then
		return false
	end
	PuzzleService.sync(player)
	return true
end

-- 대결 카운트다운이 끝나면 VersusService 가 부른다.
function PuzzleService.unlock(player: Player)
	local session = sessions[player]
	if session and session.locked then
		session.locked = false
		session.startedAt = os.clock()
		PuzzleService.sync(player)
	end
end

function PuzzleService.finishLock(player: Player)
	local session = sessions[player]
	if session then
		session.finished = true
		PuzzleService.sync(player)
	end
end

local function refresh(player: Player, session: Session)
	BoardRenderer.update(session.render, session.board, skinOf(player))
	PuzzleService.sync(player)
end

local function complete(player: Player, session: Session)
	local level = session.level :: Levels.Level
	local board = session.board
	session.finished = true
	local time = os.clock() - session.startedAt
	local run =
		{ pieces = board.placedCount, moves = board.moves, time = time, hintsUsed = session.hintsUsed }
	local score = Stars.compute(level.stars, run)
	BoardRenderer.celebrate(session.render)

	local result: { [string]: any } = {
		mode = session.mode,
		levelId = level.id,
		stars = score.stars,
		piecesOk = score.piecesOk,
		movesOk = score.movesOk,
		timeOk = score.timeOk,
		hintCapped = score.hintCapped,
		used = { pieces = run.pieces, moves = run.moves, time = math.floor(time * 10) / 10 },
		par = level.stars,
	}

	if session.mode == "versus" then
		Bus.puzzleCompleted:fire(
			player,
			{ matchId = session.matchId, moves = board.moves, filled = Board.filledCount(board) }
		)
		PuzzleService.sync(player)
		return
	end

	local profile = DataService.get(player)
	if profile then
		if session.mode == "campaign" then
			local before = Progress.unlockedPieces(profile)
			local outcome = Progress.recordClear(profile, level, score, run)
			result.firstClear = outcome.firstClear
			result.bestStars = outcome.stars
			local nextLevel = Levels.byNumber(level.number + 1)
			result.nextLevelId = if nextLevel then nextLevel.id else nil
			local after = Progress.unlockedPieces(profile)
			for key in after do
				if not before[key] then
					NetService.notify(player, "msg.new_pieces")
					break
				end
			end
		elseif session.mode == "daily" then
			local outcome = Progress.recordDaily(profile, os.time())
			result.daily = outcome
			if outcome.first then
				NetService.notify(
					player,
					"msg.daily_reward",
					{ streak = outcome.streak, hints = outcome.rewardHints }
				)
			end
		elseif session.mode == "weekly" then
			-- 사람이 놓을 수 없는 속도(스크립트로 정답 전송)는 순위에 넣지 않는다.
			local plausible = Progress.plausibleTime(level, time)
			local improved = plausible and Progress.recordWeekly(profile, os.time(), time)
			result.weeklyRejected = not plausible
			result.weeklyImproved = improved
			if improved then
				NetService.notify(player, "msg.weekly_best", { time = math.floor(time * 10) / 10 })
				Bus.weeklyRecord:fire(player, profile.weekly.bestTime)
			end
		end
		Bus.dirty:fire(player)
	end
	NetService.fire(player, "Result", result)
	PuzzleService.sync(player)
end

local function activeSession(player: Player): Session?
	local session = sessions[player]
	if session == nil then
		NetService.notify(player, "err.no_board")
		return nil
	end
	if session.finished or session.locked then
		return nil
	end
	return session
end

local function afterChange(player: Player, session: Session)
	refresh(player, session)
	if session.mode == "versus" then
		Bus.boardProgress:fire(player, Board.filledCount(session.board))
	end
	if session.board.target and Board.isComplete(session.board) then
		complete(player, session)
	end
end

function PuzzleService.start()
	NetService.on("StartLevel", function(player: Player, levelId: string)
		local profile = DataService.get(player)
		local level = Levels.byId[levelId]
		if profile == nil or level == nil then
			return
		end
		local current = sessions[player]
		if current and current.mode == "versus" and not current.finished then
			NetService.notify(player, "err.busy")
			return
		end
		if not Progress.isUnlocked(profile, level.number) then
			NetService.notify(player, "err.locked")
			return
		end
		PuzzleService.startLevel(player, "campaign", level)
	end)

	NetService.on("StartDaily", function(player: Player)
		local current = sessions[player]
		if current and current.mode == "versus" and not current.finished then
			NetService.notify(player, "err.busy")
			return
		end
		PuzzleService.startLevel(player, "daily", Progress.dailyLevel(math.floor(os.time() / 86400)))
	end)

	NetService.on("StartWeekly", function(player: Player)
		local current = sessions[player]
		if current and current.mode == "versus" and not current.finished then
			NetService.notify(player, "err.busy")
			return
		end
		PuzzleService.startLevel(player, "weekly", Progress.weeklyLevel(Progress.weekIndex(os.time())))
	end)

	NetService.on("OpenSandbox", function(player: Player)
		local current = sessions[player]
		if current and current.mode == "versus" and not current.finished then
			NetService.notify(player, "err.busy")
			return
		end
		PuzzleService.openSandbox(player)
	end)

	NetService.on(
		"Place",
		function(player: Player, piece: string, rot: number, x: number, y: number, z: number)
			local session = activeSession(player)
			if session == nil then
				return
			end
			local ok, reason = Board.place(session.board, piece, rot, x, y, z)
			if not ok then
				NetService.notify(player, "err." .. tostring(reason))
				return
			end
			afterChange(player, session)
		end
	)

	NetService.on("Remove", function(player: Player, id: number)
		local session = activeSession(player)
		if session and Board.remove(session.board, id) then
			afterChange(player, session)
		end
	end)

	NetService.on("Undo", function(player: Player)
		local session = activeSession(player)
		if session and Board.undo(session.board) then
			afterChange(player, session)
		end
	end)

	NetService.on("ResetBoard", function(player: Player)
		local session = sessions[player]
		if session == nil or session.locked then
			return
		end
		if session.mode == "versus" and session.finished then
			return
		end
		Board.clear(session.board)
		session.board.moves = 0
		session.finished = false
		session.hintsUsed = 0
		session.startedAt = os.clock()
		refresh(player, session)
		if session.mode == "versus" then
			Bus.boardProgress:fire(player, 0)
		end
	end)

	NetService.on("LeaveBoard", function(player: Player)
		PuzzleService.leave(player)
	end)

	NetService.on("RequestHint", function(player: Player)
		local session = activeSession(player)
		local profile = DataService.get(player)
		if session == nil or profile == nil or session.level == nil then
			return
		end
		if not HINT_MODES[session.mode] then
			NetService.notify(player, "err.hint_disabled")
			return
		end
		local unlimited = MonetizationService.passesFor(player).hint_unlimited == true
		if not Progress.hintSource(profile, os.time(), unlimited) then
			NetService.notify(player, "err.no_hint")
			return
		end
		local hint = Hint.next(session.board, referenceSolution(session.level :: Levels.Level))
		if hint == nil then
			return
		end
		Progress.consumeHint(profile, os.time(), unlimited)
		session.hintsUsed += 1
		NetService.fire(player, "Hint", hint)
		NetService.notify(player, if hint.kind == "remove" then "msg.hint_remove" else "msg.hint_place")
		Bus.dirty:fire(player)
		PuzzleService.sync(player)
	end)

	NetService.on("UseSkip", function(player: Player)
		local session = sessions[player]
		local profile = DataService.get(player)
		if session == nil or profile == nil or session.level == nil then
			return
		end
		if session.mode ~= "campaign" then
			NetService.notify(player, "err.skip_disabled")
			return
		end
		local ok, reason = Progress.useSkip(profile, session.level :: Levels.Level)
		if not ok then
			NetService.notify(player, if reason == "no_token" then "err.no_skip" else "err.skip_passed")
			return
		end
		NetService.notify(player, "msg.skip_used")
		Bus.dirty:fire(player)
		PuzzleService.leave(player)
	end)

	-- 스킨·패스가 바뀌면 판을 다시 그린다(자유 모드 판 크기는 다음에 열 때 반영)
	Bus.passesChanged:connect(function(player: Player)
		local session = sessions[player]
		if session then
			refresh(player, session)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		teardown(player)
	end)
end

-- 자유 모드 저장/불러오기에서 쓴다.
function PuzzleService.refresh(player: Player)
	local session = sessions[player]
	if session then
		refresh(player, session)
	end
end

return PuzzleService
