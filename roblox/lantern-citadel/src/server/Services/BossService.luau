--!strict
--[[
	보스전 "태엽 파수꾼"(서버 권한).
	  입장  : 대기실의 빛의 장막에서 "지나기" → 파티(주인 + 도우미 최대 2명) 전원이 아레나 안으로 이동, 장막 잠금
	          보스 체력은 인원수로 늘어나고(Party.bossHpScale), 오늘의 태엽 변형(TimeAttack)이 적용된다.
	  진행  : BossBrain 이 텔레그래프 → 판정 → 빈틈을 만들고, 여기서 바닥 표시·모델 포즈·판정(queueHit)을 한다.
	  2페이즈: 체력 절반 → 무적 연출(태엽 감기, 별빛 핵 드러남, 아레나 등불 색 변화, 화면 흔들림 신호) → 밀어내기 파동
	  끝    : 보스가 쓰러지면 참가자 보상 + 혼자 깬 기록은 일일 순위로. 참가자가 모두 쓰러지거나 나가면 보스는 처음으로.
	클라이언트에는 BossCue 로 이름·예고·전환을 알려 HUD 가 크게 보여 준다.

	상태 동기화(폴리싱):
	  - 보스전마다 fightId 를 새로 만들고 모든 BossCue·모델 속성(LC_FightId)에 싣는다.
	    클라이언트는 지금 보스전이 아닌 신호(늦게 도착한 예고 등)를 버린다.
	  - 끝날 때(승리·전멸·전원 이탈) 들어왔던 모든 사람(participants)에게 "end" 신호 + StateSync 를 보낸다.
	    → 쓰러져서 먼저 빠진 사람의 화면에 보스 체력 막대·예고 글자가 남지 않는다.
	  - RequestSync·접속 때 syncFor(player)로 지금 보스 상태(페이즈·체력·참가 여부)를 다시 보낸다.
	협동 보상은 Rewards 장부로 보스전·사람마다 한 번만, 실제로 싸운 도우미에게만 준다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local Fx = require(script.Parent.Parent.Render.Fx)
local MonetizationService = require(script.Parent.MonetizationService)
local Models = require(script.Parent.Parent.Render.Models)
local NetService = require(script.Parent.NetService)
local PartyService = require(script.Parent.PartyService)
local Telegraph = require(script.Parent.Parent.Render.Telegraph)
local WorldService = require(script.Parent.WorldService)

local Shared = ReplicatedStorage.Shared
local FeelConfig = require(Shared.Game.Config.Feel)
local Account = require(Shared.Game.Account)
local BossBrain = require(Shared.Enemies.BossBrain)
local BossDefs = require(Shared.Enemies.BossDefs)
local Embers = require(Shared.Game.Embers)
local Geometry = require(Shared.Combat.Geometry)
local Layout = require(Shared.Game.Layout)
local Moves = require(Shared.Combat.Moves)
local Party = require(Shared.Game.Party)
local Rewards = require(Shared.Game.Rewards)
local TimeAttack = require(Shared.Game.TimeAttack)
local Tuning = require(Shared.Game.Config.Tuning)

local BossService = {}

BossService.REWARD_EMBERS = Tuning.BOSS_REWARD_EMBERS
BossService.RESET_AFTER_WIN = 12

type Fight = {
	id: string,
	host: Player,
	members: { Player }, -- 지금 아레나에서 싸우는 사람
	participants: { Player }, -- 들어왔던 모든 사람(끝 신호용)
	damageBy: { [Player]: number },
	run: TimeAttack.Run,
	modifier: TimeAttack.Modifier,
	day: number,
}

local brain: BossBrain.Brain
local model: Model
local fight: Fight? = nil
local wonAt: number? = nil
local windupMark: Model? = nil
local lastPose = 0
local spin = 0
local fightCounter = 0
local inDuel: (Player) -> boolean = function(_player: Player)
	return false
end
local ledger = Rewards.newLedger()

local GLOW = {
	idle = Color3.fromRGB(255, 220, 140),
	yellow = Color3.fromRGB(255, 214, 70),
	red = Color3.fromRGB(255, 70, 60),
	stagger = Color3.fromRGB(140, 200, 255),
	phase2 = Color3.fromRGB(255, 140, 90),
}

local function members(): { Player }
	return if fight then (fight :: Fight).members else {}
end

local function isMember(player: Player): boolean
	return fight ~= nil and table.find((fight :: Fight).members, player) ~= nil
end

-- 결투 중인지 알려 주는 함수(DuelService 가 넣는다 — 순환 require 방지)
function BossService.setDuelCheck(fn: (Player) -> boolean)
	inDuel = fn
end

function BossService.inFight(player: Player): boolean
	return isMember(player)
end

function BossService.brain(): BossBrain.Brain
	return brain
end

function BossService.fight(): Fight?
	return fight
end

local function cue(kind: string, data: { [string]: any }?)
	local payload = data or {}
	payload.kind = kind
	payload.fightId = if fight then (fight :: Fight).id else nil
	NetService.fireList(members(), "BossCue", payload)
end

-- 지금 보스 상태를 한 사람에게 보낸다(접속·RequestSync·보스전에서 빠짐)
function BossService.syncFor(player: Player)
	local current = fight
	NetService.fire(player, "BossCue", {
		kind = "sync",
		fightId = if current then (current :: Fight).id else nil,
		inFight = isMember(player),
		phase = brain.phase,
		hp = math.ceil(brain.body.hp),
		maxHp = brain.body.maxHp,
		state = brain.state,
	})
end

local function syncAttributes()
	model:SetAttribute("LC_HP", math.ceil(brain.body.hp))
	model:SetAttribute("LC_MaxHP", brain.body.maxHp)
	model:SetAttribute("LC_Phase", brain.phase)
	model:SetAttribute("LC_State", brain.state)
	model:SetAttribute("LC_Targetable", BossBrain.isActive(brain))
	model:SetAttribute("LC_FightId", if fight then (fight :: Fight).id else "")
end

local function poseNow(now: number, dt: number)
	if now - lastPose < 1 / 30 and brain.state ~= "active" then
		return
	end
	lastPose = now
	local base = CFrame.new(brain.x, Layout.arena.y + 6, brain.z) * CFrame.Angles(0, brain.yaw, 0)
	local state = brain.state
	local elapsed = now - brain.stateStart
	local span = math.max(0.01, brain.stateEnd - brain.stateStart)
	local alpha = math.clamp(elapsed / span, 0, 1)
	spin += dt * (if brain.phase >= 2 then 4 else 1.5)
	local extra: { [string]: CFrame } = {
		BackGear = CFrame.new(0, 1.5, 2.6) * CFrame.Angles(0, 0, spin) * CFrame.new(0, -1.5, -2.6),
	}
	local armSwing = 0
	if state == "windup" then
		armSwing = -alpha * math.rad(120)
	elseif state == "active" then
		armSwing = math.rad(-120) + alpha * math.rad(220)
	elseif state == "recover" then
		armSwing = math.rad(100) * (1 - alpha)
	end
	local armL = CFrame.new(-4, 2, 0) * CFrame.Angles(armSwing, 0, 0) * CFrame.new(4, -2, 0)
	local armR = CFrame.new(4, 2, 0) * CFrame.Angles(armSwing, 0, 0) * CFrame.new(-4, -2, 0)
	extra.ArmL, extra.WeightL, extra.ArmR, extra.WeightR = armL, armL, armR, armR
	if state == "stagger" then
		extra.Body = CFrame.Angles(math.rad(-12), 0, 0)
		extra.Head = CFrame.Angles(math.rad(-20), 0, 0)
	elseif state == "transition" then
		local shake = math.sin(now * 40) * 0.25
		base *= CFrame.new(shake, 0, 0)
	elseif state == "dead" then
		base *= CFrame.new(0, -3, 0) * CFrame.Angles(math.rad(-25), 0, 0)
	end
	Models.pose(model, base, extra)
end

local function aliveTargets(): { BossBrain.Target }
	local list = {}
	for _, player in members() do
		local pos = CombatService.position(player)
		if pos and CombatService.isAlive(player) and Layout.inArena(pos.X, pos.Z) then
			table.insert(list, { id = player, x = pos.X, z = pos.Z, alive = true })
		end
	end
	return list
end

local function resolveHit(hit: BossDefs.Hit, event: BossBrain.Event, now: number, patternKey: string)
	local origins: { { x: number, z: number } } = {}
	if hit.origin == "marks" then
		for _, mark in event.marks or {} do
			table.insert(origins, mark)
		end
	else
		table.insert(origins, { x = event.x or brain.x, z = event.z or brain.z })
	end
	local yaw = event.yaw or brain.yaw
	for _, target in aliveTargets() do
		for _, origin in origins do
			if Geometry.contains(hit.shape, origin.x, origin.z, yaw, target.x, target.z, 1.5) then
				CombatService.queueHit(target.id, hit, brain.x, brain.z, now, function()
					if BossBrain.parried(brain, Clock.now()) then
						cue("parried")
					end
				end, patternKey)
				break
			end
		end
	end
end

local function clearWindupMark()
	if windupMark and windupMark.Parent then
		windupMark:Destroy()
	end
	windupMark = nil
end

local function drawTelegraph(event: BossBrain.Event)
	local pattern = event.pattern :: BossDefs.Pattern
	local duration = event.duration or pattern.windup
	local folder = WorldService.folder("Telegraphs")
	local y = Layout.arena.y
	clearWindupMark()
	-- 패턴의 첫 판정 도형을 보여 준다(여러 판정이면 가장 큰 것까지 같이)
	local shown: { [any]: boolean } = {}
	for _, hit in pattern.hits do
		if shown[hit.shape] then
			continue
		end
		shown[hit.shape] = true
		if hit.origin == "marks" then
			for _, mark in event.marks or {} do
				Telegraph.draw(
					hit.shape,
					Telegraph.base(mark.x, y, mark.z, 0),
					pattern.color,
					duration,
					folder
				)
			end
		else
			local base = Telegraph.base(brain.x, y, brain.z, brain.yaw)
			local mark = Telegraph.draw(hit.shape, base, pattern.color, duration + pattern.active, folder)
			if windupMark == nil then
				windupMark = mark
			end
		end
	end
	Models.setGlow(model, GLOW[pattern.color] or GLOW.yellow)
end

local function finishFight(won: boolean, now: number)
	local current = fight
	if current == nil then
		return
	end
	local f = current :: Fight
	clearWindupMark()
	local paid: { [number]: boolean } = {}
	if won then
		local finishedAt = now
		local ok, tenths, reason = TimeAttack.finish(f.run, finishedAt, true, brain.body.maxHp)
		local list: { Rewards.Member } = {}
		local byUserId: { [number]: Player } = {}
		for _, player in f.members do
			byUserId[player.UserId] = player
			table.insert(list, {
				userId = player.UserId,
				isHost = player == f.host,
				damage = f.damageBy[player] or 0,
			})
		end
		local payouts, skipped =
			Rewards.bossPayouts(ledger, f.id, list, BossService.REWARD_EMBERS, brain.body.maxHp)
		for _, payout in payouts do
			paid[payout.userId] = true
			local player = byUserId[payout.userId]
			local profile = player and DataService.get(player)
			if player and profile then
				local slot = Account.activeSlot(profile)
				local gained = Embers.gain(slot, payout.amount)
				local first = Account.onBossCleared(profile, slot)
				Bus.embersGained:fire(player, gained, "BossReward", Embers.total(slot))
				CombatService.fx(player, "embers", { amount = gained })
				NetService.notify(player, if first then "msg.boss_first_clear" else "msg.boss_clear")
				Bus.dirty:fire(player)
			end
		end
		for _, skip in skipped do
			local player = byUserId[skip.userId]
			if player and skip.reason == "idle" then
				NetService.notify(player, "msg.helper_no_reward")
			end
		end
		local hostProfile = DataService.get(f.host)
		if ok and hostProfile then
			local dailyBest = TimeAttack.recordBest(hostProfile.records, f.day, tenths)
			Bus.bossRun:fire(f.host, tenths, f.day)
			NetService.notify(
				f.host,
				if dailyBest then "msg.daily_best" else "msg.run_time",
				{ time = tenths / 10 }
			)
		elseif reason == "coop" then
			NetService.notify(f.host, "msg.run_coop", { time = tenths / 10 })
		end
		cue("victory", { time = tenths / 10, ranked = ok })
		WorldService.setArenaMood("cleared")
		Fx.burst(
			WorldService.folder("Effects"),
			Vector3.new(brain.x, Layout.arena.y + 6, brain.z),
			Color3.fromRGB(255, 220, 140),
			FeelConfig.PARTICLES.boss_burst
		)
		wonAt = now
	else
		cue("reset")
		BossBrain.reset(brain, 1)
		WorldService.setArenaMood("calm")
		Models.setGlow(model, GLOW.idle)
		local core = model:FindFirstChild("Core") :: BasePart?
		if core then
			core.Transparency = 1
		end
	end
	fight = nil
	WorldService.setFogBusy(false)
	syncAttributes()
	-- 들어왔던 모든 사람에게 끝 신호 + 상태 다시 보내기(먼저 쓰러져 빠진 사람 포함)
	for _, player in f.participants do
		if player.Parent ~= nil then
			-- 분석: 보상을 받은(실제로 함께 이긴) 사람만 성공, 나간 사람은 기록하지 않음
			Bus.bossFight:fire(player, if won and paid[player.UserId] then "complete" else "fail")
			NetService.fire(player, "BossCue", { kind = "end", fightId = f.id, won = won })
			Bus.dirty:fire(player)
		end
	end
end

local function handleEvents(events: { BossBrain.Event }, now: number)
	for _, event in events do
		local kind = event.kind
		if kind == "intro" then
			cue("intro", { name = "boss.name", duration = event.duration })
		elseif kind == "telegraph" then
			local pattern = event.pattern :: BossDefs.Pattern
			drawTelegraph(event)
			cue("telegraph", { pattern = pattern.key, color = pattern.color, duration = event.duration })
		elseif kind == "imminent" then
			local pattern = event.pattern :: BossDefs.Pattern
			cue("imminent", { pattern = pattern.key, color = pattern.color, duration = event.duration })
		elseif kind == "hit" then
			local pattern = event.pattern :: BossDefs.Pattern
			resolveHit(event.hit :: BossDefs.Hit, event, now, pattern.key)
		elseif kind == "recover" then
			clearWindupMark()
			Models.setGlow(model, if brain.phase >= 2 then GLOW.phase2 else GLOW.idle)
			cue("opening", { duration = event.duration })
		elseif kind == "stagger" then
			clearWindupMark()
			Models.setGlow(model, GLOW.stagger)
			cue("stagger", { reason = event.reason, duration = event.duration })
		elseif kind == "transition" then
			clearWindupMark()
			Models.setGlow(model, GLOW.phase2)
			WorldService.setArenaMood("phase2")
			local core = model:FindFirstChild("Core") :: BasePart?
			if core then
				core.Transparency = 0
			end
			cue("transition", { duration = event.duration })
			Telegraph.draw(
				BossDefs.transitionPulse.shape,
				Telegraph.base(brain.x, Layout.arena.y, brain.z, 0),
				"yellow",
				event.duration or BossDefs.TRANSITION_TIME,
				WorldService.folder("Telegraphs")
			)
		elseif kind == "pulse" then
			Fx.ring(
				WorldService.folder("Effects"),
				Vector3.new(brain.x, Layout.arena.y + 0.5, brain.z),
				GLOW.phase2,
				(BossDefs.transitionPulse.shape.radius or 14)
			)
			resolveHit(event.hit :: BossDefs.Hit, event, now, "overwind_pulse")
		elseif kind == "phase2" then
			cue("phase2")
		elseif kind == "dead" then
			finishFight(true, now)
		end
	end
end

-- 빛의 장막: 파티 전체로 보스전을 시작한다.
function BossService.tryEnter(player: Player): (boolean, string?)
	if fight ~= nil then
		return false, "busy"
	end
	if wonAt ~= nil then
		return false, "resetting"
	end
	if not CombatService.isAlive(player) then
		return false, "dead"
	end
	if inDuel(player) then
		return false, "duel"
	end
	local hostId = Party.hostOf(PartyService.registry(), player)
	local host = if typeof(hostId) == "Instance" then hostId :: Player else player
	local list: { Player } = {}
	for _, member in PartyService.members(host) do
		if CombatService.isAlive(member) and not inDuel(member) then
			table.insert(list, member)
		end
	end
	if table.find(list, player) == nil then
		table.insert(list, player)
	end
	local now = Clock.now()
	local day = TimeAttack.dayIndex(Clock.wall())
	local modifier = TimeAttack.modifierFor(day)
	brain = BossBrain.new({
		x = Layout.arena.x + Layout.bossHome.x,
		z = Layout.bossHome.z,
		yaw = Layout.bossHome.yaw,
		seed = TimeAttack.seedFor(day), -- 같은 날은 패턴 순서가 같다(순위 공정성)
		hpScale = Party.bossHpScale(#list),
		windupScale = modifier.windupScale,
		speedScale = modifier.speedScale,
		poiseScale = modifier.poiseScale,
		phase2At = modifier.phase2At,
	})
	fightCounter += 1
	fight = {
		id = tostring(fightCounter),
		host = host,
		members = list,
		participants = table.clone(list),
		damageBy = {},
		run = TimeAttack.start(day, now, #list),
		modifier = modifier,
		day = day,
	}
	WorldService.setFogBusy(true)
	WorldService.setArenaMood("calm")
	for index, member in list do
		local offset = (index - (#list + 1) / 2) * 4
		local e = Layout.arenaEntry
		CombatService.teleport(member, CFrame.new(e.x + offset, e.y + 3, e.z) * CFrame.Angles(0, math.pi, 0))
		Bus.dirty:fire(member)
	end
	BossBrain.wake(brain, now)
	cue("start", { modifier = modifier.key, members = #list, solo = #list == 1 })
	for _, member in list do
		Bus.bossFight:fire(member, "start")
	end
	syncAttributes()
	return true, nil
end

-- 플레이어 공격이 보스에 닿음
local function onPlayerHit(_key: any, move: Moves.Move, player: Player, now: number)
	if not isMember(player) then
		return
	end
	local result = BossBrain.damage(brain, move.damage, move.poise, now)
	local current = fight
	if current and result.dealt > 0 then
		local damageBy = (current :: Fight).damageBy
		damageBy[player] = (damageBy[player] or 0) + result.dealt
	end
	if result.dealt > 0 then
		CombatService.fx(player, if result.critical then "crit" else "dealt", {
			amount = result.dealt,
			broke = result.broke,
			boss = true,
		})
	elseif brain.body.invulnerable then
		CombatService.fx(player, "immune")
	end
	handleEvents(brain.events, now)
	brain.events = {}
	syncAttributes()
end

function BossService.step(now: number, dt: number)
	if fight ~= nil then
		local targets = aliveTargets()
		if #targets == 0 then
			finishFight(false, now)
		else
			local events = BossBrain.step(brain, now, dt, targets)
			handleEvents(events, now)
			if windupMark and brain.state == "windup" then
				Telegraph.moveTo(
					windupMark :: Model,
					Telegraph.base(brain.x, Layout.arena.y, brain.z, brain.yaw)
				)
			end
		end
		syncAttributes()
	elseif wonAt ~= nil and now - (wonAt :: number) >= BossService.RESET_AFTER_WIN then
		wonAt = nil
		BossBrain.reset(brain, 1)
		WorldService.setArenaMood("calm")
		Models.setGlow(model, GLOW.idle)
		local core = model:FindFirstChild("Core") :: BasePart?
		if core then
			core.Transparency = 1
		end
		syncAttributes()
	end
	poseNow(now, dt)
end

function BossService.init()
	model = Models.boss("ClockworkWarden")
	model:SetAttribute("LC_Name", "boss.name")
	model.Parent = WorldService.folder("Boss")
	brain = BossBrain.new({
		x = Layout.arena.x + Layout.bossHome.x,
		z = Layout.bossHome.z,
		yaw = Layout.bossHome.yaw,
	})
	syncAttributes()
	poseNow(1, 0)
end

local function leaveFight(player: Player)
	local current = fight
	if current == nil then
		return
	end
	local index = table.find((current :: Fight).members, player)
	if index then
		table.remove((current :: Fight).members, index)
	end
end

function BossService.start()
	CombatService.addTargetSource("boss", {
		list = function(_attacker: Player)
			if fight == nil or not BossBrain.isActive(brain) then
				return {}
			end
			return {
				{
					key = "boss",
					x = brain.x,
					y = Layout.arena.y + 5,
					z = brain.z,
					radius = BossDefs.BODY_RADIUS,
				},
			}
		end,
		hit = onPlayerHit,
	})
	MonetizationService.setBusyCheck(BossService.inFight)
	PartyService.setFightCheck(BossService.inFight)

	WorldService.prompt("fog").Triggered:Connect(function(player: Player)
		local ok, reason = BossService.tryEnter(player)
		if not ok then
			NetService.notify(player, "err.boss_" .. tostring(reason))
		end
	end)
	WorldService.prompt("exit").Triggered:Connect(function(player: Player)
		if fight ~= nil then
			return
		end
		local r = Layout.antechamberReturn
		CombatService.teleport(player, CFrame.new(r.x, r.y + 3, r.z))
	end)
	Bus.playerDied:connect(function(player: Player)
		if isMember(player) then
			leaveFight(player)
			BossService.syncFor(player)
			Bus.dirty:fire(player)
		end
	end)
	Bus.profileLoaded:connect(BossService.syncFor)
	Players.PlayerRemoving:Connect(leaveFight)
end

return BossService
