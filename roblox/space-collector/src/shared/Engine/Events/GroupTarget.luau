--!strict
--[[
	여러 명이 함께 깎는 대형 목표(A: 보스급 대형 잔해, C: 거대 소행성).
	- 체력(maxHp)을 참가자들이 깎는다. 참가자별 기여량을 기록한다.
	- 제한 시간 안에 0 이 되면 성공. 보상은 기본 참가 보상 + 기여 비율만큼 나눠 준다.
	- 실패해도 참가자는 참가 보상을 받는다(아동 대상: 빈손 없음).
	서버 틱에서만 호출하는 순수 상태 머신이다.
]]

export type Phase = "idle" | "active" | "defeated" | "expired"

export type State = {
	phase: Phase,
	hp: number,
	maxHp: number,
	startedAt: number,
	endsAt: number,
	contributions: { [number]: number }, -- userId → 깎은 양
}

export type Payout = { userId: number, credits: number, share: number }

local GroupTarget = {}

function GroupTarget.newState(): State
	return { phase = "idle", hp = 0, maxHp = 0, startedAt = 0, endsAt = 0, contributions = {} }
end

function GroupTarget.start(state: State, maxHp: number, now: number, duration: number)
	state.phase = "active"
	state.maxHp = math.max(1, maxHp)
	state.hp = state.maxHp
	state.startedAt = now
	state.endsAt = now + duration
	state.contributions = {}
end

-- 반환: 실제로 깎은 양
function GroupTarget.hit(state: State, userId: number, amount: number, now: number): number
	if state.phase ~= "active" or now >= state.endsAt or amount ~= amount or amount <= 0 then
		return 0
	end
	local dealt = math.min(state.hp, amount)
	state.hp -= dealt
	state.contributions[userId] = (state.contributions[userId] or 0) + dealt
	if state.hp <= 0 then
		state.phase = "defeated"
	end
	return dealt
end

-- 시간 초과 확인. 반환: 이번 호출에서 끝났는지
function GroupTarget.update(state: State, now: number): boolean
	if state.phase == "active" and now >= state.endsAt then
		state.phase = "expired"
		return true
	end
	return false
end

--[[
	보상 계산. defeated 면 pool 을 기여 비율로 나누고, 모두에게 participation 을 준다.
	expired 면 participation 만. 기여 0 인 사람은 대상이 아니다.
]]
function GroupTarget.payouts(state: State, pool: number, participation: number): { Payout }
	local total = 0
	for _, amount in state.contributions do
		total += amount
	end
	local list: { Payout } = {}
	if total <= 0 then
		return list
	end
	for userId, amount in state.contributions do
		local share = amount / total
		local bonus = if state.phase == "defeated" then math.floor(pool * share) else 0
		table.insert(list, { userId = userId, credits = participation + bonus, share = share })
	end
	table.sort(list, function(a, b)
		return a.userId < b.userId
	end)
	return list
end

function GroupTarget.reset(state: State)
	state.phase = "idle"
	state.hp = 0
	state.contributions = {}
end

return GroupTarget
