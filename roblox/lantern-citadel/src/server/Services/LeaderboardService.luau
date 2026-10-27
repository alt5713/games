--!strict
--[[
	일일 보스 타임어택 순위(OrderedDataStore, UTC 날마다 새 키). 값은 0.1초 단위 정수, 작을수록 좋다.
	혼자 깬 기록만 들어온다(Bus.bossRun, BossService 가 TimeAttack.finish 로 검증한 뒤).
	DataStore 를 못 쓰면(Studio) 메모리 저장소로 대신한다. 결과는 순위판(월드)과 Ranking 원격으로 보낸다.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local Leaderboard = require(script.Parent.Parent.Engine.Leaderboard)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local NetService = require(script.Parent.NetService)
local WorldService = require(script.Parent.WorldService)

local Shared = ReplicatedStorage.Shared
local TimeAttack = require(Shared.Game.TimeAttack)
local Tuning = require(Shared.Game.Config.Tuning)

local LeaderboardService = {}

LeaderboardService.STORE_PREFIX = "LanternDaily_v1_"

local boards: { [number]: Leaderboard.Leaderboard } = {}
local names: { [number]: string } = {}
local lastRows: { any } = {}
local lastDay = -1

local function boardFor(day: number): Leaderboard.Leaderboard
	local board = boards[day]
	if board == nil then
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore(LeaderboardService.STORE_PREFIX .. day)
		end)
		board = Leaderboard.new(if ok and store then store :: any else MemoryDataStore.new() :: any)
		boards[day] = board
	end
	return board :: Leaderboard.Leaderboard
end

local function nameOf(userId: number): string
	local cached = names[userId]
	if cached then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		names[userId] = player.DisplayName
		return player.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else "?"
	names[userId] = result
	return result
end

local function payload(day: number): { [string]: any }
	return { day = day, modifier = TimeAttack.modifierFor(day).key, rows = lastRows }
end

function LeaderboardService.refresh()
	local day = TimeAttack.dayIndex(Clock.wall())
	local entries = Leaderboard.top(boardFor(day), Tuning.LEADERBOARD_SIZE)
	if entries == nil then
		return
	end
	local rows = {}
	for _, entry in entries do
		table.insert(rows, { rank = entry.rank, name = nameOf(entry.userId), time = entry.value / 10 })
	end
	lastRows = rows
	lastDay = day
	WorldService.setRanking(rows, "오늘의 태엽 타임어택")
	NetService.fireAll("Ranking", payload(day))
end

function LeaderboardService.start()
	Bus.bossRun:connect(function(player: Player, tenths: number, day: number)
		Leaderboard.submit(boardFor(day), player.UserId, tenths)
		task.delay(1, LeaderboardService.refresh)
	end)
	Bus.profileLoaded:connect(function(player: Player)
		if lastDay >= 0 then
			NetService.fire(player, "Ranking", payload(lastDay))
		end
	end)
	NetService.on("RequestRanking", function(player: Player)
		if lastDay >= 0 then
			NetService.fire(player, "Ranking", payload(lastDay))
		end
	end)
	task.spawn(function()
		while true do
			LeaderboardService.refresh()
			task.wait(Tuning.LEADERBOARD_REFRESH)
		end
	end)
end

return LeaderboardService
