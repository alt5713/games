--!strict
--[[
	수집 대상 생성과 서버 흡입 판정.
	  - 행성마다 maxItems 까지 가중치 랜덤으로 물체를 뿌린다(무료 랜덤 — 결제와 무관).
	  - SUCTION_TICK 마다 흡입 중인 플레이어의 배 위치 기준으로 Engine/Collect/Suction 을 돌리고,
	    완료된 물체는 Actions.collect 로 싣고 월드에서 지운다.
	  - 클라이언트는 연출(빨려오는 움직임)만 하고 결과는 서버가 정한다.
	  - 대형 잔해 이벤트가 같은 행성에 있으면 BossService 에 흡입 힘만큼 피해를 넘긴다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local MetricsService = require(script.Parent.MetricsService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local Progress = require(script.Parent.Progress)
local ShipService = require(script.Parent.ShipService)
local WorldService = require(script.Parent.WorldService)

local Engine = ReplicatedStorage.Shared.Engine
local Suction = require(Engine.Collect.Suction)
local Types = require(Engine.Types)
local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Items = require(Game.Config.Items)
local Tuning = require(Game.Config.Tuning)
local Zones = require(Game.Config.Zones)

local CollectService = {}

local rng = Random.new()
local nextKey = 0
local suctionStates: { [Player]: Suction.State } = {}
local lastHint: { [Player]: { [string]: number } } = {}
local bossHook: ((Player, Vector3, Types.ShipStats, number) -> ())? = nil

local zoneWeights: { [string]: { { def: Types.ItemDef, weight: number } } } = {}
for _, zone in Zones.list do
	local list = {}
	for _, def in Items.list do
		if def.spawnWeight > 0 and table.find(def.zones, zone.id) then
			table.insert(list, { def = def, weight = def.spawnWeight })
		end
	end
	zoneWeights[zone.id] = list
end

local function pickItem(zoneId: string): Types.ItemDef?
	local list = zoneWeights[zoneId]
	local total = 0
	for _, entry in list do
		total += entry.weight
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber(0, total)
	for _, entry in list do
		roll -= entry.weight
		if roll <= 0 then
			return entry.def
		end
	end
	return list[#list].def
end

local SHAPES: { [string]: Enum.PartType } = {
	Ball = Enum.PartType.Ball,
	Block = Enum.PartType.Block,
	Cylinder = Enum.PartType.Cylinder,
	Wedge = Enum.PartType.Wedge,
}

function CollectService.spawnItem(zoneId: string, def: Types.ItemDef, position: Vector3): BasePart
	nextKey += 1
	local p = Instance.new("Part")
	p.Name = def.id
	p.Shape = SHAPES[def.shape] or Enum.PartType.Ball
	p.Size = Vector3.new(def.size, def.size, def.size)
	p.Color = Color3.fromRGB(def.color[1], def.color[2], def.color[3])
	p.Material = if def.rare then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CFrame = CFrame.new(position + Vector3.new(0, def.size / 2, 0))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	p:SetAttribute("ItemId", def.id)
	p:SetAttribute("Key", "i" .. nextKey)
	p:SetAttribute("Tier", def.tier)
	if def.rare then
		local sparkle = Instance.new("Sparkles")
		sparkle.SparkleColor = p.Color
		sparkle.Parent = p
	end
	p.Parent = WorldService.itemsFolder(zoneId)
	return p
end

local function topUp(zoneId: string, budget: number)
	local zone = Zones.byId[zoneId]
	local folder = WorldService.itemsFolder(zoneId)
	local missing = zone.maxItems - #folder:GetChildren()
	for _ = 1, math.min(missing, budget) do
		local def = pickItem(zoneId)
		if def then
			CollectService.spawnItem(zoneId, def, WorldService.randomGroundPoint(zoneId, rng))
		end
	end
end

-- 같은 안내를 너무 자주 보내지 않는다
local function hint(player: Player, key: string, cooldown: number)
	local now = os.clock()
	local map = lastHint[player] or {}
	lastHint[player] = map
	if (map[key] or 0) + cooldown <= now then
		map[key] = now
		NetService.notify(player, key)
	end
end

local function autoSell(player: Player, profile: any, ctx: Actions.Context)
	local reason, sale = Actions.sell(profile, ctx, true)
	if reason == "ok" and sale then
		NetService.notify(player, "msg.autosold", { count = sale.itemCount, credits = sale.earned })
		MetricsService.economy(player, true, sale.earned, "Gameplay", "autosell")
		NetService.effect(player, "sell", ShipService.position(player), { credits = sale.earned })
	end
end

local function suctionTick(player: Player, dt: number)
	local profile = DataService.get(player)
	local position = ShipService.trustedPosition(player)
	if profile == nil or position == nil or not ShipService.isSucking(player) then
		suctionStates[player] = nil
		return
	end
	local ctx = PlayerContext.build(player)
	local stats = Actions.stats(profile, ctx)
	local zoneId = profile.zones.current
	local folder: Folder? = WorldService.itemsFolder(zoneId)
	if folder == nil then
		return
	end

	local candidates: { Suction.Candidate } = {}
	local parts: { [string]: BasePart } = {}
	-- 배 아래 지면 기준 거리(호버 높이는 빼고 수평 + 약간의 높이)
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") then
			local key = child:GetAttribute("Key")
			local itemId = child:GetAttribute("ItemId")
			if type(key) == "string" and type(itemId) == "string" then
				local offset = child.Position - position
				local distance = Vector3.new(offset.X, offset.Y * 0.35, offset.Z).Magnitude
				if distance <= stats.radius then
					table.insert(candidates, { key = key, itemId = itemId, distance = distance })
					parts[key] = child
				end
			end
		end
	end

	local state = suctionStates[player] or Suction.newState()
	suctionStates[player] = state
	local result = Suction.step(
		state,
		candidates,
		stats,
		Items.byId,
		dt,
		math.max(0, stats.capacity - profile.cargo.used)
	)

	local changed = false
	local advanced = false
	for _, done in result.completed do
		local part = parts[done.key]
		if part and part.Parent then
			local outcome = Actions.collect(profile, done.itemId, ctx)
			if outcome then
				changed = true
				advanced = advanced or outcome.tutorialAdvanced
				local at = part.Position
				part:Destroy()
				NetService.effect(player, "pop", at, { itemId = done.itemId })
				if outcome.newDiscovery then
					NetService.notify(
						player,
						"msg.discovery",
						{ itemId = done.itemId, credits = outcome.discoveryBonus }
					)
					NetService.effect(player, "discovery", at, { itemId = done.itemId })
				end
				if #outcome.questsFinished > 0 then
					hint(player, "msg.quest_done", 5)
				end
				if outcome.tankFull then
					if Actions.modifiers(profile, ctx).autoSell then
						autoSell(player, profile, ctx)
					else
						hint(player, "msg.tank_full", 6)
						NetService.effect(player, "tank_full", nil, {})
					end
				end
			end
		end
	end
	if result.full then
		if Actions.notifyTankFull(profile) then
			changed = true
			advanced = true
		end
		if Actions.modifiers(profile, ctx).autoSell then
			autoSell(player, profile, ctx)
			changed = true
		else
			hint(player, "msg.tank_full", 6)
		end
	end
	if result.tooBig then
		hint(player, "msg.too_big", 8)
	end
	if bossHook then
		(bossHook :: any)(player, position, stats, dt)
	end
	if advanced or changed then
		-- 튜토리얼 묶음 보상 + 청소 배지(수집 수·발견 종류)
		Progress.after(player, profile)
	end
	if changed then
		Bus.dirty:fire(player)
	end
end

function CollectService.setBossHook(fn: (Player, Vector3, Types.ShipStats, number) -> ())
	bossHook = fn
end

function CollectService.start()
	for _, zone in Zones.list do
		topUp(zone.id, zone.maxItems)
	end
	task.spawn(function()
		while true do
			task.wait(Tuning.SPAWN_TICK)
			for _, zone in Zones.list do
				topUp(zone.id, Tuning.SPAWN_PER_TICK)
			end
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Tuning.SUCTION_TICK)
			local now = os.clock()
			local dt = now - last
			last = now
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(suctionTick :: any, player, dt)
				if not ok then
					warn("[CollectService] " .. tostring(err))
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		suctionStates[player] = nil
		lastHint[player] = nil
	end)
end

return CollectService
