--!strict
-- 매치 실행 서비스: MatchState(순수 로직)를 Heartbeat 로 구동하고 원격 입력을 검증해 전달한다.
-- 통합(combined) 서버에서는 여러 매치를 서로 다른 월드 오프셋에 동시에 돌린다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FxBatch = require(ReplicatedStorage.Shared.Net.FxBatch)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local MatchFactory = require(ReplicatedStorage.Shared.Match.MatchFactory)
local ServerTime = require(ReplicatedStorage.Shared.Util.ServerTime)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local RemoteService = require(script.Parent.RemoteService)

local MatchService = {}

export type Deps = {
	getLoadout: (Player) -> { { defId: string, evolved: boolean } },
	hasSpeedPass: (Player) -> boolean,
	consumeRevive: (Player) -> boolean,
	-- 매치 종료 시 남아 있는 플레이어 결과. gems 는 이미 이탈 정산분을 뺀 "이번에 줄 보석"
	onMatchEnd: (
		match: any,
		results: { { player: Player, gems: number, victory: boolean, kills: number } }
	) -> (),
	-- 보석 지급 (보너스 반영 후 실제 지급량 반환). 이탈 정산과 종료 정산이 같은 경로를 쓴다.
	grantGems: ((player: Player, gems: number, reason: string) -> number)?,
	onStat: ((player: Player, stat: string, amount: number) -> ())?,
	buildMap: ((mapId: string, origin: Vector3) -> Instance)?,
	lobbySpawn: Vector3?,
	unitGlow: ((userId: number) -> Color3?)?, -- 소유자가 장착한 외형 색 (표시 전용)
	consumeConfetti: ((Player) -> boolean)?, -- 축하 이펙트 횟수 1 차감 (외형 소모품)
}

local deps: Deps
local matches: { [any]: boolean } = {}
local playerMatch: { [Player]: any } = {}
local freeSlots: { number } = {}
local nextSlot = 1

local MATCH_SPACING = 400
local matchCounter = 0
MatchService.REJOIN_GRACE = 90 -- 초: 이 안에 같은 서버로 돌아오면 매치에 다시 합류

local function toLocal(match: any, x: any, z: any): (any, any)
	if type(x) ~= "number" or type(z) ~= "number" then
		return nil, nil
	end
	return x - match.origin.X, z - match.origin.Z
end

local function unitList(match: any)
	local list = {}
	for _, u in match.state.units do
		table.insert(list, {
			id = u.id,
			ownerId = u.ownerId,
			defId = u.def.id,
			evolved = u.evolved,
			level = u.level,
			x = u.pos.X + match.origin.X,
			z = u.pos.Z + match.origin.Z,
			targeting = u.targeting,
			range = u.stats.range,
			glow = if deps.unitGlow then deps.unitGlow(u.ownerId) else nil,
		})
	end
	return list
end

local function broadcast(match: any, name: string, ...: any)
	for _, player in match.players do
		if player.Parent then
			RemoteService.fire(name, player, ...)
		end
	end
end

