--!strict
--[[
	채굴: 노드 생성·리스폰, 레이저(압력 게이지) 판정, 광석 조각 생성과 자동 수거.

	서버 권한
	  - 클라이언트는 "이 노드에 레이저 시작"(LaserStart key) / "뗌"(LaserStop) 만 보낸다.
	  - 압력은 서버가 두 요청을 받은 서버 시각 차이로 계산한다(엔진 PressureBreaker).
	    누르고만 있으면 overheatAt 을 넘는 순간 서버가 과열로 끝낸다.
	  - 거리(LASER_RANGE)·탑승·워프 여부·지금 성계는 서버가 검증한 배 위치(ShipService.trustedPosition)로 확인한다.
	  - 깨진 노드는 엔진 NodeField 가 respawnSeconds 뒤 희귀도 가중치(오늘의 광맥 포함)로 다시 만든다.
	  - 조각은 서버 Part 이며, 깬 사람만 FRAGMENT_OWNER_SECONDS 동안 수거할 수 있다(가로채기 방지).
	    수거는 엔진 Suction(A 의 흡입 판정)을 그대로 쓴다. 탑승 중이면 수거 범위 안 조각이 자동으로 실린다.
	해적 드론도 같은 레이저로 쫓아낸다(RaidService 가 setPirateHooks 로 연결).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)
local PlayerContext = require(script.Parent.PlayerContext)
local Progress = require(script.Parent.Progress)
local ShipService = require(script.Parent.ShipService)
local WorldService = require(script.Parent.WorldService)

local Engine = ReplicatedStorage.Shared.Engine
local Day = require(Engine.Util.Day)
local NodeField = require(Engine.Mining.NodeField)
local PressureBreaker = require(Engine.Mining.PressureBreaker)
local Suction = require(Engine.Collect.Suction)
local Game = ReplicatedStorage.Shared.Game
local Actions = require(Game.Actions)
local Items = require(Game.Config.Items)
local Nodes = require(Game.Config.Nodes)
local Sites = require(Game.Config.Sites)
local Tuning = require(Game.Config.Tuning)

local MiningService = {}

export type PirateHooks = {
	isPirate: (key: string) -> boolean,
	position: (key: string) -> Vector3?,
	damage: (player: Player, key: string, dt: number) -> boolean, -- false = 더 이상 대상 아님
}

type NodeEntry = { part: BasePart, siteId: string, nodeId: string }
type Laser = { key: string, kind: "node" | "pirate", startedAt: number }
type Fragment = {
	part: BasePart,
	itemId: string,
	systemId: string,
	owner: number,
	ownerUntil: number,
	expires: number,
}

local rng = Random.new()
local function roll(): number
	return rng:NextNumber()
end

local fields: { [string]: NodeField.Field } = {}
local nodeParts: { [string]: NodeEntry } = {}
local lasers: { [Player]: Laser } = {}
local cooldowns: { [Player]: number } = {}
local fragments: { [string]: Fragment } = {}
local suctionStates: { [Player]: Suction.State } = {}
local lastHint: { [Player]: { [string]: number } } = {}
local pirateHooks: PirateHooks? = nil
local nextFragment = 0

local SHAPES: { [string]: Enum.PartType } = {
	Ball = Enum.PartType.Ball,
	Block = Enum.PartType.Block,
	Cylinder = Enum.PartType.Cylinder,
	Wedge = Enum.PartType.Wedge,
}

local function hint(player: Player, key: string, cooldown: number, args: { [string]: any }?)
	local now = os.clock()
	local map = lastHint[player] or {}
	lastHint[player] = map
	if (map[key] or 0) + cooldown <= now then
		map[key] = now
		NetService.notify(player, key, args)
	end
end

local function setLaserAttribute(player: Player, key: string?)
	local ship = ShipService.get(player)
	if ship then
		ship:SetAttribute("LaserTarget", key)
	end
end

---------------------------------------------------------------- 노드

local function spawnNodePart(siteId: string, slot: NodeField.Slot)
	local node = Nodes.byId[slot.nodeId :: string]
	if node == nil then
		return
	end
	local size = node.size * rng:NextNumber(0.85, 1.15)
	local p = Instance.new("Part")
	p.Name = slot.key
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(size, size * 0.85, size)
	p.Color = Color3.fromRGB(node.color[1], node.color[2], node.color[3])
	-- 재질은 SmoothPlastic(매끈한 바위). 희귀도는 색과 빛(아래)으로 구분한다(Quality Phase 9: Neon/SmoothPlastic 만)
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CFrame = CFrame.new(WorldService.randomSitePoint(siteId, rng))
		* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
	p:SetAttribute("NodeKey", slot.key)
	p:SetAttribute("NodeId", node.id)
	p:SetAttribute("Hardness", node.hardness)
	p:SetAttribute("Rarity", node.rarity)
	p:SetAttribute("SiteId", siteId)
	if node.rarity ~= "common" and node.rarity ~= "uncommon" then
		local glow = Instance.new("PointLight")
		glow.Color = p.Color
		glow.Range = 14
		glow.Brightness = 1.5
		glow.Parent = p
		local sparkle = Instance.new("Sparkles")
		sparkle.SparkleColor = p.Color
		sparkle.Parent = p
	end
	p.Parent = WorldService.nodesFolder(siteId)
	nodeParts[slot.key] = { part = p, siteId = siteId, nodeId = node.id }
end

local function refillNodes()
	local now = os.clock()
	local today = Day.index(os.time())
	for siteId, field in fields do
		for _, slot in NodeField.fill(field, now, roll, Actions.nodeWeights(siteId, today)) do
			spawnNodePart(siteId, slot)
		end
	end
end

local function removeNode(key: string, respawnSeconds: number)
	local entry = nodeParts[key]
	if entry == nil then
		return
	end
	NodeField.breakSlot(fields[entry.siteId], key, os.clock(), respawnSeconds)
	entry.part:Destroy()
	nodeParts[key] = nil
end

---------------------------------------------------------------- 조각

local function countFragments(systemId: string): (number, string?)
	local count, oldestKey, oldest = 0, nil, math.huge
	for key, fragment in fragments do
		if fragment.systemId == systemId then
			count += 1
			if fragment.expires < oldest then
				oldest, oldestKey = fragment.expires, key
			end
		end
	end
	return count, oldestKey
end

local function removeFragment(key: string)
	local fragment = fragments[key]
	if fragment then
		fragment.part:Destroy()
		fragments[key] = nil
	end
end

function MiningService.spawnFragment(
	systemId: string,
	itemId: string,
	position: Vector3,
	owner: number
): BasePart?
	local def = Items.byId[itemId]
	local folder: Folder? = WorldService.fragmentsFolder(systemId)
	if def == nil or folder == nil then
		return nil
	end
	local count, oldestKey = countFragments(systemId)
	if count >= Tuning.MAX_FRAGMENTS_PER_SYSTEM and oldestKey then
		removeFragment(oldestKey)
	end
	nextFragment += 1
	local key = "f" .. nextFragment
	local p = Instance.new("Part")
	p.Name = key
	p.Shape = SHAPES[def.shape] or Enum.PartType.Ball
	p.Size = Vector3.one * def.size
	p.Color = Color3.fromRGB(def.color[1], def.color[2], def.color[3])
	p.Material = if def.rare then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CFrame = CFrame.new(position) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
	p:SetAttribute("ItemId", itemId)
	p:SetAttribute("Key", key)
	p:SetAttribute("Owner", owner)
	p:SetAttribute("Rarity", def.rarity)
	p.Parent = folder
	local now = os.clock()
	fragments[key] = {
		part = p,
		itemId = itemId,
		systemId = systemId,
		owner = owner,
		ownerUntil = now + Tuning.FRAGMENT_OWNER_SECONDS,
		expires = now + Tuning.FRAGMENT_LIFETIME,
	}
	return p
end

local function burst(systemId: string, center: Vector3, yields: { [string]: number }, owner: number)
	for itemId, count in yields do
		for _ = 1, count do
			local offset =
				Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(-1.5, 1.5), rng:NextNumber(-6, 6))
			MiningService.spawnFragment(systemId, itemId, center + offset, owner)
		end
	end
