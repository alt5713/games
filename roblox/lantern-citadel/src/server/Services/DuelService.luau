--!strict
--[[
	동의형 결투(PvP) 서버 연결. 규칙은 Game/Duel.luau, 설계는 docs/pvp-consent-design.md.
	  SetPvp(on)          : 결투 신청 받기 켜기/끄기(기본 꺼짐). 신규 유저 보호 조건을 서버가 확인.
	  DuelRequest(userId) : 결투장 안에서 상대에게 신청 → 상대 화면에 신청 카드(Duel 원격)
	  DuelRespond(userId, accept) : 받은 사람이 10초 안에 수락/거절
	결투 판정은 CombatService 의 "duel" 대상 목록으로만 켜진다: 공격자마다 자기 결투 상대 한 명만 보이고,
	둘 다 결투장 원 안 + 싸우는 중일 때만. 피해는 queueHit(지연 보정·구르기·패리·가드 그대로) × PVP_DAMAGE_SCALE.
	결투 중에는 레벨을 같게 맞춘 결투 전용 능력치를 쓰고, 끝나면 둘 다 원래 능력치로 가득 회복된다.
	체력 0 이면 쓰러지지 않고 결투만 끝난다(불씨를 떨어뜨리지 않음). 승패 수만 저장한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossService = require(script.Parent.BossService)
local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)
local PartyService = require(script.Parent.PartyService)

local Shared = ReplicatedStorage.Shared
local Account = require(Shared.Game.Account)
local Duel = require(Shared.Game.Duel)
local Fighter = require(Shared.Combat.Fighter)
local Layout = require(Shared.Game.Layout)
local Moves = require(Shared.Combat.Moves)
local Tuning = require(Shared.Game.Config.Tuning)

local DuelService = {}

local registry = Duel.new()

function DuelService.registry(): Duel.Registry
	return registry
end

local function inRing(player: Player): boolean
	local pos = CombatService.position(player)
	return pos ~= nil and Layout.inDuelRing(pos.X, pos.Z) and not Layout.inSafeZone(pos.X, pos.Z)
end

local function info(player: Player): Duel.Info
	local profile = DataService.get(player)
	local slot = if profile then Account.activeSlot(profile) else nil
	local busy = BossService.inFight(player) or #PartyService.members(player) > 1
	return {
		enabled = profile ~= nil and profile.pvp.enabled,
		playSeconds = DataService.playSeconds(player),
		bossCleared = slot ~= nil and slot.bossCleared,
		level = if slot then slot.level else 1,
		inRing = inRing(player),
		available = profile ~= nil and CombatService.isAlive(player) and not busy,
	}
end

function DuelService.inDuel(player: Player): boolean
	return Duel.matchOf(registry, player) ~= nil
end

local function duelStats(): Fighter.Stats
	return Fighter.statsForLevel(Tuning.PVP_DUEL_LEVEL, Tuning.PVP_DUEL_FLASKS)
end

local function sendState(player: Player, kind: string, data: { [string]: any }?)
	local payload = data or {}
	payload.kind = kind
	NetService.fire(player, "Duel", payload)
end

local function finish(event: Duel.Event)
	local match = event.match
	for _, side in { match.a, match.b } do
		local player = side :: Player
		if player.Parent ~= nil then
			CombatService.restore(player) -- 원래 능력치로 가득
			local profile = DataService.get(player)
			local result = if event.winner == nil
				then "draw"
				elseif event.winner == player then "win"
				else "lose"
			if profile then
				if result == "win" then
					profile.pvp.wins += 1
				elseif result == "lose" then
					profile.pvp.losses += 1
				end
			end
			sendState(player, "end", { result = result, reason = event.reason })
			NetService.notify(player, "msg.duel_" .. result)
			Bus.dirty:fire(player)
		end
	end
end

local function handle(events: { Duel.Event })
	for _, event in events do
		local match = event.match
		if event.kind == "expired" then
			for _, side in { match.a, match.b } do
				local player = side :: Player
				if player.Parent ~= nil then
					sendState(player, "expired")
				end
			end
		elseif event.kind == "fight" then
			for _, side in { match.a, match.b } do
				sendState(side :: Player, "fight")
			end
		elseif event.kind == "finish" then
			finish(event)
		end
	end
end

local function onSetPvp(player: Player, enabled: boolean)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	if enabled then
		local slot = Account.activeSlot(profile)
		local ok, reason = Duel.canEnable(DataService.playSeconds(player), slot.bossCleared)
		if not ok then
			NetService.notify(player, "err.pvp_" .. tostring(reason))
			return
		end
	elseif DuelService.inDuel(player) then
		handle({ Duel.leave(registry, player) :: Duel.Event })
	end
	profile.pvp.enabled = enabled
	NetService.notify(player, if enabled then "msg.pvp_on" else "msg.pvp_off")
	Bus.dirty:fire(player)
end

local function onRequest(player: Player, userId: number)
	local target = Players:GetPlayerByUserId(userId)
	if target == nil then
		NetService.notify(player, "err.duel_target_unavailable")
		return
	end
	local ok, reason = Duel.request(registry, player, target, info(player), info(target), Clock.now())
	if not ok then
		NetService.notify(player, "err.duel_" .. tostring(reason))
		return
	end
	sendState(target, "request", { from = player.UserId, name = player.DisplayName })
	NetService.notify(player, "msg.duel_sent", { name = target.DisplayName })
end

local function onRespond(player: Player, userId: number, accept: boolean)
	local challenger = Players:GetPlayerByUserId(userId)
	if challenger == nil then
		return
	end
	local ok, reason =
		Duel.respond(registry, player, challenger, accept, info(challenger), info(player), Clock.now())
	if not ok then
		NetService.notify(player, "err.duel_" .. tostring(reason))
		return
	end
	if reason == "declined" then
		NetService.notify(challenger, "msg.duel_declined", { name = player.DisplayName })
		return
	end
	for _, side in { challenger, player } do
		CombatService.restore(side, duelStats())
		sendState(side, "countdown", { seconds = Tuning.PVP_COUNTDOWN })
	end
end

-- 결투 상대에게 맞음(CombatService 가 거리·각도·벽 검사를 끝낸 뒤 부름)
local function onDuelHit(key: any, move: Moves.Move, attacker: Player, now: number)
	local victim = Players:GetPlayerByUserId(key)
	if victim == nil or not Duel.canHit(registry, attacker, victim) then
		return
	end
	local from = CombatService.position(attacker)
	if from == nil then
		return
	end
	CombatService.queueHit(
		victim,
		{
			damage = math.max(1, math.floor(move.damage * Tuning.PVP_DAMAGE_SCALE + 0.5)),
			poise = move.poise,
			parryable = true,
			guardable = true,
		},
		from.X,
		from.Z,
		now,
		function()
			-- 쳐내기 당한 공격자는 잠깐 휘청
			local f = CombatService.fighter(attacker)
			if f then
				Fighter.stagger(f, 1.0, Clock.now())
			end
		end,
		"duel"
	)
end

function DuelService.step(now: number, _dt: number)
	if next(registry.matches) == nil then
		return
	end
	handle(Duel.step(registry, now, function(player)
		return inRing(player :: Player)
	end))
end

function DuelService.start()
	CombatService.addTargetSource("duel", {
		list = function(attacker: Player)
			local opponent = Duel.opponent(registry, attacker)
			if opponent == nil or not Duel.canHit(registry, attacker, opponent) then
				return {}
			end
			local target = opponent :: Player
			if not inRing(attacker) or not inRing(target) then
				return {}
			end
			local pos = CombatService.position(target)
			if pos == nil then
				return {}
			end
			return { { key = target.UserId, x = pos.X, y = pos.Y, z = pos.Z, radius = 1.5 } }
		end,
		hit = onDuelHit,
	})
	CombatService.setDuelActive(function(player: Player): boolean
		local match = Duel.matchOf(registry, player)
		return match ~= nil and match.state == "fighting"
	end)
	CombatService.setDuelDefeat(function(loser: Player): boolean
		local event = Duel.defeat(registry, loser)
		if event == nil then
			return false
		end
		handle({ event })
		return true
	end)
	BossService.setDuelCheck(DuelService.inDuel)
	PartyService.setDuelCheck(DuelService.inDuel)
	NetService.on("SetPvp", onSetPvp)
	NetService.on("DuelRequest", onRequest)
	NetService.on("DuelRespond", onRespond)
	Bus.playerDied:connect(function(player: Player)
		local event = Duel.leave(registry, player)
		if event then
			handle({ event })
		end
	end)
	-- 퇴장 저장보다 먼저 승패를 기록한다(Bus.playerLeaving 은 저장 직전에 바로 불림)
	Bus.playerLeaving:connect(function(player: Player)
		local event = Duel.leave(registry, player)
		if event then
			handle({ event })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local event = Duel.leave(registry, player)
		if event then
			handle({ event })
		end
	end)
end

return DuelService
