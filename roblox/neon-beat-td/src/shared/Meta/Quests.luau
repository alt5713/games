--!strict
-- 일일 퀘스트 + 출석 보상. 날짜는 UTC 기준 일(day) 번호.
-- Creator Rewards(일일 참여) 설계: 플레이 시간 퀘스트, 무한 모드 목표, 연속 출석 보상(7일째 외형).

local Rng = require(script.Parent.Parent.Util.Rng)
local Cosmetics = require(script.Parent.Cosmetics)

local Quests = {}

Quests.PER_DAY = 3

export type Quest = {
	id: string,
	kind: string,
	target: number,
	progress: number,
	reward: number,
	claimed: boolean,
}

-- 종류별 후보 (target, reward). 보상은 보석. 수치는 예시 데이터.
Quests.POOL = {
	kill = { { 150, 25 }, { 300, 40 } },
	waves = { { 10, 25 }, { 25, 45 } },
	place = { { 15, 20 }, { 30, 35 } },
	win = { { 1, 40 }, { 2, 60 } },
	play = { { 15, 30 }, { 30, 50 } }, -- 분
	endless = { { 15, 50 } }, -- 무한 모드 도달 웨이브
} :: { [string]: { { number } } }
Quests.KINDS = { "kill", "waves", "place", "win", "play", "endless" }

-- 최대값으로 기록하는 종류 (누적이 아님)
local MAX_KINDS = { endless = true }

function Quests.dayNumber(unixTime: number): number
	return unixTime // 86400
end

function Quests.generate(day: number, userId: number): { Quest }
	local rng = Rng.new(day * 7919 + userId % 100000)
	local kinds = table.clone(Quests.KINDS)
	local out = {}
	for i = 1, Quests.PER_DAY do
		local kind = table.remove(kinds, rng:int(1, #kinds)) :: string
		local options = Quests.POOL[kind]
		local opt = options[rng:int(1, #options)]
		table.insert(out, {
			id = string.format("d%d_%d", day, i),
			kind = kind,
			target = opt[1],
			progress = 0,
			reward = opt[2],
			claimed = false,
		})
	end
	return out
end

-- 날짜가 바뀌었으면 새 퀘스트로 교체. 반환: 교체 여부
function Quests.refresh(data: any, now: number, userId: number): boolean
	local day = Quests.dayNumber(now)
	if data.quests.day ~= day then
		data.quests.day = day
		data.quests.list = Quests.generate(day, userId)
		return true
	end
	return false
end

-- 진행 기록. 반환: 변경 여부
function Quests.record(data: any, kind: string, amount: number, now: number, userId: number): boolean
	if type(amount) ~= "number" or amount <= 0 or amount ~= amount then
		return false
	end
	local changed = Quests.refresh(data, now, userId)
	for _, q in data.quests.list do
		if q.kind == kind and not q.claimed and q.progress < q.target then
			if MAX_KINDS[kind] then
				q.progress = math.max(q.progress, amount)
			else
				q.progress += amount
			end
			changed = true
		end
	end
	return changed
end

function Quests.claim(data: any, questId: any, now: number, userId: number): (boolean, any)
	Quests.refresh(data, now, userId)
	if type(questId) ~= "string" then
		return false, "bad_quest"
	end
	for _, q in data.quests.list do
		if q.id == questId then
			if q.claimed then
				return false, "already_claimed"
			end
			if q.progress < q.target then
				return false, "not_complete"
			end
			q.claimed = true
			data.gems += q.reward
			return true, q.reward
		end
	end
	return false, "bad_quest"
end

-- 출석 보상: 하루 1회. 연속 출석일수에 따라 증가, 7일째 소환권 1장. 하루라도 빠지면 1일째부터.
Quests.DAILY_REWARDS = { 20, 25, 30, 35, 40, 50, 80 }

function Quests.dailyStatus(data: any, now: number): (boolean, number)
	local day = Quests.dayNumber(now)
	local d = data.daily
	local canClaim = d.lastDay ~= day
	local nextStreak = if d.lastDay == day - 1 then d.streak + 1 else 1
	if not canClaim then
		nextStreak = d.streak
	end
	return canClaim, nextStreak
end

function Quests.claimDaily(data: any, now: number): (boolean, any)
	local canClaim, streak = Quests.dailyStatus(data, now)
	if not canClaim then
		return false, "already_claimed"
	end
	local index = ((streak - 1) % #Quests.DAILY_REWARDS) + 1
	local gems = Quests.DAILY_REWARDS[index]
	data.daily.lastDay = Quests.dayNumber(now)
	data.daily.streak = streak
	data.gems += gems
	local tickets = if index == #Quests.DAILY_REWARDS then 1 else 0
	data.summonTickets += tickets
	local revive = if index == 4 then 1 else 0 -- 부활 토큰은 판매하지 않고 출석으로만 지급
	data.reviveTokens += revive
	-- 7일 연속 출석: 외형 보상 (한 번만)
	local cosmetic = if streak >= 7 and Cosmetics.grant(data, "glow_violet") then "glow_violet" else nil
	return true, { gems = gems, tickets = tickets, revive = revive, streak = streak, cosmetic = cosmetic }
end

return Quests
