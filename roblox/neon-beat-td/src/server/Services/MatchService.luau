--!strict
-- 매치 실행 서비스: MatchState(순수 로직)를 Heartbeat 로 구동하고 원격 입력을 검증해 전달한다.
-- 통합(combined) 서버에서는 여러 매치를 서로 다른 월드 오프셋에 동시에 돌린다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local MatchFactory = require(ReplicatedStorage.Shared.Match.MatchFactory)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local RemoteService = require(script.Parent.RemoteService)

local MatchService = {}

export type Deps = {
	getLoadout: (Player) -> { { defId: string, evolved: boolean } },
	hasSpeedPass: (Player) -> boolean,
	consumeRevive: (Player) -> boolean,
	onMatchEnd: (
		match: any,
		results: { { player: Player, gems: number, victory: boolean, kills: number } }
	) -> (),
	onStat: ((player: Player, stat: string, amount: number) -> ())?,
	buildMap: ((mapId: string, origin: Vector3) -> Instance)?,
	applyGemBonuses: ((player: Player, gems: number) -> number)?,
	lobbySpawn: Vector3?,
}

local deps: Deps
local matches: { [any]: boolean } = {}
local playerMatch: { [Player]: any } = {}
local freeSlots: { number } = {}
local nextSlot = 1

local MATCH_SPACING = 400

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
	local buf = SnapshotCodec.encode(match.state)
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
	local gems = match.state:resultGems()
	local results = {}
	local lobby = deps.lobbySpawn or Vector3.new(0, 6, 28)
	for _, player in match.players do
		local ps = match.state.players[player.UserId]
		table.insert(
			results,
			{ player = player, gems = gems, victory = victory, kills = if ps then ps.kills else 0 }
		)
		playerMatch[player] = nil
		if player.Parent then
			-- 실제 지급량(2배 보석·Premium 반영)을 결과 화면에 표시
			local granted = if deps.applyGemBonuses then deps.applyGemBonuses(player, gems) else gems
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
	local match: any = {
		state = MatchFactory.create(data.mapId, data.modeId, inits, { maxEnemies = GameConfig.MAX_ENEMIES }),
		mapId = data.mapId,
		modeId = data.modeId,
		origin = origin,
		slot = slot,
		connections = {} :: { RBXScriptConnection },
		players = party,
		snapshotAcc = 0,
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
		RemoteService.fire("MatchEvent", player, {
			type = "start",
			mapId = data.mapId,
			modeId = data.modeId,
			origin = { origin.X, origin.Z },
			totalWaves = match.state.sim.mode.totalWaves,
			loadout = inits[i].loadout,
		})
	end
	return match
end

local function step(dt: number)
	for match in matches do
		local events = match.state:tick(dt)
		for _, e in events do
			local t = e.type
			if t == "unitPlaced" or t == "unitUpgraded" or t == "unitSold" then
				match.unitsDirty = true
			elseif t == "waveCleared" and deps.onStat then
				for _, player in match.players do
					deps.onStat(player, "waves", e.cleared or 1)
					if match.modeId == "endless" then
						deps.onStat(player, "endlessWave", e.wave)
					end
				end
			elseif t == "waveStarted" or t == "revived" or t == "defeat" then
				broadcast(match, "MatchEvent", e)
			end
		end
		match.snapshotAcc += dt
		if match.snapshotAcc >= 1 / GameConfig.SNAPSHOT_RATE then
			match.snapshotAcc = 0
			sendSnapshot(match)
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
	elseif reason == "on_path" or reason == "overlap" or reason == "out_of_bounds" or reason == "blocked" then
		RemoteService.fire("Notify", player, "unit.invalid")
	elseif reason == "unit_cap" or reason == "placement_limit" then
		RemoteService.fire("Notify", player, "notify.slotsFull")
	end
end

function MatchService.init(d: Deps)
	deps = d
	RemoteService.on(
		"PlaceUnit",
		withMatch(function(player, match, slot, x, z)
			local lx, lz = toLocal(match, x, z)
			local ok, result = match.state:place(player.UserId, slot, lx, lz)
			if ok then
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
			-- 2배속은 게임 패스 소유자만 켤 수 있고, 매치 전체에 적용된다 (협동)
			if not deps.hasSpeedPass(player) then
				RemoteService.fire("Notify", player, "notify.passRequired")
				return
			end
			match.state:setSpeed(if match.state.speed == 2 then 1 else 2)
			broadcast(match, "MatchEvent", { type = "speed", speed = match.state.speed })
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
	Players.PlayerRemoving:Connect(function(player)
		local match = playerMatch[player]
		if match then
			match.state:removePlayer(player.UserId)
			playerMatch[player] = nil
			local i = table.find(match.players, player)
			if i then
				table.remove(match.players, i)
			end
			if #match.players == 0 then
				match.state.status = "defeat"
				endMatch(match)
			end
		end
	end)
	RunService.Heartbeat:Connect(step)
end

function MatchService.getMatch(player: Player)
	return playerMatch[player]
end

return MatchService