end

---------------------------------------------------------------- 레이저

local function canFire(player: Player): (boolean, string?)
	if not ShipService.isSeated(player) then
		return false, "err.not_seated"
	end
	if ShipService.isWarping(player) then
		return false, "err.warping"
	end
	if (cooldowns[player] or 0) > os.clock() then
		return false, "err.cooling"
	end
	return true, nil
end

local function inRange(player: Player, target: Vector3, extra: number): boolean
	local position = ShipService.trustedPosition(player)
	return position ~= nil and (position - target).Magnitude <= Tuning.LASER_RANGE + extra
end

local function stopLaser(player: Player)
	lasers[player] = nil
	setLaserAttribute(player, nil)
end

-- 노드 레이저를 떼었을 때(또는 과열·대상 사라짐) 판정
local function resolveNode(player: Player, laser: Laser, forcedVerdict: PressureBreaker.Verdict?)
	stopLaser(player)
	local profile = DataService.get(player)
	local entry = nodeParts[laser.key]
	if profile == nil or entry == nil then
		return
	end
	local elapsed = os.clock() - laser.startedAt
	local pressure = PressureBreaker.pressureAt(elapsed, Actions.BREAKER.chargeRate)
	local ctx = PlayerContext.build(player)
	local verdict: PressureBreaker.Verdict
	local yields: { [string]: number } = {}
	if forcedVerdict then
		verdict = forcedVerdict
	elseif not inRange(player, entry.part.Position, entry.part.Size.X * 0.5 + 15) then
		NetService.notify(player, "msg.out_of_range")
		return
	else
		verdict, yields = Actions.mine(profile, entry.nodeId, pressure, ctx, roll)
	end
	NetService.fire(player, "LaserResult", verdict, pressure)
	if verdict == "ok" then
		local node = Nodes.byId[entry.nodeId]
		local site = Sites.byId[entry.siteId]
		local center = entry.part.Position
		removeNode(laser.key, node.respawnSeconds)
		burst(site.system, center, yields, player.UserId)
		NetService.effect(player, "crack", center, { nodeId = node.id })
		Progress.after(player, profile)
		Bus.dirty:fire(player)
	elseif verdict == "too_strong" then
		cooldowns[player] = os.clock() + Tuning.LASER_COOLDOWN
		NetService.effect(player, "overheat", nil, {})
		hint(player, "msg.too_strong", 2)
	elseif verdict == "too_weak" then
		hint(player, "msg.too_weak", 2)
	end
