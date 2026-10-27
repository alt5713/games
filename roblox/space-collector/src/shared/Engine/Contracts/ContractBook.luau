--!strict
--[[
	[C 확장 구현] 화물 운송 계약(퀘스트).

	종류
	  deliver: from 정거장에서 계약 화물(전용 아이템)을 실어 to 정거장에 내린다.
	  supply : 직접 캐거나 산 물건 amount 개를 to 정거장에 납품한다.
	규칙
	  - 동시에 maxActive 개까지. 같은 계약은 끝낸 뒤 cooldownSeconds 가 지나야 다시 받을 수 있다.
	  - 실패 벌칙 없음(아동 대상). 포기하면 실었던 계약 화물만 내린다.
	  - bonusWithin 초 안에 끝내면 보상 +bonusRatio (빠른 배달 보너스, 실패는 없음).
	화물 싣기·내리기는 게임이 넘겨준 콜백으로 한다(엔진은 화물칸 구조를 몰라도 됨).
]]

export type Kind = "deliver" | "supply"

export type ContractDef = {
	id: string,
	kind: Kind,
	itemId: string,
	amount: number,
	from: string?, -- deliver: 화물을 싣는 정거장
	to: string, -- 내리는(납품하는) 정거장
	reward: number,
	cooldownSeconds: number,
	requiresZones: { string }?, -- 열려 있어야 하는 구역
	bonusWithin: number?,
}

export type Active = { acceptedAt: number }

export type State = {
	active: { [string]: Active },
	lastDone: { [string]: number },
	completed: number,
}

export type Context = {
	now: number,
	stationId: string?, -- 지금 정박한 정거장(없으면 nil)
	unlocked: { [string]: boolean },
	maxActive: number,
}

export type Reason =
	"ok"
	| "unknown"
	| "active"
	| "not_active"
	| "cooldown"
	| "wrong_station"
	| "locked"
	| "full"
	| "no_space"
	| "missing_cargo"

local ContractBook = {}

ContractBook.BONUS_RATIO = 0.25

function ContractBook.newState(): State
	return { active = {}, lastDone = {}, completed = 0 }
end

function ContractBook.activeCount(state: State): number
	local n = 0
	for _ in state.active do
		n += 1
	end
	return n
end

-- 받는 정거장: deliver 는 from, supply 는 to(납품처 게시판)
function ContractBook.boardStation(def: ContractDef): string
	return if def.kind == "deliver" and def.from then def.from :: string else def.to
end

function ContractBook.cooldownLeft(state: State, def: ContractDef, now: number): number
	local last = state.lastDone[def.id]
	if last == nil then
		return 0
	end
	return math.max(0, last + def.cooldownSeconds - now)
end

function ContractBook.check(state: State, def: ContractDef?, ctx: Context): Reason
	if def == nil then
		return "unknown"
	end
	if state.active[def.id] then
		return "active"
	end
	local requires: { string } = def.requiresZones or {}
	for _, zoneId in requires do
		if not ctx.unlocked[zoneId] then
			return "locked"
		end
	end
	if ContractBook.cooldownLeft(state, def, ctx.now) > 0 then
		return "cooldown"
	end
	if ctx.stationId ~= ContractBook.boardStation(def) then
		return "wrong_station"
	end
	if ContractBook.activeCount(state) >= ctx.maxActive then
		return "full"
	end
	return "ok"
end

-- load(): deliver 계약 화물을 싣는다(실을 수 없으면 false)
function ContractBook.accept(state: State, def: ContractDef?, ctx: Context, load: (() -> boolean)?): Reason
	local reason: Reason = ContractBook.check(state, def, ctx)
	if reason ~= "ok" or def == nil then
		return reason :: Reason
	end
	if def.kind == "deliver" and load and not load() then
		return "no_space"
	end
	state.active[def.id] = { acceptedAt = ctx.now }
	return "ok"
end

function ContractBook.checkDeliver(state: State, def: ContractDef?, stationId: string?, have: number): Reason
	if def == nil then
		return "unknown"
	end
	if state.active[def.id] == nil then
		return "not_active"
	end
	if stationId ~= def.to then
		return "wrong_station"
	end
	if have < def.amount then
		return "missing_cargo"
	end
	return "ok"
end

-- unload(): 화물 amount 개를 내린다. 반환: 사유, 보상, 빠른 배달 보너스 여부
function ContractBook.deliver(
	state: State,
	def: ContractDef?,
	stationId: string?,
	now: number,
	have: number,
	unload: () -> ()
): (Reason, number, boolean)
	local reason: Reason = ContractBook.checkDeliver(state, def, stationId, have)
	if reason ~= "ok" or def == nil then
		return reason :: Reason, 0, false
	end
	local active = state.active[def.id]
	unload()
	state.active[def.id] = nil
	state.lastDone[def.id] = now
	state.completed += 1
	local fast = def.bonusWithin ~= nil and now - active.acceptedAt <= (def.bonusWithin :: number)
	local reward = def.reward
	if fast then
		reward += math.floor(def.reward * ContractBook.BONUS_RATIO)
	end
	return "ok", reward, fast
end

-- 포기: 벌칙 없음. unload 로 계약 화물을 내린다
function ContractBook.abandon(state: State, def: ContractDef?, unload: (() -> ())?): Reason
	if def == nil then
		return "unknown"
	end
	if state.active[def.id] == nil then
		return "not_active"
	end
	if def.kind == "deliver" and unload then
		unload()
	end
	state.active[def.id] = nil
	return "ok"
end

-- 알 수 없는 계약(설정에서 빠진 것)을 정리한다(로드 시 보정)
function ContractBook.normalize(state: State, byId: { [string]: ContractDef })
	for id in state.active do
		if byId[id] == nil then
			state.active[id] = nil
		end
	end
	for id in state.lastDone do
		if byId[id] == nil then
			state.lastDone[id] = nil
		end
	end
end

function ContractBook.validate(defs: { ContractDef }, stations: { [string]: any }): { string }
	local problems = {}
	local seen = {}
	for _, def in defs do
		if seen[def.id] then
			table.insert(problems, "duplicate contract " .. def.id)
		end
		seen[def.id] = true
		if stations[def.to] == nil then
			table.insert(problems, "unknown to station " .. def.id)
		end
		if def.kind == "deliver" then
			if def.from == nil or stations[def.from :: string] == nil then
				table.insert(problems, "deliver needs from station " .. def.id)
			elseif def.from == def.to then
				table.insert(problems, "deliver from == to " .. def.id)
			end
		end
		if def.amount < 1 or def.reward < 1 then
			table.insert(problems, "amount/reward " .. def.id)
		end
	end
	return problems
end

return ContractBook
