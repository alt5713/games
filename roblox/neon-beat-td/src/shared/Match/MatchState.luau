--!strict
-- 매치 상태 (서버 권위). 웨이브 시뮬레이터 + 유닛 + 플레이어 재화(볼트)를 묶는다.
-- 모든 명령은 (ok, reason) 을 반환하며, 클라이언트 입력은 여기서 최종 검증된다.
-- Roblox API 를 쓰지 않으므로 Lune 에서 그대로 테스트한다.

local ModeDefs = require(script.Parent.Parent.Sim.ModeDefs)
local Placement = require(script.Parent.Parent.Units.Placement)
local Targeting = require(script.Parent.Parent.Units.Targeting)
local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)
local WaveSimulator = require(script.Parent.Parent.Sim.WaveSimulator)
local Waves = require(script.Parent.Parent.Sim.Waves)

local MatchState = {}
MatchState.__index = MatchState

MatchState.MAX_UNITS_PER_PLAYER = 15
MatchState.MAX_VOLTS = 9_999_999
MatchState.REVIVE_WINDOW = 15
MatchState.STEP = 1 / 20
MatchState.ENDLESS_MILESTONE_GEMS = 25

export type LoadoutEntry = { defId: string, evolved: boolean }
export type PlayerInit = { userId: number, loadout: { LoadoutEntry } }

export type Unit = {
	id: number,
	ownerId: number,
	def: UnitDefs.UnitDef,
	evolved: boolean,
	level: number,
	pos: Vector3,
	radius: number,
	targeting: string,
	cooldownLeft: number,
	stats: UnitDefs.LevelStats,
	damageDealt: number,
}

export type PlayerState = {
	userId: number,
	volts: number,
	loadout: { LoadoutEntry },
	kills: number,
	placed: number,
	connected: boolean,
}

export type Status = "playing" | "reviveWindow" | "victory" | "defeat"

export type Options = {
	area: Placement.Area,
	modeId: string,
	players: { PlayerInit },
	intermission: number?,
	maxEnemies: number?,
}

type Fields = {
	area: Placement.Area,
	modeId: string,
	sim: WaveSimulator.WaveSimulator,
	players: { [number]: PlayerState },
	units: { Unit },
	unitsById: { [number]: Unit },
	nextUnitId: number,
	speed: number,
	status: Status,
	reviveTimer: number,
	revivesUsed: number,
	wavesCleared: number,
	elapsed: number,
	_acc: number,
	_events: { any },
}

export type MatchState = typeof(setmetatable({} :: Fields, MatchState))

function MatchState.new(opts: Options): MatchState
	assert(ModeDefs[opts.modeId], "unknown mode")
	local fields: Fields = {
		area = opts.area,
		modeId = opts.modeId,
		sim = WaveSimulator.new({
			path = opts.area.path,
			modeId = opts.modeId,
			intermission = opts.intermission,
			maxEnemies = opts.maxEnemies,
		}),
		players = {},
		units = {},
		unitsById = {},
		nextUnitId = 1,
		speed = 1,
		status = "playing",
		reviveTimer = 0,
		revivesUsed = 0,
		wavesCleared = 0,
		elapsed = 0,
		_acc = 0,
		_events = {},
	}
	local self = setmetatable(fields, MatchState)
	local startVolts = ModeDefs[opts.modeId].startVolts
	for _, p in opts.players do
		self:addPlayer(p.userId, p.loadout, startVolts)
	end
	return self
end

function MatchState.addPlayer(self: MatchState, userId: number, loadout: { LoadoutEntry }, volts: number?)
	if self.players[userId] then
		self.players[userId].connected = true
		return
	end
	self.players[userId] = {
		userId = userId,
		volts = volts or ModeDefs[self.modeId].startVolts,
		loadout = table.clone(loadout),
		kills = 0,
		placed = 0,
		connected = true,
	}
end

function MatchState.removePlayer(self: MatchState, userId: number)
	local p = self.players[userId]
	if p then
		p.connected = false -- 배치된 유닛은 팀을 위해 남겨둔다
	end
end

function MatchState._emit(self: MatchState, event: any)
	table.insert(self._events, event)
end

function MatchState._addVolts(_self: MatchState, p: PlayerState, amount: number)
	p.volts = math.clamp(p.volts + math.floor(amount), 0, MatchState.MAX_VOLTS)
end

function MatchState.isOver(self: MatchState): boolean
	return self.status == "victory" or self.status == "defeat"
end

function MatchState._countOwned(self: MatchState, userId: number, defId: string?): number
	local n = 0
	for _, u in self.units do
		if u.ownerId == userId and (defId == nil or u.def.id == defId) then
			n += 1
		end
	end
	return n
end

