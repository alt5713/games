--!strict
--[[
	타이쿤 핵심 루프(서버 권위):
	  - 플롯에 소유 건물·건설 버튼·수집기를 프로시저럴 도형으로 배치
	  - 1초 틱마다 드로퍼 → 컨베이어 → 수집기 정산 (Economy/Income)
	  - 구매·수집 요청 처리 (Tycoon/BuildRules)
	다른 서비스는 multiplier/autoCollect/snapshot 공급자를 등록해 확장한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)
local BuildRules = require(ReplicatedStorage.Shared.Tycoon.BuildRules)
local Grants = require(ReplicatedStorage.Shared.Monetization.Grants)
local Income = require(ReplicatedStorage.Shared.Economy.Income)
local Offline = require(ReplicatedStorage.Shared.Economy.Offline)
local ProfileTemplate = require(ReplicatedStorage.Shared.Data.ProfileTemplate)
local Rebirth = require(ReplicatedStorage.Shared.Economy.Rebirth)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local RenderPlan = require(ReplicatedStorage.Shared.Tycoon.RenderPlan)
local Strings = require(ReplicatedStorage.Shared.Locale.Strings)
local WorldText = require(ReplicatedStorage.Shared.Locale.WorldText)

local NetService = require(script.Parent.NetService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlotService = require(script.Parent.PlotService)

type Profile = ProfileTemplate.Profile

local TycoonService = {}

local TICK_SECONDS = 1
local BUTTON_SLOTS = 3
local BUTTON_POSITIONS = { { x = -45, z = 48 }, { x = -33, z = 48 }, { x = -21, z = 48 } }
local COLLECTOR_POSITION = { x = 30, z = 48 }

local TIER_COLORS = {
	Color3.fromRGB(200, 180, 255),
	Color3.fromRGB(255, 170, 200),
	Color3.fromRGB(255, 210, 120),
	Color3.fromRGB(130, 220, 255),
	Color3.fromRGB(255, 240, 160),
}

local multiplierProviders: { (Player, Profile) -> number } = {}
local autoCollectProviders: { (Player, Profile) -> boolean } = {}
local snapshotContributors: { (Player, Profile, { [string]: any }) -> () } = {}
local lastDrops: { [Player]: { [string]: number } } = {}
-- 자동 수집 보유자의 "수집" 행동 알림 간격(초). 튜토리얼·퀘스트의 수집 단계를 자동 수집으로도 넘길 수 있게 한다.
local AUTO_COLLECT_ACTION_SECONDS = 10
local lastAutoCollectAction: { [Player]: number } = {}
local actionListeners: { (Player, string, any) -> () } = {}
local accentProvider: ((Player, Profile) -> Color3?)? = nil

-- 행동 알림(튜토리얼·분석용): action = "purchase" (detail = 건물 id) | "collect" (detail = 금액)
function TycoonService.onAction(callback: (Player, string, any) -> ())
	table.insert(actionListeners, callback)
end

local function emit(player: Player, action: string, detail: any)
	for _, callback in actionListeners do
		task.spawn(callback, player, action, detail)
	end
end

-- 무대 조명 색(꾸미기). 없으면 단계 색을 쓴다.
function TycoonService.setAccentProvider(provider: (Player, Profile) -> Color3?)
	accentProvider = provider
end

function TycoonService.addMultiplierProvider(provider: (Player, Profile) -> number)
	table.insert(multiplierProviders, provider)
end

function TycoonService.addAutoCollectProvider(provider: (Player, Profile) -> boolean)
	table.insert(autoCollectProviders, provider)
end

local capMultiplierProviders: { (Player) -> number } = {}

-- 수집기 보관 한도 배수(Premium 편의 혜택 등). 생산량은 바꾸지 않는다.
function TycoonService.addCollectorCapProvider(provider: (Player) -> number)
	table.insert(capMultiplierProviders, provider)
end

function TycoonService.collectorCapFor(player: Player, perSecond: number): number
	local multiplier = 1
	for _, provider in capMultiplierProviders do
		multiplier *= provider(player)
	end
	return Income.collectorCap(perSecond) * multiplier
end

function TycoonService.addSnapshotContributor(contributor: (Player, Profile, { [string]: any }) -> ())
	table.insert(snapshotContributors, contributor)
end

function TycoonService.multiplierFor(player: Player, profile: Profile): number
	local total = 1
	for _, provider in multiplierProviders do
		total *= provider(player, profile)
	end
	return total
end

function TycoonService.isAutoCollect(player: Player, profile: Profile): boolean
	for _, provider in autoCollectProviders do
		if provider(player, profile) then
			return true
		end
	end
	return false
end

function TycoonService.bank(profile: Profile, amount: number)
	if amount ~= amount or amount <= 0 or amount == math.huge then
		return
	end
	profile.fans += amount
	profile.lifetimeFans += amount
end

-- ── 렌더링 ──────────────────────────────────────────────────────────────

local function plotOrigin(plot: Model): Vector3
	local base = plot.PrimaryPart :: BasePart
	return base.Position + Vector3.new(0, base.Size.Y / 2, 0)
end

local function makePart(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- key: Strings 키, cost: 건설 패드의 비용(선택). 클라이언트가 자기 언어로 다시 쓴다(WorldText).
local function addLabel(part: BasePart, key: string, offsetY: number, cost: number?)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(180, 44)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	WorldText.apply(label, Strings.DEFAULT_LANGUAGE, key, cost)
	label.Parent = gui
	gui.Parent = part
end

local function buildModel(
	building: Buildings.Building,
	origin: Vector3,
	constructing: boolean,
	accent: Color3?
): Model
	local model = Instance.new("Model")
	model.Name = building.id
	model:SetAttribute("BuildingId", building.id)
	local color = TIER_COLORS[building.tier] or Color3.new(1, 1, 1)
	local at = origin + Vector3.new(building.position.x, 0, building.position.z)

	if building.kind == "stage" then
		local width = 26 + building.tier * 8
		local height = 1 + building.tier
		local floor = makePart(
			model,
			"Floor",
			Vector3.new(width, height, 18),
			at + Vector3.new(0, height / 2, 0),
			color
		)
		floor.Material = Enum.Material.SmoothPlastic
		local wall = makePart(
			model,
			"Backdrop",
			Vector3.new(width, 8 + building.tier * 3, 1),
			at + Vector3.new(0, height + (8 + building.tier * 3) / 2, -9),
			if accent then accent else color:Lerp(Color3.new(0, 0, 0), 0.4)
		)
		wall.Material = if building.tier >= 3 or accent
			then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		addLabel(floor, building.nameKey, height + 10 + building.tier * 3)
		model.PrimaryPart = floor
	elseif building.kind == "dropper" then
		local body = makePart(model, "Body", Vector3.new(4, 6, 4), at + Vector3.new(0, 3, 0), color)
		local top = makePart(
			model,
			"Light",
			Vector3.new(4.2, 1, 4.2),
			at + Vector3.new(0, 6.5, 0),
			Color3.new(1, 1, 1)
		)
		top.Material = Enum.Material.Neon
		addLabel(body, building.nameKey, 6)
		model.PrimaryPart = body
	elseif building.kind == "conveyor" then
		local belt = makePart(
			model,
			"Belt",
			Vector3.new(16, 1, 4),
			at + Vector3.new(0, 0.5, 0),
			Color3.fromRGB(45, 45, 60)
		)
		local stripe = makePart(model, "Stripe", Vector3.new(16, 0.2, 1), at + Vector3.new(0, 1.1, 0), color)
		stripe.Material = Enum.Material.Neon
		addLabel(belt, building.nameKey, 3)
		model.PrimaryPart = belt
	else
		local pillar = makePart(model, "Pillar", Vector3.new(5, 7, 5), at + Vector3.new(0, 3.5, 0), color)
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Size = Vector3.new(7, 5, 5)
		pillar.CFrame = CFrame.new(at + Vector3.new(0, 3.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		pillar.Material = Enum.Material.SmoothPlastic
		pillar.Transparency = 0.15
		addLabel(pillar, building.nameKey, 6)
		model.PrimaryPart = pillar
	end

	if constructing then
		for _, child in model:GetDescendants() do
			if child:IsA("BasePart") then
				-- 건설 중: 반투명 SmoothPlastic (원시 도형·재질 통일, 품질 Phase 9)
				child.Transparency = 0.65
				child.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	return model
end

-- 프롬프트 요청은 엔진이 거리 검사를 하지만, 서버에서도 한 번 더 확인한다.
local PROMPT_MAX_DISTANCE = 20

local function isNear(player: Player, part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - part.Position).Magnitude <= PROMPT_MAX_DISTANCE
end

local function renderButtons(player: Player, profile: Profile, plot: Model, origin: Vector3)
	local folder = plot:FindFirstChild("Buttons")
	if folder == nil then
		local created = Instance.new("Folder")
		created.Name = "Buttons"
		created.Parent = plot
		folder = created
	end
	-- 증분 갱신(품질 Phase 8): 칸이 바뀐 패드만 다시 만든다(프롬프트 연결 포함).
	local current: RenderPlan.Signatures = {}
	for _, child in (folder :: Folder):GetChildren() do
		local signature = child:GetAttribute("RenderSig")
		current[child.Name] = if type(signature) == "string" then signature else ""
	end
	local desired = RenderPlan.desiredPads(BuildRules.available(profile), BUTTON_SLOTS)
	local plan = RenderPlan.diff(current, desired)
	for _, name in plan.remove do
		local child = (folder :: Folder):FindFirstChild(name)
		if child then
			child:Destroy()
		end
	end
	for _, id in plan.add do
		local index = tonumber(desired[id]) :: number
		local building = Buildings.byId[id]
		local slot = BUTTON_POSITIONS[index]
		local pad = makePart(
			folder :: Folder,
			building.id,
			Vector3.new(8, 1, 8),
			origin + Vector3.new(slot.x, 0.5, slot.z),
			Color3.fromRGB(90, 220, 120)
		)
		pad.Material = Enum.Material.Neon
		pad:SetAttribute("RenderSig", desired[id])
		pad:SetAttribute("BuildingId", building.id)
		pad:SetAttribute("Cost", building.cost)
		addLabel(pad, building.nameKey, 4, building.cost)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "BuildPrompt"
		prompt.ActionText = Strings.get("ui.build", "ko")
		prompt.ObjectText = Strings.get(building.nameKey, "ko")
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer == player and isNear(player, pad) then
				TycoonService.purchase(player, building.id)
			end
		end)
		prompt.Parent = pad
	end
end

local function renderCollector(player: Player, plot: Model, origin: Vector3)
	if plot:FindFirstChild("Collector") then
		return
	end
	local pad = makePart(
		plot,
		"Collector",
		Vector3.new(10, 1, 10),
		origin + Vector3.new(COLLECTOR_POSITION.x, 0.5, COLLECTOR_POSITION.z),
		Color3.fromRGB(255, 200, 80)
	)
	pad.Material = Enum.Material.Neon
	addLabel(pad, "ui.collector", 4)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectPrompt"
	prompt.ActionText = Strings.get("ui.collect", "ko")
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(triggeringPlayer)
		if triggeringPlayer == player and isNear(player, pad) then
			TycoonService.collect(player)
		end
	end)
	prompt.Parent = pad
end

function TycoonService.render(player: Player)
	local profile = PlayerDataService.get(player)
	local plot = PlotService.getPlot(player)
	if profile == nil or plot == nil then
		return
	end
	local origin = plotOrigin(plot)
	local folder = plot:FindFirstChild("Buildings") :: Folder

	-- 증분 렌더(품질 Phase 8, Tycoon/RenderPlan): 바뀐 모델만 만들고 지운다. 같은 자리 무대는 가장 높은 단계만.
	local accent = if accentProvider then accentProvider(player, profile) else nil
	local desired = RenderPlan.desiredBuildings(
		profile.owned,
		profile.construction,
		if accent then accent:ToHex() else nil
	)
	local current: RenderPlan.Signatures = {}
	for _, child in folder:GetChildren() do
		local signature = child:GetAttribute("RenderSig")
		current[child.Name] = if type(signature) == "string" then signature else ""
	end
	local plan = RenderPlan.diff(current, desired)
	for _, name in plan.remove do
		local child = folder:FindFirstChild(name)
		if child then
			child:Destroy()
		end
	end
	for _, name in plan.add do
		local constructing = name:sub(1, #RenderPlan.SCAFFOLD_PREFIX) == RenderPlan.SCAFFOLD_PREFIX
		local id = if constructing then name:sub(#RenderPlan.SCAFFOLD_PREFIX + 1) else name
		local building = Buildings.byId[id]
		if building then
			local model = buildModel(building, origin, constructing, if constructing then nil else accent)
			model.Name = name
			model:SetAttribute("RenderSig", desired[name])
			model.Parent = folder
		end
	end

	renderButtons(player, profile, plot, origin)
	renderCollector(player, plot, origin)
end

-- ── 동기화 ──────────────────────────────────────────────────────────────

function TycoonService.snapshot(player: Player, profile: Profile): { [string]: any }
	local multiplier = TycoonService.multiplierFor(player, profile)
	local perSecond = Income.perSecond(profile.owned, multiplier)
	local owned = {}
	for id in profile.owned do
		table.insert(owned, id)
	end
	local snapshot: { [string]: any } = {
		fans = profile.fans,
		pending = profile.pending,
		collectorCap = TycoonService.collectorCapFor(player, perSecond),
		boostTokens = profile.boostTokens,
		perSecond = perSecond,
		multiplier = multiplier,
		owned = owned,
		available = BuildRules.available(profile),
		construction = profile.construction and {
			id = profile.construction.id,
			remaining = math.max(0, profile.construction.finishAt - os.time()),
		},
		rebirths = profile.rebirths,
		rebirthCost = Rebirth.cost(profile.rebirths),
		rebirthNextMultiplier = Rebirth.multiplier(profile.rebirths + 1),
		lifetimeFans = profile.lifetimeFans,
		autoCollect = TycoonService.isAutoCollect(player, profile),
		drops = lastDrops[player] or {},
		serverTime = os.time(),
	}
	for _, contributor in snapshotContributors do
		contributor(player, profile, snapshot)
	end
	return snapshot
end

function TycoonService.sync(player: Player)
	local profile = PlayerDataService.get(player)
	if profile then
		NetService.fire(player, Remotes.ToClient.StateSync, TycoonService.snapshot(player, profile))
	end
end

-- ── 행동 ────────────────────────────────────────────────────────────────

function TycoonService.purchase(player: Player, id: string): boolean
	local profile = PlayerDataService.get(player)
	if profile == nil or Buildings.get(id) == nil then
		return false
	end
	local ok, reason = BuildRules.purchase(profile, id, os.time())
	if not ok then
		NetService.notify(player, "err." .. (reason or "unknown"))
		return false
	end
	-- 보관해 둔 즉시 건설권(개발자 상품)이 있으면 막 시작한 무대 건설에 바로 쓴다.
	if Grants.applyStoredBoost(profile) then
		NetService.notify(player, "msg.construction_done")
	end
	TycoonService.render(player)
	TycoonService.sync(player)
	emit(player, "purchase", id)
	return true
end

function TycoonService.collect(player: Player): number
	local profile = PlayerDataService.get(player)
	if profile == nil or profile.pending <= 0 then
		return 0
	end
	local amount = profile.pending
	profile.pending = 0
	profile.stats.collects += 1
	TycoonService.bank(profile, amount)
	TycoonService.sync(player)
	emit(player, "collect", amount)
	return amount
end

function TycoonService.rebirth(player: Player): boolean
	local profile = PlayerDataService.get(player)
	if profile == nil then
		return false
	end
	if not Rebirth.apply(profile) then
		NetService.notify(player, "err.rebirth_funds")
		return false
	end
	NetService.notify(player, "msg.rebirth_done", { value = Rebirth.multiplier(profile.rebirths) })
	TycoonService.render(player)
	TycoonService.sync(player)
	task.spawn(PlayerDataService.saveNow, player)
	return true
end

-- 오프라인 보상을 이미 처리한 플레이어 (그 전에는 저장 시 lastSeen 을 덮어쓰지 않는다)
local offlineGranted: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- 입장 시 1회: 자리를 비운 동안의 팬 지급
local function grantOffline(player: Player, profile: Profile)
	if offlineGranted[player] then
		return
	end
	offlineGranted[player] = true
	local perSecond = Income.perSecond(profile.owned, TycoonService.multiplierFor(player, profile))
	local summary = Offline.summary(perSecond, profile.lastSeen, os.time())
	profile.lastSeen = os.time()
	if summary then
		TycoonService.bank(profile, summary.amount)
		-- 복귀 안내 창(품질 Phase 5): 쉬었던 시간·받은 팬·상한(8시간) 안내
		NetService.fire(player, Remotes.ToClient.OfflineReport, summary)
	end
end

local function tickPlayer(player: Player, profile: Profile, dt: number)
	if BuildRules.updateConstruction(profile, os.time()) then
		TycoonService.render(player)
		NetService.notify(player, "msg.construction_done")
	end
	local multiplier = TycoonService.multiplierFor(player, profile)
	local result = Income.step(profile.owned, profile.dropperTimers, dt, multiplier)
	lastDrops[player] = result.drops
	if TycoonService.isAutoCollect(player, profile) then
		TycoonService.bank(profile, profile.pending + result.earned)
		profile.pending = 0
		-- 자동 수집 보유자도 튜토리얼·퀘스트 "수집"을 넘길 수 있게 10초마다 한 번 수집으로 알린다.
		local now = os.clock()
		if
			result.earned > 0
			and now - (lastAutoCollectAction[player] or 0) >= AUTO_COLLECT_ACTION_SECONDS
		then
			lastAutoCollectAction[player] = now
			emit(player, "collect", result.earned)
		end
	else
		local cap = TycoonService.collectorCapFor(player, Income.perSecond(profile.owned, multiplier))
		profile.pending = Income.addToCollector(profile.pending, result.earned, cap)
	end
	TycoonService.sync(player)
end

function TycoonService.start()
	NetService.on(Remotes.ToServer.Purchase, function(player, id)
		if type(id) == "string" then
			TycoonService.purchase(player, id)
		end
	end)
	NetService.on(Remotes.ToServer.Collect, function(player)
		TycoonService.collect(player)
	end)
	NetService.on(Remotes.ToServer.RequestSync, function(player)
		TycoonService.sync(player)
	end)
	NetService.on(Remotes.ToServer.Rebirth, function(player)
		TycoonService.rebirth(player)
	end)

	TycoonService.addMultiplierProvider(function(_, profile)
		return Rebirth.multiplier(profile.rebirths)
	end)
	PlayerDataService.onBeforeSave(function(player, profile)
		if offlineGranted[player] then
			profile.lastSeen = os.time()
		end
	end)

	PlotService.onPlotClaimed(function(player)
		-- 프로필 로드를 기다린 뒤 렌더 (로드 실패 시 PlayerDataService 가 킥)
		while player.Parent and PlayerDataService.get(player) == nil do
			task.wait(0.2)
		end
		local profile = PlayerDataService.get(player)
		if profile == nil then
			return
		end
		-- 다른 서비스(게임 패스 캐시 등)가 배수를 준비할 시간을 잠깐 준다.
		task.wait(1)
		if player.Parent == nil then
			return
		end
		grantOffline(player, profile)
		TycoonService.render(player)
		TycoonService.sync(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastDrops[player] = nil
		lastAutoCollectAction[player] = nil
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(TICK_SECONDS)
			local now = os.clock()
			local dt = math.clamp(now - last, 0, 5)
			last = now
			for player, profile in PlayerDataService.players() do
				if PlotService.getPlot(player) then
					local ok, err = pcall(tickPlayer :: any, player, profile, dt)
					if not ok then
						warn("[TycoonService] tick failed", player.UserId, err)
					end
				end
			end
		end
	end)
end

return TycoonService