local function moveCharacter(player: Player, position: Vector3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = CFrame.new(position)
	end
end

local function sendSnapshot(match: any)
	-- 공통 상태는 매치당 1회 인코딩, 플레이어별 볼트만 따로 보낸다
	local buf = SnapshotCodec.encode(match.state, ServerTime.now())
	for _, player in match.players do
		if player.Parent then
			local p = match.state.players[player.UserId]
			RemoteService.fire("Snapshot", player, buf, if p then p.volts else 0)
		end
	end
end

local function endMatch(match: any)
	if match.ended then
		return
	end
	match.ended = true
	sendSnapshot(match) -- 마지막 상태(패배/승리)를 확실히 전달
	local victory = match.state.status == "victory"
	local results = {}
	local lobby = deps.lobbySpawn or Vector3.new(0, 6, 28)
	for _, player in match.players do
		local ps = match.state.players[player.UserId]
		-- 중간에 나갔다 돌아온 경우 이미 받은 보석은 빼고 정산
		local gems = match.state:claimGems(player.UserId)
		table.insert(
			results,
			{ player = player, gems = gems, victory = victory, kills = if ps then ps.kills else 0 }
		)
		playerMatch[player] = nil
		if player.Parent then
			-- 실제 지급량(2배 보석·Premium 반영)을 결과 화면에 표시
			local granted = if deps.grantGems then deps.grantGems(player, gems, "match_end") else gems
			RemoteService.fire(
				"MatchEvent",
				player,
				{ type = "result", victory = victory, gems = granted, wave = match.state.sim.wave }
			)
			moveCharacter(player, lobby)
		end
	end
	for _, conn in match.connections do
		conn:Disconnect()
	end
	deps.onMatchEnd(match, results)
	matches[match] = nil
	task.delay(8, function()
		if match.map then
			match.map:Destroy()
		end
		table.insert(freeSlots, match.slot) -- 원점 재사용 (좌표가 무한히 커지지 않게)
	end)
end

local function sendStart(match: any, player: Player, loadout: any, rejoined: boolean)
	RemoteService.fire("MatchEvent", player, {
		type = "start",
		mapId = match.mapId,
		modeId = match.modeId,
		origin = { match.origin.X, match.origin.Z },
		totalWaves = match.state.sim.mode.totalWaves,
		loadout = loadout,
		bpm = match.state.bpm,
		rejoined = rejoined,
	})
end

function MatchService.start(players: { Player }, data: { mapId: string, modeId: string, party: { number } })
	local inits = {}
	local party = {}
	for _, player in players do
		if player.Parent and playerMatch[player] == nil then
			table.insert(inits, { userId = player.UserId, loadout = deps.getLoadout(player) })
			table.insert(party, player)
		end
	end
	if #party == 0 then
		return nil
	end
	local slot: number? = table.remove(freeSlots)
	if slot == nil then
		slot = nextSlot
		nextSlot += 1
	end
	assert(slot, "slot")
	local origin = Vector3.new(slot * MATCH_SPACING, 0, 0)
	matchCounter += 1
	local match: any = {
		id = string.format(
			"%s-%d",
			if game.JobId ~= "" then string.sub(game.JobId, 1, 8) else "local",
			matchCounter
		),
		leftAt = {} :: { [number]: number },
		state = MatchFactory.create(data.mapId, data.modeId, inits, { maxEnemies = GameConfig.MAX_ENEMIES }),
		mapId = data.mapId,
		modeId = data.modeId,
		origin = origin,
		slot = slot,
		connections = {} :: { RBXScriptConnection },
		players = party,
		snapshotAcc = 0,
		fx = FxBatch.new(), -- 발사·처치 연출 묶음 (스냅샷과 같은 주기로 전송, 보기 전용)
		unitsDirty = true,
		ended = false,
		map = nil :: Instance?,
	}
	if deps.buildMap then
		match.map = deps.buildMap(data.mapId, origin)
	end
	matches[match] = true
	local spawn = origin + Vector3.new(0, 8, 0)
	for i, player in party do
		playerMatch[player] = match
		moveCharacter(player, spawn)
		-- 매치 중 리셋/사망 후 리스폰하면 다시 매치 맵으로
		table.insert(
			match.connections,
			player.CharacterAdded:Connect(function(character)
				if playerMatch[player] == match then
					local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
					if root then
						root.CFrame = CFrame.new(spawn)
					end
				end
			end)
		)
		-- 로드아웃은 매치 시작 시점으로 고정 → 클라이언트 핫바도 이 목록을 쓴다
		sendStart(match, player, inits[i].loadout, false)
		if deps.onStat then
			deps.onStat(player, "matchStart", 1)
		end
	end
	return match
end

-- 재접속: 같은 서버로 REJOIN_GRACE 안에 돌아온 플레이어를 원래 매치에 다시 넣는다.
-- 볼트·유닛·킬 수는 MatchState 에 그대로 남아 있다. 반환: 합류한 매치 또는 nil
function MatchService.tryRejoin(player: Player): any
	if playerMatch[player] then
		return playerMatch[player]
	end
	local uid = player.UserId
	for match in matches do
		local left = match.leftAt[uid]
		if
			not match.ended
			and left
			and os.clock() - left <= MatchService.REJOIN_GRACE
			and match.state:rejoin(uid)
		then
			match.leftAt[uid] = nil
			table.insert(match.players, player)
			playerMatch[player] = match
			local spawn = match.origin + Vector3.new(0, 8, 0)
			moveCharacter(player, spawn)
			table.insert(
				match.connections,
				player.CharacterAdded:Connect(function(character)
					if playerMatch[player] == match then
						local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
						if root then
							root.CFrame = CFrame.new(spawn)
						end
					end
				end)
			)
			sendStart(match, player, match.state.players[uid].loadout, true)
			match.unitsDirty = true
			return match
		end
	end
	return nil
end

-- 퇴장 처리 (프로필 해제 "전에" 호출됨): 지금까지 클리어한 웨이브 보석을 먼저 지급하고,
-- 유닛은 팀을 위해 남긴다. 모두 나가면 재접속 유예 동안 매치를 멈춰 둔다.
function MatchService.handleLeave(player: Player)
	local match = playerMatch[player]
	if not match then
		return
	end
	playerMatch[player] = nil
	local uid = player.UserId
	match.state:removePlayer(uid)
	local i = table.find(match.players, player)
	if i then
		table.remove(match.players, i)
	end
	if not match.ended then
		local due = match.state:claimGems(uid, true)
		if due > 0 and deps.grantGems then
			deps.grantGems(player, due, "match_leave")
		end
		match.leftAt[uid] = os.clock()
		if #match.players == 0 then
			match.pausedAt = os.clock()
		end
	end
end

local function step(dt: number)
	for match in matches do
		if #match.players == 0 then
			-- 전원 이탈: 유예 시간 동안 멈춰 두고(재접속 대기), 지나면 종료
			if os.clock() - (match.pausedAt or 0) > MatchService.REJOIN_GRACE then
				match.state.status = "defeat"
				endMatch(match)
			end
			continue
		end
		match.pausedAt = nil
		local events = match.state:tick(dt)
		match.fx:absorb(events)
		for _, e in events do
			local t = e.type
			if t == "unitPlaced" or t == "unitUpgraded" or t == "unitSold" then
				match.unitsDirty = true
			elseif t == "waveCleared" then
				broadcast(match, "MatchEvent", { type = "waveCleared", wave = e.wave, bonus = e.bonus or 0 })
				if deps.onStat then
					for _, player in match.players do
						deps.onStat(player, "waves", e.cleared or 1)
						deps.onStat(player, "waveReached", e.wave)
						if match.modeId == "endless" then
							deps.onStat(player, "endlessWave", e.wave)
						end
					end
				end
			elseif
				t == "waveStarted"
				or t == "revived"
				or t == "defeat"
				or t == "hype"
				or t == "waveHalf"
			then
				broadcast(match, "MatchEvent", e)
			end
		end
		match.snapshotAcc += dt
		if match.snapshotAcc >= 1 / GameConfig.SNAPSHOT_RATE then
			match.snapshotAcc = 0
			sendSnapshot(match)
			local fx = match.fx:flush()
			if fx then
				broadcast(match, "MatchEvent", fx)
			end
			if match.unitsDirty then
				match.unitsDirty = false
				broadcast(match, "MatchEvent", { type = "units", units = unitList(match) })
			end
		end
		if match.state:isOver() then
			endMatch(match)
		end
	end
end

local function withMatch(handler: (Player, any, ...any) -> ())
	return function(player: Player, ...)
		local match = playerMatch[player]
		if match and not match.ended then
			handler(player, match, ...)
		end
	end
end

local function notifyFail(player: Player, reason: any)
	if reason == "not_enough" then
		RemoteService.fire("Notify", player, "notify.notEnough")
	elseif reason == "overlap" then
		-- 프리뷰는 통과했는데 서버에서 겹침 = 같은 순간 다른 플레이어가 먼저 배치 (동시 배치 경합)
		RemoteService.fire("Notify", player, "unit.contested")
	elseif reason == "on_path" or reason == "out_of_bounds" or reason == "blocked" then
		RemoteService.fire("Notify", player, "unit.invalid")
	elseif reason == "unit_cap" or reason == "placement_limit" then
		RemoteService.fire("Notify", player, "notify.slotsFull")
	end
end

function MatchService.init(d: Deps)
	deps = d
	RemoteService.on(
		"PlaceUnit",
		withMatch(function(player, match, slot, x, z, req)
			local lx, lz = toLocal(match, x, z)
			local ok, result = match.state:place(player.UserId, slot, lx, lz)
			-- 클라이언트 프리뷰를 정리할 수 있게 결과를 항상 돌려준다 (동시 배치 경합에서 진 쪽도 즉시 알 수 있음)
			RemoteService.fire("MatchEvent", player, {
				type = "placeResult",
				req = req,
				ok = ok,
				reason = if ok then nil else result,
				unitId = if ok then result.id else nil,
			})
			if ok then
				match.unitsDirty = true
				if deps.onStat then
					deps.onStat(player, "place", 1)
				end
			else
				notifyFail(player, result)
			end
		end)
	)
	RemoteService.on(
		"UpgradeUnit",
		withMatch(function(player, match, unitId)
			local ok, reason = match.state:upgrade(player.UserId, unitId)
			if not ok then
				notifyFail(player, reason)
			elseif deps.onStat then
				deps.onStat(player, "upgrade", 1)
			end
		end)
	)
	RemoteService.on(
		"SellUnit",
		withMatch(function(player, match, unitId)
			match.state:sell(player.UserId, unitId)
		end)
	)
	RemoteService.on(
		"SetTargeting",
		withMatch(function(player, match, unitId, mode)
			if match.state:setTargeting(player.UserId, unitId, mode) then
				match.unitsDirty = true
			end
		end)
	)
	RemoteService.on(
		"StartWave",
		withMatch(function(player, match)
			match.state:startWave(player.UserId)
		end)
	)
	RemoteService.on(
		"ToggleSpeed",
		withMatch(function(player, match)
			-- 2배속(편의 패스): 켜기는 패스 소유자만, 끄기는 누구나 (협동 상대에게 강요하지 않도록)
			local turningOn = match.state.speed ~= 2
			if turningOn and not deps.hasSpeedPass(player) then
				RemoteService.fire("Notify", player, "notify.passRequired")
				return
			end
			match.state:setSpeed(if turningOn then 2 else 1)
			broadcast(match, "MatchEvent", { type = "speed", speed = match.state.speed })
		end)
	)
	RemoteService.on(
		"UseConfetti",
		withMatch(function(player, match)
			-- 보기만 하는 이펙트: 매치 전원 화면에 폭죽. 게임 상태에는 아무 영향 없음
			if deps.consumeConfetti and deps.consumeConfetti(player) then
				broadcast(match, "MatchEvent", { type = "confetti", userId = player.UserId })
			end
		end)
	)
	RemoteService.on(
		"BeatTap",
		withMatch(function(player, match, beat)
			-- GetNetworkPing 은 왕복 시간(초) → 단방향은 절반
			local okPing, ping = pcall(function()
				return player:GetNetworkPing()
			end)
			local latency = if okPing and type(ping) == "number" then ping / 2 else 0.05
			local ok, judgement = match.state:beatTap(player.UserId, beat, latency)
			if ok then
				RemoteService.fire("MatchEvent", player, {
					type = "tap",
					beat = beat,
					judgement = judgement,
					hype = match.state.hype.meter,
				})
			end
		end)
	)
	RemoteService.on(
		"UseRevive",
		withMatch(function(player, match)
			if match.state:canRevive() and deps.consumeRevive(player) then
				match.state:revive()
			end
		end)
	)
	-- 퇴장은 MetaService 가 프로필 해제 전에 MatchService.handleLeave 를 호출한다(정산 순서 보장).
	-- 혹시 연결되지 않은 구성에서도 매치가 남지 않도록 마지막 안전망을 둔다.
	Players.PlayerRemoving:Connect(function(player)
		if playerMatch[player] then
			MatchService.handleLeave(player)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

function MatchService.getMatch(player: Player)
	return playerMatch[player]
end

return MatchService