-- 명령: 유닛 배치 (slot = 로드아웃 슬롯 번호)
function MatchState.place(self: MatchState, userId: number, slot: any, x: any, z: any): (boolean, any)
	local p = self.players[userId]
	if not p or not p.connected then
		return false, "no_player"
	end
	if self:isOver() then
		return false, "match_over"
	end
	if type(slot) ~= "number" or slot ~= math.floor(slot) then
		return false, "bad_slot"
	end
	local entry = p.loadout[slot]
	if not entry then
		return false, "bad_slot"
	end
	local def = UnitDefs.byId[entry.defId]
	if not def then
		return false, "bad_slot"
	end
	if self:_countOwned(userId) >= MatchState.MAX_UNITS_PER_PLAYER then
		return false, "unit_cap"
	end
	if self:_countOwned(userId, def.id) >= def.placementLimit then
		return false, "placement_limit"
	end
	local cost = def.levels[1].cost
	if p.volts < cost then
		return false, "not_enough"
	end
	local ok, reason = Placement.validate(self.area, self.units :: { any }, x, z, def.radius)
	if not ok then
		return false, reason
	end
	p.volts -= cost
	p.placed += 1
	local unit: Unit = {
		id = self.nextUnitId,
		ownerId = userId,
		def = def,
		evolved = entry.evolved,
		level = 1,
		pos = Vector3.new(x, 0, z),
		radius = def.radius,
		targeting = def.defaultTargeting,
		cooldownLeft = 0,
		stats = UnitDefs.stats(def, 1, entry.evolved),
		damageDealt = 0,
	}
	self.nextUnitId += 1
	table.insert(self.units, unit)
	self.unitsById[unit.id] = unit
	self:_emit({ type = "unitPlaced", unitId = unit.id, ownerId = userId })
	return true, unit
end

local function ownedUnit(self: MatchState, userId: number, unitId: any): (Unit?, string?)
	if type(unitId) ~= "number" then
		return nil, "bad_unit"
	end
	local unit = self.unitsById[unitId]
	if not unit then
		return nil, "bad_unit"
	end
	if unit.ownerId ~= userId then
		return nil, "not_owner"
	end
	return unit, nil
end

function MatchState.upgradeCost(_self: MatchState, unit: Unit): number?
	if unit.level >= UnitDefs.MAX_LEVEL then
		return nil
	end
	return unit.def.levels[unit.level + 1].cost
end

function MatchState.upgrade(self: MatchState, userId: number, unitId: any): (boolean, any)
	local p = self.players[userId]
	if not p or self:isOver() then
		return false, "no_player"
	end
	local unit, err = ownedUnit(self, userId, unitId)
	if not unit then
		return false, err
	end
	local cost = self:upgradeCost(unit)
	if not cost then
		return false, "max_level"
	end
	if p.volts < cost then
		return false, "not_enough"
	end
	p.volts -= cost
	unit.level += 1
	unit.stats = UnitDefs.stats(unit.def, unit.level, unit.evolved)
	self:_emit({ type = "unitUpgraded", unitId = unit.id, level = unit.level })
	return true, unit
end

function MatchState.sell(self: MatchState, userId: number, unitId: any): (boolean, any)
	local p = self.players[userId]
	if not p or self:isOver() then
		return false, "no_player"
	end
	local unit, err = ownedUnit(self, userId, unitId)
	if not unit then
		return false, err
	end
	local refund = UnitDefs.sellValue(unit.def, unit.level)
	self:_addVolts(p, refund)
	self.unitsById[unit.id] = nil
	local i = table.find(self.units, unit)
	if i then
		table.remove(self.units, i)
	end
	self:_emit({ type = "unitSold", unitId = unit.id, refund = refund })
	return true, refund
end

function MatchState.setTargeting(self: MatchState, userId: number, unitId: any, mode: any): (boolean, string?)
	local unit, err = ownedUnit(self, userId, unitId)
	if not unit then
		return false, err
	end
	if not Targeting.isMode(mode) then
		return false, "bad_mode"
	end
	unit.targeting = mode
	return true, nil
end

function MatchState.earlyBonus(self: MatchState): number
	return 20 + 5 * (self.sim.wave + 1)
end

-- 다음 웨이브 조기 시작 (누구나 가능, 적이 남아 있으면 전원에게 보너스)
function MatchState.startWave(self: MatchState, userId: number): (boolean, string?)
	if not self.players[userId] or self.status ~= "playing" then
		return false, "no_player"
	end
	local bonus = self:earlyBonus()
	local ok, early = self.sim:startNextWave()
	if not ok then
		return false, "not_ready"
	end
	if early then
		for _, p in self.players do
			self:_addVolts(p, bonus)
		end
	end
	return true, nil
end

function MatchState.setSpeed(self: MatchState, mult: number)
	self.speed = if mult >= 2 then 2 else 1
end

