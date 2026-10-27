--!strict
--[[
	연습생 수집(뽑기)·라인업·NPC 표시.
	  - 팬 뽑기: DrawTrainee 요청 → 서버가 가격 확인·차감·뽑기
	  - 행운 뽑기: 개발자 상품 lucky_draw 지급 함수
	  - 라인업: SetLineup 요청 → Show.validateLineup 으로 검증
	NPC 는 무대 앞에 도형으로 만든 오리지널 캐릭터다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
local Catalog = require(ReplicatedStorage.Shared.Trainees.Catalog)
local Gacha = require(ReplicatedStorage.Shared.Trainees.Gacha)
local Income = require(ReplicatedStorage.Shared.Economy.Income)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local Show = require(ReplicatedStorage.Shared.Performance.Show)
local Strings = require(ReplicatedStorage.Shared.Locale.Strings)

local MonetizationService = require(script.Parent.MonetizationService)
local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlotService = require(script.Parent.PlotService)
local TycoonService = require(script.Parent.TycoonService)

local TraineeService = {}

local random = Random.new()

local function rng(): number
	return random:NextNumber()
end

local function perSecond(player: Player, profile: any): number
	return Income.perSecond(profile.owned, TycoonService.multiplierFor(player, profile))
end

function TraineeService.drawCost(player: Player, profile: any): number
	return Gacha.standardCost(perSecond(player, profile))
end

local function announce(player: Player, pool: string, id: string, result: string, level: number)
	NetService.fire(player, Remotes.ToClient.DrawResult, {
		pool = pool,
		id = id,
		result = result,
		level = level,
	})
	local trainee = Catalog.byId[id]
	local name = Strings.get(trainee.nameKey, "ko")
	if result == "new" then
		NetService.notify(player, "msg.new_trainee", { name = name, nameKey = trainee.nameKey })
	elseif result == "levelup" then
		NetService.notify(player, "msg.dupe_trainee", { name = name, nameKey = trainee.nameKey })
	end
end

-- ── NPC 표시 ────────────────────────────────────────────────────────────

local function makeBlock(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildNpc(trainee: Catalog.Trainee, level: number, at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = trainee.id
	model:SetAttribute("TraineeId", trainee.id)
	local body = Color3.fromRGB(trainee.color[1], trainee.color[2], trainee.color[3])
	local rarity = Catalog.RARITY_COLOR[trainee.rarity]
	local accent = Color3.fromRGB(rarity[1], rarity[2], rarity[3])
	local facing = CFrame.new(at) * CFrame.Angles(0, math.pi, 0)

	makeBlock(
		model,
		"LegL",
		Vector3.new(0.9, 2, 0.9),
		facing * CFrame.new(-0.5, 1, 0),
		Color3.fromRGB(60, 60, 80)
	)
	makeBlock(
		model,
		"LegR",
		Vector3.new(0.9, 2, 0.9),
		facing * CFrame.new(0.5, 1, 0),
		Color3.fromRGB(60, 60, 80)
	)
	local torso = makeBlock(model, "Torso", Vector3.new(2, 2, 1), facing * CFrame.new(0, 3, 0), body)
	local head = makeBlock(
		model,
		"Head",
		Vector3.new(1.4, 1.4, 1.4),
		facing * CFrame.new(0, 4.7, 0),
		body:Lerp(Color3.new(1, 1, 1), 0.5)
	)
	head.Shape = Enum.PartType.Ball
	local badge =
		makeBlock(model, "Badge", Vector3.new(0.6, 0.6, 0.1), facing * CFrame.new(0, 3.3, -0.55), accent)
	badge.Material = Enum.Material.Neon

	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(140, 36)
	gui.StudsOffset = Vector3.new(0, 2, 0)
	gui.MaxDistance = 70
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = accent
	label.TextStrokeTransparency = 0.3
	label.Text = ("%s Lv.%d"):format(Strings.get(trainee.nameKey, "ko"), level)
	label.Parent = gui
	gui.Parent = head

	model.PrimaryPart = torso
	return model
end

function TraineeService.renderLineup(player: Player)
	local profile = PlayerDataService.get(player)
	local plot = PlotService.getPlot(player)
	if profile == nil or plot == nil then
		return
	end
	local folder = plot:FindFirstChild("Lineup")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "Lineup"
		(folder :: Folder).Parent = plot
	end
	(folder :: Folder):ClearAllChildren()

	local base = plot.PrimaryPart :: BasePart
	local tier = math.max(1, BuildRules.stageTier(profile.owned))
	local top = base.Position.Y + base.Size.Y / 2 + 1 + tier
	local count = #profile.lineup
	for index, id in profile.lineup do
		local trainee = Catalog.get(id)
		local entry = profile.trainees[id]
		if trainee and entry then
			local x = (index - (count + 1) / 2) * 4
			local at = Vector3.new(base.Position.X + x, top, base.Position.Z - 36)
			buildNpc(trainee, entry.level, at).Parent = folder
		end
	end
end

-- ── 요청 처리 ───────────────────────────────────────────────────────────

function TraineeService.drawStandard(player: Player): boolean
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return false
	end
	local cost = TraineeService.drawCost(player, profile)
	if profile.fans < cost then
		NetService.notify(player, "err.funds")
		return false
	end
	profile.fans -= cost
	local id = Gacha.roll("standard", rng)
	local result, level = Catalog.add(profile.trainees, id)
	profile.stats.draws += 1
	-- 첫 연습생은 자동으로 라인업에 넣어 공연을 바로 해볼 수 있게 한다.
	if result == "new" and #profile.lineup == 0 then
		table.insert(profile.lineup, id)
	end
	announce(player, "standard", id, result, level)
	TraineeService.renderLineup(player)
	TycoonService.sync(player)
	return true
end

function TraineeService.setLineup(player: Player, ids: any): boolean
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return false
	end
	local ok, clean = Show.validateLineup(profile.trainees, ids)
	if not ok or clean == nil then
		NetService.notify(player, "err.unknown")
		return false
	end
	profile.lineup = clean
	TraineeService.renderLineup(player)
	TycoonService.sync(player)
	return true
end

function TraineeService.init()
	MonetizationService.registerProductHandler("lucky_draw", function(profile, receipt)
		local id = Gacha.roll("lucky", rng)
		local result, level = Catalog.add(profile.trainees, id)
		profile.stats.draws += 1
		return true,
			function()
				local player = Players:GetPlayerByUserId(receipt.PlayerId)
				if player then
					announce(player, "lucky", id, result, level)
					TraineeService.renderLineup(player)
					TycoonService.sync(player)
				end
			end
	end)
end

function TraineeService.start()
	NetService.on(Remotes.ToServer.DrawTrainee, function(player)
		TraineeService.drawStandard(player)
	end)
	NetService.on(Remotes.ToServer.SetLineup, function(player, ids)
		TraineeService.setLineup(player, ids)
	end)
	PlotService.onPlotClaimed(function(player)
		while player.Parent and PlayerDataService.get(player) == nil do
			task.wait(0.2)
		end
		TraineeService.renderLineup(player)
	end)
	TycoonService.addSnapshotContributor(function(player, profile, snapshot)
		snapshot.trainees = profile.trainees
		snapshot.lineup = profile.lineup
		snapshot.drawCost = TraineeService.drawCost(player, profile)
	end)
end

return TraineeService
