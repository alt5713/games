--!strict
--[[
	성채 구간 잡몹 3종(6마리). MobBrain 이 위치·상태를 정하고, 여기서는 모델을 옮기고 공격을 판정한다.
	  - 텔레그래프: 바닥 표시 + 눈 색(노랑)
	  - 판정: 서버가 몹 공격 도형 안의 플레이어를 찾아 CombatService.queueHit (구르기·패리·가드는 거기서)
	  - 쓰러지면 불씨 조각으로 흩어지고, 최근 20초 안에 때린 플레이어에게 불씨를 준다.
	  - 누가 등불에서 쉬면 싸우는 중이 아닌 몹은 처음 자리로 돌아온다(죽은 몹도 부활).
	  - 중간 보스(풍향계 기사, def.miniBoss): 패턴 4개. 가까이서 싸우는 사람에게 예고 문구·"지금!" 신호(BossCue,
	    fightId 없음)를 보내고, 모델 속성 LC_MiniBoss·LC_Engaged 로 HUD 가 체력 막대를 보여 준다.
	    쉴 때마다 다시 나타나는 반복 등장 보스이며, 슬롯마다 첫 처치에만 보너스 불씨 + 외형(바람결 불꽃).
	플레이어 공격 대상(TargetSource)으로 CombatService 에 등록된다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local Fx = require(script.Parent.Parent.Render.Fx)
local Models = require(script.Parent.Parent.Render.Models)
local Telegraph = require(script.Parent.Parent.Render.Telegraph)
local WorldService = require(script.Parent.WorldService)

local Shared = ReplicatedStorage.Shared
local Account = require(Shared.Game.Account)
local Embers = require(Shared.Game.Embers)
local Geometry = require(Shared.Combat.Geometry)
local Layout = require(Shared.Game.Layout)
local MobBrain = require(Shared.Enemies.MobBrain)
local MobDefs = require(Shared.Enemies.MobDefs)
local Moves = require(Shared.Combat.Moves)
local NetService = require(script.Parent.NetService)
local Tuning = require(Shared.Game.Config.Tuning)

local EnemyService = {}

type Entry = {
	mob: MobBrain.Mob,
	model: Model,
	floorY: number,
	visible: boolean,
}

local entries: { Entry } = {}
local byId: { [string]: Entry } = {}

local REWARD_WINDOW = 20
local HEIGHT_REACH = 6
local IDLE_GLOW = Color3.fromRGB(255, 220, 140)
local ATTACK_GLOW = Color3.fromRGB(255, 214, 70)
local RED_GLOW = Color3.fromRGB(255, 70, 60)

local function baseCFrame(entry: Entry): CFrame
	local mob = entry.mob
	local y = Layout.floorY(mob.x, mob.z) + mob.def.hover
	local rootPart = entry.model.PrimaryPart :: BasePart
	return CFrame.new(mob.x, y + rootPart.Size.Y / 2, mob.z) * CFrame.Angles(0, mob.yaw, 0)
end

local function place(entry: Entry, now: number)
	local extra: { [string]: CFrame }? = nil
	if entry.mob.def.key == "ember_moth" then
		local flap = math.sin(now * 14) * 0.5
		extra = { WingL = CFrame.Angles(0, 0, flap), WingR = CFrame.Angles(0, 0, -flap) }
	elseif entry.mob.state == "windup" then
		extra = { Arm = CFrame.new(0, 0.8, 0.6) * CFrame.Angles(math.rad(-30), 0, 0) }
	elseif entry.mob.state == "active" then
		extra = { Arm = CFrame.new(0, 0, -0.8) * CFrame.Angles(math.rad(20), 0, 0) }
	elseif entry.mob.state == "stagger" then
		extra = { Body = CFrame.Angles(math.rad(-15), 0, 0), Head = CFrame.Angles(math.rad(-20), 0, 0) }
	end
	Models.pose(entry.model, baseCFrame(entry), extra)
	entry.model:SetAttribute("LC_HP", math.ceil(entry.mob.body.hp))
	if entry.mob.def.miniBoss then
		local s = entry.mob.state
		entry.model:SetAttribute("LC_Engaged", s ~= "idle" and s ~= "dead" and s ~= "return")
	end
end

local function setVisible(entry: Entry, visible: boolean)
	if entry.visible == visible then
		return
	end
	entry.visible = visible
	Models.setVisible(entry.model, visible)
	entry.model:SetAttribute("LC_Targetable", visible)
end

local function playersNear(entry: Entry): { any }
	local list = {}
	local mob = entry.mob
	local mobY = Layout.floorY(mob.x, mob.z)
	local reach = mob.def.leashRange + 10
	for _, target in CombatService.targets() do
		local dx, dz = target.x - mob.x, target.z - mob.z
		if math.abs(target.y - mobY) < 14 and dx * dx + dz * dz <= reach * reach then
			table.insert(list, target)
		end
	end
	return list
end

local function reward(entry: Entry, now: number)
	local def = entry.mob.def
	for attacker, at in entry.mob.lastHitBy do
		-- 중간 보스는 한 대만 치고 보상을 챙기지 못하게 최소 피해(보스 협동 규칙과 같은 비율)를 요구한다
		local fought = not def.miniBoss
			or (entry.mob.damageBy[attacker] or 0) >= def.hp * Tuning.HELPER_MIN_DAMAGE_RATIO
		if typeof(attacker) == "Instance" and now - at <= REWARD_WINDOW and fought then
			local player = attacker :: Player
			local profile = DataService.get(player)
			if profile then
				local slot = Account.activeSlot(profile)
				local amount = def.embers
				if def.miniBoss then
					local first = Account.onMidbossCleared(profile, slot)
					if first then
						amount += def.firstClearEmbers or 0
					end
					NetService.notify(
						player,
						if first then "msg.midboss_first_clear" else "msg.midboss_clear"
					)
					Bus.midbossCleared:fire(player, first)
				end
				local gained = Embers.gain(slot, amount)
				CombatService.fx(player, "embers", { amount = gained })
				Bus.mobKilled:fire(player, def.key)
				if def.miniBoss then
					Bus.embersGained:fire(player, gained, "MidbossReward", Embers.total(slot))
				end
				Bus.dirty:fire(player)
			end
		end
	end
end

-- 중간 보스와 가까이 싸우는 사람들(예고 문구를 받을 사람)
local function engagedPlayers(entry: Entry): { Player }
	local list = {}
	local mob = entry.mob
	for _, target in CombatService.targets() do
		local dx, dz = target.x - mob.x, target.z - mob.z
		if dx * dx + dz * dz <= 40 * 40 then
			table.insert(list, target.id)
		end
	end
	return list
end

local function resolveMobHit(entry: Entry, event: MobBrain.Event, now: number)
	local hit = event.hit
	if hit == nil then
		return
	end
	local mob = entry.mob
	local mobY = Layout.floorY(mob.x, mob.z) + mob.def.hover
	local origins: { { x: number, z: number } } = {}
	if hit.origin == "marks" then
		for _, mark in event.marks or {} do
			table.insert(origins, mark)
		end
	else
		table.insert(origins, { x = event.x or mob.x, z = event.z or mob.z })
	end
	for _, target in CombatService.targets() do
		if math.abs(target.y - mobY) > HEIGHT_REACH + mob.def.hover then
			continue
		end
		for _, origin in origins do
			if
				Geometry.contains(
					hit.shape,
					origin.x,
					origin.z,
					event.yaw or mob.yaw,
					target.x,
					target.z,
					1.5
				)
			then
				CombatService.queueHit(target.id, hit, mob.x, mob.z, now, function()
					MobBrain.parried(mob, Clock.now())
				end, mob.def.key)
				break
			end
		end
	end
end

local function handleEvents(entry: Entry, events: { MobBrain.Event }, now: number)
	local mob = entry.mob
	for _, event in events do
		if event.kind == "telegraph" then
			local attack = event.attack :: MobDefs.Attack
			Models.setGlow(entry.model, if attack.color == "red" then RED_GLOW else ATTACK_GLOW)
			local floorY = Layout.floorY(mob.x, mob.z)
			local shown: { [any]: boolean } = {}
			for _, hit in attack.hits do
				if shown[hit.shape] then
					continue
				end
				shown[hit.shape] = true
				if hit.origin == "marks" then
					for _, mark in event.marks or {} do
						Telegraph.draw(
							hit.shape,
							Telegraph.base(mark.x, floorY, mark.z, 0),
							attack.color,
							(event.duration or 0.5),
							WorldService.folder("Telegraphs")
						)
					end
				else
					Telegraph.draw(
						hit.shape,
						Telegraph.base(mob.x, floorY, mob.z, mob.yaw),
						attack.color,
						(event.duration or 0.5) + (if #attack.hits > 1 then attack.active else 0),
						WorldService.folder("Telegraphs")
					)
				end
			end
			if mob.def.miniBoss then
				NetService.fireList(engagedPlayers(entry), "BossCue", {
					kind = "telegraph",
					pattern = attack.key,
					color = attack.color,
					duration = event.duration,
					mini = true,
				})
			end
		elseif event.kind == "imminent" then
			local attack = event.attack :: MobDefs.Attack
			NetService.fireList(engagedPlayers(entry), "BossCue", {
				kind = "imminent",
				pattern = attack.key,
				color = attack.color,
				duration = event.duration,
				mini = true,
			})
		elseif event.kind == "hit" then
			resolveMobHit(entry, event, now)
			Models.setGlow(entry.model, IDLE_GLOW)
		elseif event.kind == "dead" then
			local at = (entry.model.PrimaryPart :: BasePart).CFrame.Position
			Fx.burst(WorldService.folder("Effects"), at, Color3.fromRGB(255, 180, 80), 12)
			setVisible(entry, false)
			reward(entry, now)
		elseif event.kind == "stagger" then
			Models.setGlow(entry.model, Color3.fromRGB(140, 200, 255))
		end
	end
end

-- 플레이어 공격이 몹에 닿음(CombatService 가 거리·각도·벽 검사를 끝낸 뒤 부름)
local function onPlayerHit(key: any, move: Moves.Move, player: Player, now: number)
	local entry = byId[key]
	if entry == nil or not MobBrain.isAlive(entry.mob) then
		return
	end
	local result = MobBrain.damage(entry.mob, move.damage, move.poise, now, player)
	if result.dealt > 0 then
		CombatService.fx(player, if result.critical then "crit" else "dealt", {
			amount = result.dealt,
			broke = result.broke,
			killed = result.killed,
		})
	end
	handleEvents(entry, entry.mob.events, now)
	entry.mob.events = {}
end

function EnemyService.init()
	local folder = WorldService.folder("Enemies")
	for _, spawn in Layout.mobs do
		local def = MobDefs.byKey[spawn.kind]
		local mob = MobBrain.new(spawn.id, def, spawn.x, spawn.z, spawn.yaw, spawn.bounds)
		local model = Models.mob(spawn.kind, spawn.id)
		model:SetAttribute("LC_Name", spawn.kind)
		model:SetAttribute("LC_MaxHP", def.hp)
		model:SetAttribute("LC_Targetable", true)
		model:SetAttribute("LC_MiniBoss", def.miniBoss == true)
		model.Parent = folder
		local entry: Entry =
			{ mob = mob, model = model, floorY = Layout.floorY(spawn.x, spawn.z), visible = true }
		table.insert(entries, entry)
		byId[spawn.id] = entry
		place(entry, 0)
	end
end

function EnemyService.resetAll(force: boolean?)
	local now = Clock.now()
	for _, entry in entries do
		if MobBrain.reset(entry.mob, now, force) then
			setVisible(entry, true)
			Models.setGlow(entry.model, IDLE_GLOW)
			place(entry, now)
		end
	end
end

function EnemyService.entries(): { Entry }
	return entries
end

function EnemyService.step(now: number, dt: number)
	for _, entry in entries do
		if not MobBrain.isAlive(entry.mob) then
			continue
		end
		local events = MobBrain.step(entry.mob, now, dt, playersNear(entry))
		handleEvents(entry, events, now)
		if entry.mob.state ~= "dead" then
			place(entry, now)
		end
		if entry.mob.state == "chase" or entry.mob.state == "idle" then
			Models.setGlow(entry.model, IDLE_GLOW)
		end
	end
end

function EnemyService.start()
	CombatService.addTargetSource("mob", {
		list = function(_attacker: Player)
			local list = {}
			for _, entry in entries do
				if MobBrain.isAlive(entry.mob) and entry.mob.state ~= "return" then
					local mob = entry.mob
					table.insert(list, {
						key = mob.id,
						x = mob.x,
						y = Layout.floorY(mob.x, mob.z) + mob.def.hover + 1.5,
						z = mob.z,
						radius = mob.def.bodyRadius,
					})
				end
			end
			return list
		end,
		hit = onPlayerHit,
	})
	Bus.rested:connect(function()
		EnemyService.resetAll(false)
	end)
end

return EnemyService
