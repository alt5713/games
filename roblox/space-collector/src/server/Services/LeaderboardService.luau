--!strict
--[[
	리더보드: 머리 위 leaderstats(크레딧) + 누적 획득 크레딧 전체 순위(OrderedDataStore).
	구매로 받은 크레딧은 누적 획득에 들어가지 않는다.
	게임 공용: 순위 값 필드와 저장소 이름은 Config.Tuning 으로 바꾼다(C 는 총 거래액).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local Leaderboard = require(script.Parent.Parent.Engine.Leaderboard)
local MemoryDataStore = require(script.Parent.Parent.Engine.MemoryDataStore)
local NetService = require(script.Parent.NetService)
local WorldService = require(script.Parent.WorldService)

local Game = ReplicatedStorage.Shared.Game
local Strings = require(Game.Locale.Strings)
local Tuning = require(Game.Config.Tuning)

local LeaderboardService = {}

-- 게임마다 다른 순위표(Tuning.LEADERBOARD_STORE / LEADERBOARD_FIELD, 없으면 A 의 값)
LeaderboardService.STORE_NAME = (Tuning :: any).LEADERBOARD_STORE or "TotalCreditsBoard_v1"
LeaderboardService.FIELD = (Tuning :: any).LEADERBOARD_FIELD or "totalEarned"

-- 순위 값: 프로필의 FIELD("a.b" 처럼 점으로 중첩 가능)
local function scoreOf(profile: any): number
	local value = profile
	for part in string.gmatch(LeaderboardService.FIELD, "[^%.]+") do
		if type(value) ~= "table" then
			return 0
		end
		value = value[part]
	end
	return if type(value) == "number" then value else 0
end

local board: Leaderboard.Leaderboard
local names: { [number]: string } = {}
local lastTop: { any } = {}

local function nameFor(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("#" .. userId)
	names[userId] = result
	return result
end

local function updateStats(player: Player)
	local profile = DataService.get(player)
	local stats = player:FindFirstChild("leaderstats")
	if profile == nil or stats == nil then
		return
	end
	local credits = stats:FindFirstChild("Credits") :: IntValue?
	if credits then
		credits.Value = math.min(profile.credits, 2 ^ 53)
	end
end

local function refreshTop()
	for _, player in Players:GetPlayers() do
		local profile = DataService.get(player)
		if profile then
			Leaderboard.submit(board, player.UserId, scoreOf(profile))
		end
	end
	local top = Leaderboard.top(board, Tuning.LEADERBOARD_SIZE)
	if top == nil then
		return
	end
	local rows = {}
	local lines = { Strings.get("ui.leaderboard") }
	for _, entry in top do
		local name = nameFor(entry.userId)
		table.insert(rows, { rank = entry.rank, name = name, value = entry.value })
		table.insert(lines, ("%d. %s  %d"):format(entry.rank, name, entry.value))
	end
	lastTop = rows
	local boardPart = WorldService.board()
	local gui = boardPart and boardPart:FindFirstChild("Board")
	local text = gui and gui:FindFirstChild("Text") :: TextLabel?
	if text then
		text.Text = table.concat(lines, "\n")
	end
	NetService.fireAll("Leaderboard", rows)
end

function LeaderboardService.init()
	local store: any
	local ok, real = pcall(function()
		return DataStoreService:GetOrderedDataStore(LeaderboardService.STORE_NAME)
	end)
	if ok and real and not (RunService:IsStudio() and DataService.usingMemoryStore) then
		store = real
	else
		store = MemoryDataStore.new()
	end
	board = Leaderboard.new(store)
end

function LeaderboardService.start()
	Bus.profileLoaded:connect(function(player: Player)
		local stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local credits = Instance.new("IntValue")
		credits.Name = "Credits"
		credits.Parent = stats
		stats.Parent = player
		updateStats(player)
		NetService.fire(player, "Leaderboard", lastTop)
	end)
	Bus.dirty:connect(updateStats)
	Players.PlayerRemoving:Connect(function(player)
		local profile = DataService.get(player)
		if profile then
			Leaderboard.submit(board, player.UserId, scoreOf(profile))
		end
		Leaderboard.forget(board, player.UserId)
	end)
	task.spawn(function()
		task.wait(10)
		while true do
			pcall(refreshTop)
			task.wait(Tuning.LEADERBOARD_SECONDS)
		end
	end)
end

return LeaderboardService