-- 부활: 패배 직후 REVIVE_WINDOW 초 안에만 가능 (MatchService 가 토큰 소모 후 호출)
function MatchState.canRevive(self: MatchState): boolean
	return self.status == "reviveWindow"
end

function MatchState.revive(self: MatchState): boolean
	if self.status ~= "reviveWindow" then
		return false
	end
	if self.sim:revive() then
		self.status = "playing"
		self.revivesUsed += 1
		self:_emit({ type = "revived", lives = self.sim.lives })
		return true
	end
	return false
end

function MatchState._updateEnemyPositions(self: MatchState)
	local path = self.sim.path
	for _, e in self.sim.enemies do
		(e :: any).pos = path:positionAt(e.distance)
	end
end

function MatchState._unitsStep(self: MatchState, dt: number)
	local sim = self.sim
	local enemies = sim.enemies
	for _, unit in self.units do
		local s = unit.stats
		if s.damage <= 0 then
			continue
		end
		unit.cooldownLeft -= dt
		if unit.cooldownLeft > 0 or #enemies == 0 then
			continue
		end
		local target = Targeting.select(enemies, unit.pos, s.range, unit.targeting)
		if not target then
			unit.cooldownLeft = 0
			continue
		end
		unit.cooldownLeft = s.cooldown
		local victims: { WaveSimulator.Enemy } = if s.splash > 0
			then Targeting.within(enemies, (target :: any).pos, s.splash)
			else { target }
		local owner = self.players[unit.ownerId]
		for _, enemy in victims do
			if s.slow > 0 then
				sim:applySlow(enemy, s.slow, s.slowDuration)
			end
			local dealt, killed = sim:damage(enemy, s.damage)
			unit.damageDealt += dealt
			if killed and owner then
				self:_addVolts(owner, enemy.def.reward)
				owner.kills += 1
			end
		end
		self:_emit({ type = "attack", unitId = unit.id, targetId = target.id })
	end
end

function MatchState._onWaveCleared(self: MatchState, event: WaveSimulator.Event)
	local cleared = event.cleared or 1
	local lastWave = event.wave or self.sim.wave
	self.wavesCleared += cleared
	local bonus = 0
	for w = lastWave - cleared + 1, lastWave do
		bonus += Waves.generate(self.modeId, w).clearBonus
	end
	for _, p in self.players do
		self:_addVolts(p, bonus)
	end
	-- 농장형 유닛 수입
	for _, unit in self.units do
		if unit.stats.income > 0 then
			local owner = self.players[unit.ownerId]
			if owner then
				self:_addVolts(owner, unit.stats.income * cleared)
			end
		end
	end
end

function MatchState._fixedStep(self: MatchState, dt: number)
	self.elapsed += dt
	if self.status ~= "playing" then
		return
	end
	local events = self.sim:step(dt)
	self:_updateEnemyPositions()
	for _, e in events do
		if e.type == "waveCleared" then
			self:_onWaveCleared(e)
		elseif e.type == "victory" then
			self.status = "victory"
			self:_emit({ type = "matchOver", victory = true })
		elseif e.type == "defeat" then
			self.status = "reviveWindow"
			self.reviveTimer = MatchState.REVIVE_WINDOW
		end
		if e.type ~= "spawn" then
			self:_emit(e)
		end
	end
	if self.status == "playing" then
		self:_unitsStep(dt)
	end
end

-- 실시간 dt 를 받아 고정 스텝으로 쪼개 실행. 반환: 이번 호출 동안의 이벤트
function MatchState.tick(self: MatchState, realDt: number): { any }
	if self.status == "reviveWindow" then
		-- 부활 대기는 배속과 무관하게 실제 시간으로 센다
		self.reviveTimer -= math.min(realDt, 0.5)
		if self.reviveTimer <= 0 then
			self.status = "defeat"
			self:_emit({ type = "matchOver", victory = false })
		end
		local events = self._events
		self._events = {}
		return events
	end
	self._acc += math.min(realDt, 0.5) * self.speed
	local steps = 0
	while self._acc >= MatchState.STEP - 1e-9 and steps < 20 do
		self._acc -= MatchState.STEP
		self:_fixedStep(MatchState.STEP)
		steps += 1
	end
	local events = self._events
	self._events = {}
	return events
end

-- 매치 결과 보상 (보석). Premium/패스 배율은 서버 서비스에서 곱한다.
function MatchState.resultGems(self: MatchState): number
	local mode = ModeDefs[self.modeId]
	local gems = self.wavesCleared * mode.gemsPerWave
	if self.status == "victory" then
		gems += mode.gemsOnWin
	end
	if mode.totalWaves == nil then
		-- 무한 모드: 10웨이브마다 마일스톤 보너스
		gems += (self.wavesCleared // 10) * MatchState.ENDLESS_MILESTONE_GEMS
	end
	return gems
end

return MatchState