end

local function onLaserStart(player: Player, key: string)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	if lasers[player] then
		stopLaser(player)
	end
	local ok, reason = canFire(player)
	if not ok then
		hint(player, reason :: string, 1.5)
		return
	end
	local hooks = pirateHooks
	if hooks and hooks.isPirate(key) then
		local position = hooks.position(key)
		if position == nil or not inRange(player, position, 10) then
			hint(player, "msg.out_of_range", 2)
			return
		end
		lasers[player] = { key = key, kind = "pirate", startedAt = os.clock() }
		setLaserAttribute(player, key)
		return
	end
	local entry = nodeParts[key]
	if entry == nil or Sites.byId[entry.siteId].system ~= profile.zones.current then
		return
	end
	if not inRange(player, entry.part.Position, entry.part.Size.X * 0.5) then
		hint(player, "msg.out_of_range", 2)
		return
	end
	local _, _, breakable = Actions.laserWindow(profile, entry.nodeId, PlayerContext.build(player))
	if not breakable then
		NetService.fire(player, "LaserResult", "too_hard", 0)
		hint(player, "msg.too_hard", 3)
		return
	end
	lasers[player] = { key = key, kind = "node", startedAt = os.clock() }
	setLaserAttribute(player, key)
end

local function onLaserStop(player: Player)
	local laser = lasers[player]
	if laser == nil then
		return
	end
	if laser.kind == "node" then
		resolveNode(player, laser, nil)
	else
		stopLaser(player)
	end
end

