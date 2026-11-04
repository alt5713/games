--!strict
--[[
	자유 모드 저장·불러오기와 쇼케이스 전시관.
	  - 저장 칸 3개, 작품 이름은 정해진 목록에서만 고른다(남에게 보이는 자유 글자 없음).
	  - 전시: 이 서버에 있는 플레이어의 전시 작품을 같은 번호 받침대에 놓는다(큰 작품은 줄여서).
	  - 좋아요: 받침대 ProximityPrompt 또는 쇼케이스 창의 버튼. 하루 한 작품 한 번, 하루 LIKES_PER_DAY 번.
	  - 신고: 한 서버에서 서로 다른 플레이어 신고가 REPORTS_TO_HIDE 개 모이면 그 서버에서 전시를 숨기고
	    서버 로그에 남긴다(운영자 확인용). 자유 채팅·자유 글자는 전시에 없다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local PuzzleService = require(script.Parent.PuzzleService)
local WorldService = require(script.Parent.WorldService)

local Shared = ReplicatedStorage.Shared
local Board = require(Shared.Puzzle.Board)
local Progress = require(Shared.Game.Progress)
local Sandbox = require(Shared.Game.Sandbox)
local Tuning = require(Shared.Game.Config.Tuning)
local Visual = require(Shared.Game.Visual)

local SandboxService = {}

local displays: { [Player]: Model } = {}
local shownPlot: { [Player]: WorldService.Plot } = {}
local reports: { [number]: { [number]: boolean } } = {}
local hidden: { [number]: boolean } = {}

local function showcaseList(): { any }
	local list = {}
	for _, plot in WorldService.plots() do
		local owner = plot.owner
		local profile = owner and DataService.get(owner)
		if owner and profile and not hidden[owner.UserId] then
			local build = Sandbox.published(profile)
			if build then
				table.insert(list, {
					userId = owner.UserId,
					name = owner.DisplayName,
					title = Sandbox.TITLES[build.name] or build.name,
					titleKey = build.name,
					pieces = #build.items,
					likes = profile.likes.received,
					plot = plot.index,
				})
			end
		end
	end
	return list
end

local function broadcast()
	NetService.fireAll("Showcase", showcaseList())
end

local function render(player: Player)
	local old = displays[player]
	if old then
		old:Destroy()
		displays[player] = nil
	end
	local plot = WorldService.plotOf(player)
	local profile = DataService.get(player)
	if plot == nil then
		return
	end
	shownPlot[player] = plot
	local build = profile and Sandbox.published(profile)
	if profile == nil or build == nil or hidden[player.UserId] then
		plot.sign.Enabled = false
		plot.prompt.Enabled = false
		return
	end
	-- 지금 쓸 수 있는 조각·부지 크기로 다시 놓아 본 결과만 전시한다.
	local passes = MonetizationService.passesFor(player)
	local board = Sandbox.newBoard(passes, Progress.unlockedPieces(profile))
	Board.load(board, build.items)
	local model = Instance.new("Model")
	model.Name = "Showcase_" .. player.UserId
	local size = Sandbox.config(passes).size
	local origin = plot.pedestal.Position
		+ Vector3.new(-size.x * Visual.CELL / 2, plot.pedestal.Size.Y / 2, -size.z * Visual.CELL / 2)
	local skin = Progress.skinFor(profile, passes)
	for _, id in board.order do
		local placed = board.placements[id]
		local piece = Visual.buildPiece(origin, placed.piece, placed.cells, skin, { canQuery = false })
		piece.Parent = model
	end
	model.Parent = WorldService.showcaseFolder()
	local extent = model:GetExtentsSize()
	local maxExtent = math.max(extent.X, extent.Z)
	if maxExtent > 28 then
		model:ScaleTo(28 / maxExtent)
		local pivot = model:GetPivot()
		local bottom = pivot.Position.Y - model:GetExtentsSize().Y / 2
		model:PivotTo(pivot + Vector3.new(0, plot.pedestal.Position.Y + plot.pedestal.Size.Y / 2 - bottom, 0))
	end
	displays[player] = model
	local text = plot.sign:FindFirstChild("Text") :: TextLabel
	-- VIP 외형 패스: 이름표에 왕관(외형만)
	local crown = if MonetizationService.passesFor(player).vip_style then "👑 " else ""
	text.Text = ("%s%s · %s · ♥ %d"):format(
		crown,
		player.DisplayName,
		Sandbox.TITLES[build.name] or build.name,
		profile.likes.received
	)
	plot.sign.Enabled = true
	plot.prompt.ObjectText = player.DisplayName
	plot.prompt.Enabled = true
end

local function like(giver: Player, targetUserId: number)
	if giver.UserId == targetUserId then
		NetService.notify(giver, "err.like_self")
		return
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local giverProfile = DataService.get(giver)
	local targetProfile = target and DataService.get(target)
	if
		target == nil
		or giverProfile == nil
		or targetProfile == nil
		or Sandbox.published(targetProfile) == nil
	then
		return
	end
	local ok, reason = Progress.recordLike(giverProfile, targetProfile, os.time(), targetUserId)
	if not ok then
		NetService.notify(giver, if reason == "already" then "err.like_already" else "err.like_limit")
		return
	end
	NetService.notify(giver, "msg.liked", { name = target.DisplayName })
	NetService.notify(target, "msg.got_like", { name = giver.DisplayName })
	Bus.dirty:fire(giver)
	Bus.dirty:fire(target)
	render(target)
	broadcast()
end

local function report(reporter: Player, targetUserId: number)
	if reporter.UserId == targetUserId then
		NetService.notify(reporter, "err.report_self")
		return
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if target == nil then
		return
	end
	local set: { [number]: boolean } = reports[targetUserId] or {}
	reports[targetUserId] = set
	set[reporter.UserId] = true
	local count = 0
	for _ in set do
		count += 1
	end
	warn(
		("[Showcase] report: %d reported build of %d (%d reports)"):format(
			reporter.UserId,
			targetUserId,
			count
		)
	)
	NetService.notify(reporter, "msg.reported")
	if count >= Tuning.REPORTS_TO_HIDE and not hidden[targetUserId] then
		hidden[targetUserId] = true
		render(target)
		broadcast()
	end
end

function SandboxService.start()
	NetService.on("SaveBuild", function(player: Player, slot: string, title: string)
		local session = PuzzleService.session(player)
		local profile = DataService.get(player)
		if session == nil or session.mode ~= "sandbox" or profile == nil then
			NetService.notify(player, "err.no_board")
			return
		end
		local ok, reason = Sandbox.save(
			profile,
			slot,
			title,
			session.board,
			os.time(),
			MonetizationService.passesFor(player)
		)
		if not ok then
			NetService.notify(
				player,
				if reason == "locked_slot" then "err.locked_slot" else "err.empty_build"
			)
			return
		end
		NetService.notify(player, "msg.saved")
		Bus.dirty:fire(player)
		if profile.sandbox.published == slot then
			render(player)
			broadcast()
		end
	end)

	NetService.on("LoadBuild", function(player: Player, slot: string)
		local session = PuzzleService.session(player)
		local profile = DataService.get(player)
		if session == nil or session.mode ~= "sandbox" or profile == nil then
			NetService.notify(player, "err.no_board")
			return
		end
		Sandbox.load(profile, slot, session.board)
		PuzzleService.refresh(player)
	end)

	NetService.on("PublishBuild", function(player: Player, slot: string)
		local profile = DataService.get(player)
		if profile == nil then
			return
		end
		local ok = Sandbox.publish(profile, if slot == "none" then "" else slot)
		if not ok then
			NetService.notify(player, "err.empty_build")
			return
		end
		NetService.notify(player, if slot == "none" then "msg.unpublished" else "msg.published")
		Bus.dirty:fire(player)
		render(player)
		broadcast()
	end)

	NetService.on("LikeBuild", like)
	NetService.on("ReportBuild", report)

	for _, plot in WorldService.plots() do
		plot.prompt.Triggered:Connect(function(giver: Player)
			local owner = plot.owner
			if owner then
				like(giver, owner.UserId)
			end
		end)
	end

	Bus.profileLoaded:connect(function(player: Player)
		render(player)
		broadcast()
	end)
	Bus.passesChanged:connect(function(player: Player)
		render(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		reports[player.UserId] = nil
		hidden[player.UserId] = nil
		local model = displays[player]
		if model then
			model:Destroy()
			displays[player] = nil
		end
		local plot = shownPlot[player]
		shownPlot[player] = nil
		if plot then
			plot.sign.Enabled = false
			plot.prompt.Enabled = false
		end
		task.defer(broadcast)
	end)
end

SandboxService.showcaseList = showcaseList

return SandboxService
