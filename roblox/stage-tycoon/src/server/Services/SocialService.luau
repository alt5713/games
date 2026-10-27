--!strict
--[[
	소셜:
	  - 합동 공연 보너스: 같은 서버 친구가 30초 안에 공연했으면 보너스(Social/JointShow)
	    친구 여부(IsFriendsWith)는 입장 시 한 번 조회해 캐시한다.
	  - 리더보드: 누적 팬을 OrderedDataStore 에 2분마다 기록(Lib/Leaderboard), 월드 보드에 상위 10명 표시
	  - leaderstats: 플레이어 목록에 팬·리버스 표시
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Format = require(ReplicatedStorage.Shared.Economy.Format)
local JointShow = require(ReplicatedStorage.Shared.Social.JointShow)
local PlotLayout = require(ReplicatedStorage.Shared.Plot.PlotLayout)
local Strings = require(ReplicatedStorage.Shared.Locale.Strings)
local Leaderboard = require(script.Parent.Parent.Lib.Leaderboard)

local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ShowService = require(script.Parent.ShowService)
local TycoonService = require(script.Parent.TycoonService)

local SocialService = {}

local LEADERBOARD_STORE = "LeaderboardTotalFans_v1"
local SUBMIT_SECONDS = 120
local BOARD_SIZE = 10

local friendCache: { [string]: boolean } = {}
local recentShows: { [number]: number } = {}
local board: Leaderboard.Leaderboard? = nil
local boardLabels: { TextLabel } = {}
local nameCache: { [number]: string } = {}

local function pairKey(a: number, b: number): string
	return ("%d:%d"):format(math.min(a, b), math.max(a, b))
end

local function isFriend(a: number, b: number): boolean
	return friendCache[pairKey(a, b)] == true
end

local function cacheFriendships(player: Player)
	for _, other in Players:GetPlayers() do
		if other ~= player and friendCache[pairKey(player.UserId, other.UserId)] == nil then
			local ok, result = pcall(function()
				return player:IsFriendsWithAsync(other.UserId)
			end)
			if ok then
				friendCache[pairKey(player.UserId, other.UserId)] = result == true
			end
		end
	end
end

local function setupLeaderstats(player: Player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local fans = Instance.new("StringValue")
	fans.Name = Strings.get("ui.fans", "ko")
	fans.Value = "0"
	fans.Parent = folder
	local rebirths = Instance.new("IntValue")
	rebirths.Name = Strings.get("ui.rebirth", "ko")
	rebirths.Parent = folder
	folder.Parent = player
end

local function updateLeaderstats(player: Player, profile: any)
	local folder = player:FindFirstChild("leaderstats")
	if folder == nil then
		return
	end
	local fans = folder:FindFirstChild(Strings.get("ui.fans", "ko")) :: StringValue?
	local rebirths = folder:FindFirstChild(Strings.get("ui.rebirth", "ko")) :: IntValue?
	if fans then
		fans.Value = Format.short(profile.fans)
	end
	if rebirths then
		rebirths.Value = profile.rebirths
	end
end

local function nameOf(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		nameCache[userId] = player.DisplayName
		return player.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and name then name else "?"
	nameCache[userId] = result
	return result
end

local function buildBoard()
	local part = Instance.new("Part")
	part.Name = "LeaderboardBoard"
	part.Anchored = true
	part.Size = Vector3.new(24, 16, 1)
	part.Position = PlotLayout.boardPosition()
	part.Color = Color3.fromRGB(35, 30, 55)
	part.Parent = Workspace

	-- 플롯 두 줄 사이 통로에 세우고 앞·뒤 양면에 같은 내용을 그린다.
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.Parent = part

		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 4)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = gui

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 60)
		title.BackgroundTransparency = 1
		title.TextScaled = true
		title.Font = Enum.Font.GothamBold
		title.TextColor3 = Color3.fromRGB(255, 120, 190)
		title.Text = Strings.get("ui.leaderboard", "ko") .. " / " .. Strings.get("ui.leaderboard", "en")
		title.LayoutOrder = 0
		title.Parent = gui

		for rank = 1, BOARD_SIZE do
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, -20, 0, 36)
			label.BackgroundTransparency = 1
			label.TextScaled = true
			label.Font = Enum.Font.Gotham
			label.TextColor3 = Color3.new(1, 1, 1)
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.Text = ""
			label.LayoutOrder = rank
			label.Parent = gui
			table.insert(boardLabels, label)
		end
	end
end

local function refreshBoard()
	if board == nil then
		return
	end
	local top = Leaderboard.top(board, BOARD_SIZE)
	if top == nil then
		return
	end
	for index, label in boardLabels do
		local rank = (index - 1) % BOARD_SIZE + 1
		local entry = top[rank]
		label.Text = if entry
			then ("%d. %s — %s"):format(rank, nameOf(entry.userId), Format.short(entry.fans))
			else ""
	end
end

local function submitAll()
	if board == nil then
		return
	end
	for player, profile in PlayerDataService.players() do
		Leaderboard.submit(board, player.UserId, profile.lifetimeFans)
	end
end

function SocialService.init()
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(LEADERBOARD_STORE)
	end)
	if ok then
		board = Leaderboard.new(store :: any)
	else
		warn("[SocialService] OrderedDataStore 사용 불가 — 리더보드 비활성", store)
	end
end

function SocialService.start()
	buildBoard()

	ShowService.addBonusProvider(function(player, now)
		JointShow.prune(recentShows, now)
		local partners = JointShow.partners(recentShows, player.UserId, now, isFriend)
		return { multiplier = JointShow.multiplier(#partners), partners = partners }
	end)
	ShowService.onPerformed(function(player, now)
		recentShows[player.UserId] = now
		-- 같은 서버 친구에게 "지금 공연하면 보너스" 알림
		for _, other in Players:GetPlayers() do
			if other ~= player and isFriend(player.UserId, other.UserId) then
				NetService.notify(other, "msg.friend_show", { name = player.DisplayName })
			end
		end
	end)

	TycoonService.addSnapshotContributor(function(player, _, snapshot)
		local now = os.time()
		local partners = JointShow.partners(recentShows, player.UserId, now, isFriend)
		snapshot.jointBonusPercent = math.floor((JointShow.multiplier(#partners) - 1) * 100 + 0.5)
		local profile = PlayerDataService.get(player)
		if profile then
			updateLeaderstats(player, profile)
		end
	end)

	local function onPlayerAdded(player: Player)
		setupLeaderstats(player)
		cacheFriendships(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		recentShows[player.UserId] = nil
		if board then
			-- 퇴장 시 마지막 값을 기록하고 캐시를 비운다.
			local profile = PlayerDataService.get(player)
			if profile then
				Leaderboard.submit(board, player.UserId, profile.lifetimeFans)
			end
			Leaderboard.forget(board, player.UserId)
		end
	end)

	task.spawn(function()
		while true do
			submitAll()
			refreshBoard()
			task.wait(SUBMIT_SECONDS)
		end
	end)
end

return SocialService
