--!strict
-- 웨이브·적 이동 시뮬레이션 (순수 로직, Roblox 인스턴스 없음).
-- 서버는 고정 스텝으로 step(dt) 를 호출하고, 클라이언트에는 스냅샷만 보낸다.

local Balance = require(script.Parent.Parent.Config.Balance)
local EnemyDefs = require(script.Parent.EnemyDefs)
local ModeDefs = require(script.Parent.ModeDefs)
local Path = require(script.Parent.Path)
local Waves = require(script.Parent.Waves)

local WaveSimulator = {}
WaveSimulator.__index = WaveSimulator

export type Enemy = {
	id: number,
	def: EnemyDefs.EnemyDef,
	hp: number,
	maxHp: number,
	distance: number,
	speed: number,
	slowFactor: number, -- 1 = 정상, 0.5 = 50% 감속
	slowTimer: number,
	alive: boolean,
	wave: number,
	index: number, -- self.enemies 안의 위치 (O(1) 제거용)
	shards: number?, -- 보스: 이미 지급한 조각 볼트 수 (MatchState)
}

export type State = "idle" | "running" | "intermission" | "victory" | "defeat"

export type Event = {
	type: "waveStarted" | "spawn" | "leak" | "waveCleared" | "victory" | "defeat",
	wave: number?,
	enemyId: number?,
	amount: number?,
	early: boolean?,
	cleared: number?,
}

export type Options = {
	path: Path.Path,
	modeId: string,
	intermission: number?,
	autoStart: boolean?,
	maxEnemies: number?,
	firstWaveDelay: number?, -- 첫 웨이브 자동 시작까지 준비 시간 (autoStart 일 때)
	partySize: number?, -- 협동 인원 (적 HP 보정)
}

local MIN_SLOW = 0.3 -- 최대 70% 감속까지만
WaveSimulator.FIRST_WAVE_DELAY = Balance.WAVE.FIRST_DELAY

type SpawnEntry = { t: number, enemy: string, hpMult: number, speedMult: number, wave: number }

type Fields = {
	path: Path.Path,
	modeId: string,
	mode: ModeDefs.ModeDef,
	intermission: number,
	autoStart: boolean,
	maxEnemies: number,
	partyHpMult: number,
	wave: number,
	lastClearedWave: number,
	lives: number,
	maxLives: number,
	state: State,
	timer: number, -- 인터미션 남은 시간
	waveTime: number,
	enemies: { Enemy },
	byId: { [number]: Enemy },
	nextId: number,
	spawnQueue: { SpawnEntry },
	spawnIndex: number,
	currentWave: Waves.Wave?,
	totalKilled: number,
	totalLeaked: number,
	_events: { Event },
}

export type WaveSimulator = typeof(setmetatable({} :: Fields, WaveSimulator))

function WaveSimulator.new(opts: Options): WaveSimulator
	local mode = assert(ModeDefs[opts.modeId], "unknown mode " .. tostring(opts.modeId))
	local autoStart = if opts.autoStart == nil then true else opts.autoStart
	local fields: Fields = {
		path = opts.path,
		modeId = opts.modeId,
		mode = mode,
		intermission = opts.intermission or Balance.WAVE.INTERMISSION,
		autoStart = autoStart,
		maxEnemies = opts.maxEnemies or 300,
		partyHpMult = Waves.partyHpMultiplier(opts.partySize or 1),
		wave = 0,
		lastClearedWave = 0,
		lives = mode.lives,
		maxLives = mode.lives,
		-- 아무도 시작 버튼을 누르지 않아도 준비 시간 후 첫 웨이브가 시작된다 (방치된 매치가 영원히 남지 않게)
		state = if autoStart then "intermission" else "idle",
		timer = if autoStart then opts.firstWaveDelay or WaveSimulator.FIRST_WAVE_DELAY else 0,
		waveTime = 0,
		enemies = {},
		byId = {},
		nextId = 1,
		spawnQueue = {},
		spawnIndex = 1,
		currentWave = nil,
		totalKilled = 0,
		totalLeaked = 0,
		_events = {},
	}
	return setmetatable(fields, WaveSimulator)
end

function WaveSimulator.spawnsPending(self: WaveSimulator): boolean
	return self.spawnIndex <= #self.spawnQueue
end

function WaveSimulator.isOver(self: WaveSimulator): boolean
	return self.state == "victory" or self.state == "defeat"
end

function WaveSimulator.canStartNextWave(self: WaveSimulator): boolean
	if self:isOver() or Waves.isFinal(self.modeId, self.wave) then
		return false
	end
	-- 이전 웨이브 스폰이 모두 끝나야 조기 시작 가능 (스팸 방지)
	return not self:spawnsPending()
end

-- 다음 웨이브 시작. early = 적이 남아 있는 상태에서 조기 시작했는지
function WaveSimulator.startNextWave(self: WaveSimulator): (boolean, boolean)
	if not self:canStartNextWave() then
		return false, false
	end
	local early = self.state == "running"
	self.wave += 1
	local wave = Waves.generate(self.modeId, self.wave)
	-- 남은 큐를 정리하고 새 웨이브 스폰을 시간순으로 적재
	local queue: { SpawnEntry } = {}
	for _, g in wave.groups do
		for i = 0, g.count - 1 do
			table.insert(queue, {
				t = g.delay + i * g.interval,
				enemy = g.enemy,
				hpMult = wave.hpMult * self.partyHpMult,
				speedMult = wave.speedMult,
				wave = self.wave,
			})
		end
	end
	table.sort(queue, function(a, b)
		return a.t < b.t
	end)
	self.spawnQueue = queue
	self.spawnIndex = 1
	self.waveTime = 0
	self.state = "running"
	self.currentWave = wave
	table.insert(self._events, { type = "waveStarted", wave = self.wave, early = early })
	return true, early
