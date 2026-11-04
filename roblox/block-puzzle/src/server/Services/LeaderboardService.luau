--!strict
--[[
	주간 대결 빠른 기록 리더보드(OrderedDataStore, 주마다 새 키). 힌트·스킵을 못 쓰는 모드라 돈으로 순위를 살 수 없다.
	DataStore 를 못 쓰면(Studio) 메모리 저장소로 대신한다.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local Leaderboard = require(script.Parent.Parent.Engine.Leaderboard)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local NetService = require(script.Parent.NetService)

local Shared = ReplicatedStorage.Shared
local Progress = require(Shared.Game.Progress)
local Tuning = require(Shared.Game.Config.Tuning)

local LeaderboardService = {}

local boards: { [number]: Leaderboard.Leaderboard } = {}
local names: { [number]: string } = {}
local lastRows: { any } = {}
local lastWeek = -1

local function boardFor(week: number): Leaderboard.Leaderboard
	local board = boards[week]
	if board == nil then
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore("WeeklyBest_v1_" .. week)
		end)
		board = Leaderboard.new(if ok and store then store :: any else MemoryDataStore.new() :: any)
		boards[week] = board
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

local function payload(week: number): { [string]: any }
	return { week = week, levelId = Progress.weeklyLevel(week).id, rows = lastRows }
end

local function refresh()
	local week = Progress.weekIndex(os.time())
	local entries = Leaderboard.top(boardFor(week), Tuning.WEEKLY_LEADERBOARD_SIZE)
	if entries == nil then
		return
	end
	local rows = {}
	for _, entry in entries do
		table.insert(rows, { rank = entry.rank, name = nameOf(entry.userId), time = entry.value / 10 })
	end
	lastRows = rows
	lastWeek = week
	NetService.fireAll("Leaderboard", payload(week))
end

function LeaderboardService.start()
	Bus.weeklyRecord:connect(function(player: Player, tenths: number)
		local week = Progress.weekIndex(os.time())
		Leaderboard.submit(boardFor(week), player.UserId, tenths)
		task.delay(2, refresh)
	end)
	Bus.profileLoaded:connect(function(player: Player)
		if lastWeek >= 0 then
			NetService.fire(player, "Leaderboard", payload(lastWeek))
		end
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(Tuning.LEADERBOARD_REFRESH)
		end
	end)
end

return LeaderboardService