local function laserTick(dt: number)
	for player, laser in lasers do
		if not ShipService.isSeated(player) or ShipService.isWarping(player) then
			stopLaser(player)
		elseif laser.kind == "node" then
			if nodeParts[laser.key] == nil then
				stopLaser(player) -- 다른 사람이 먼저 깼다
			else
				local pressure =
					PressureBreaker.pressureAt(os.clock() - laser.startedAt, Actions.BREAKER.chargeRate)
				if pressure > Actions.BREAKER.overheatAt then
					resolveNode(player, laser, "too_strong")
				end
			end
		else
			local hooks = pirateHooks
			local position = hooks and hooks.position(laser.key)
			if hooks == nil or position == nil then
				stopLaser(player)
			elseif inRange(player, position, 10) then
				if not hooks.damage(player, laser.key, dt) then
					stopLaser(player)
				end
			end
		end
	end
end

---------------------------------------------------------------- 수거(엔진 Suction)

local function scoopTick(player: Player, dt: number)
	local profile = DataService.get(player)
	local position = ShipService.trustedPosition(player)
	if
		profile == nil
		or position == nil
		or not ShipService.isSeated(player)
		or ShipService.isWarping(player)
	then
		suctionStates[player] = nil
		return
	end
	local ctx = PlayerContext.build(player)
	local stats = Actions.stats(profile, ctx)
	local systemId = profile.zones.current
	local now = os.clock()
	local candidates: { Suction.Candidate } = {}
	for key, fragment in fragments do
		if
			fragment.systemId == systemId and (fragment.owner == player.UserId or now >= fragment.ownerUntil)
		then
			local distance = (fragment.part.Position - position).Magnitude
			if distance <= stats.radius then
				table.insert(candidates, { key = key, itemId = fragment.itemId, distance = distance })
			end
		end
	end
	if #candidates == 0 then
		return
	end
	local state = suctionStates[player] or Suction.newState()
	suctionStates[player] = state
	local result = Suction.step(
		state,
		candidates,
		stats,
		Items.byId :: any,
		dt,
		math.max(0, stats.capacity - profile.cargo.used)
	)
	local changed = false
	for _, done in result.completed do
		local fragment = fragments[done.key]
		if fragment then
			local outcome = Actions.collect(profile, done.itemId, ctx)
			if outcome then
				changed = true
				local at = fragment.part.Position
				removeFragment(done.key)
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
				if outcome.cargoFull then
					hint(player, "msg.cargo_full", 6)
					NetService.effect(player, "cargo_full", nil, {})
				end
			end
		end
	end
	if result.full then
		hint(player, "msg.cargo_full", 6)
	end
	if changed then
		Progress.after(player, profile)
		Bus.dirty:fire(player)
	end
end

---------------------------------------------------------------- 연결

function MiningService.setPirateHooks(hooks: PirateHooks)
	pirateHooks = hooks
end

function MiningService.nodeCount(): number
	local n = 0
	for _ in nodeParts do
		n += 1
	end
	return n
end

-- 스모크 테스트용
MiningService._spawnNodePart = spawnNodePart

function MiningService.init()
	for _, site in Sites.list do
		fields[site.id] = NodeField.new(site.id, site.slots, Actions.nodeWeights(site.id, 0))
	end
end

function MiningService.start()
	NetService.on("LaserStart", onLaserStart)
	NetService.on("LaserStop", onLaserStop)
	refillNodes()
	task.spawn(function()
		while true do
			task.wait(Tuning.NODE_TICK)
			refillNodes()
			local now = os.clock()
			for key, fragment in fragments do
				if now >= fragment.expires then
					removeFragment(key)
				end
			end
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Tuning.LASER_TICK)
			local now = os.clock()
			local ok, err = pcall(laserTick :: any, now - last)
			last = now
			if not ok then
				warn("[MiningService] laser " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Tuning.SCOOP_TICK)
			local now = os.clock()
			local dt = now - last
			last = now
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(scoopTick :: any, player, dt)
				if not ok then
					warn("[MiningService] scoop " .. tostring(err))
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lasers[player] = nil
		cooldowns[player] = nil
		suctionStates[player] = nil
		lastHint[player] = nil
	end)
end

return MiningService