end

function WaveSimulator._spawn(self: WaveSimulator, entry: SpawnEntry): Enemy?
	if #self.enemies >= self.maxEnemies then
		return nil
	end
	local def = EnemyDefs.byId[entry.enemy]
	local hp = math.floor(def.hp * entry.hpMult + 0.5)
	local enemy: Enemy = {
		id = self.nextId,
		def = def,
		hp = hp,
		maxHp = hp,
		distance = 0,
		speed = def.speed * entry.speedMult,
		slowFactor = 1,
		slowTimer = 0,
		alive = true,
		wave = entry.wave,
		index = #self.enemies + 1,
	}
	self.nextId += 1
	self.enemies[enemy.index] = enemy
	self.byId[enemy.id] = enemy
	return enemy
end

function WaveSimulator._remove(self: WaveSimulator, enemy: Enemy)
	enemy.alive = false
	self.byId[enemy.id] = nil
	local list = self.enemies
	local i = enemy.index
	if list[i] ~= enemy then
		return
	end
	local last = list[#list]
	list[i] = last
	last.index = i
	list[#list] = nil
end

-- 피해 적용. 반환: (실제 피해량, 처치 여부)
function WaveSimulator.damage(self: WaveSimulator, enemy: Enemy, amount: number): (number, boolean)
	if not enemy.alive or amount <= 0 or self:isOver() then
		return 0, false
	end
	local dealt = math.min(enemy.hp, amount * (1 - enemy.def.armor))
	enemy.hp -= dealt
	if enemy.hp <= 1e-6 then
		self:_remove(enemy)
		self.totalKilled += 1
		return dealt, true
	end
	return dealt, false
end

function WaveSimulator.applySlow(_self: WaveSimulator, enemy: Enemy, factor: number, duration: number)
	if not enemy.alive or enemy.def.slowImmune then
		return
	end
	local f = math.clamp(factor, MIN_SLOW, 1)
	if f <= enemy.slowFactor then
		enemy.slowFactor = f
		enemy.slowTimer = math.max(enemy.slowTimer, duration)
	end
end

function WaveSimulator.positionOf(self: WaveSimulator, enemy: Enemy): Vector3
	return self.path:positionAt(enemy.distance)
end

-- 부활: 패배 상태에서 라이프를 회복하고 진행 재개 (부활 토큰)
function WaveSimulator.revive(self: WaveSimulator, lives: number?): boolean
	if self.state ~= "defeat" then
		return false
	end
	self.lives = math.min(lives or math.ceil(self.maxLives * 0.5), self.maxLives)
	self.state = if self:spawnsPending() or #self.enemies > 0 then "running" else "intermission"
	self.timer = self.intermission
	return true
end

function WaveSimulator.step(self: WaveSimulator, dt: number): { Event }
	local events = self._events
	self._events = {}
	if self:isOver() then
		return events
	end

	if self.state == "intermission" and self.autoStart then
		self.timer -= dt
		if self.timer <= 0 then
			self:startNextWave()
			for _, e in self._events do
				table.insert(events, e)
			end
			self._events = {}
		end
	end

	-- 스폰
	if self.state == "running" then
		self.waveTime += dt
		local queue = self.spawnQueue
		while self.spawnIndex <= #queue and queue[self.spawnIndex].t <= self.waveTime do
			local enemy = self:_spawn(queue[self.spawnIndex])
			if not enemy then
				break -- 상한 도달: 다음 틱에 재시도
			end
			self.spawnIndex += 1
			table.insert(events, { type = "spawn", enemyId = enemy.id })
		end
	end

	-- 이동 / 회복 / 감속 / 골인
	local length = self.path.length
	local list = self.enemies
	local i = 1
	while i <= #list do
		local e: Enemy = list[i]
		if e.slowTimer > 0 then
			e.slowTimer -= dt
			if e.slowTimer <= 0 then
				e.slowFactor = 1
				e.slowTimer = 0
			end
		end
		if e.def.regen > 0 then
			e.hp = math.min(e.maxHp, e.hp + e.def.regen * dt)
		end
		e.distance += e.speed * e.slowFactor * dt
		if e.distance >= length then
			self.lives -= e.def.lifeDamage
			self.totalLeaked += 1
			e.alive = false
			self.byId[e.id] = nil
			local last = list[#list]
			list[i] = last
			last.index = i
			list[#list] = nil
			table.insert(events, { type = "leak", enemyId = e.id, amount = e.def.lifeDamage, wave = e.wave })
		else
			i += 1
		end
	end

	if self.lives <= 0 then
		self.lives = 0
		self.state = "defeat"
		table.insert(events, { type = "defeat", wave = self.wave })
		return events
	end

	-- 웨이브 클리어
	if self.state == "running" and not self:spawnsPending() and #list == 0 then
		local wave: number = self.wave
		local cleared = wave - self.lastClearedWave
		self.lastClearedWave = wave
		table.insert(events, { type = "waveCleared", wave = wave, cleared = cleared })
		if Waves.isFinal(self.modeId, wave) then
			self.state = "victory"
			table.insert(events, { type = "victory", wave = self.wave })
		else
			self.state = "intermission"
			self.timer = self.intermission
		end
	end

	return events
end

return WaveSimulator
