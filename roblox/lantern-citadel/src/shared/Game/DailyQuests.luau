--!strict
--[[
	일일 퀘스트 3개(품질 Phase 5). 서버만 상태를 바꾸고(실제 행동 Bus 신호로 셈), 클라이언트는 받기만 누른다.
	  - UTC 날마다 3개: 쉬움·보통·어려움 칸에서 하나씩, 날짜로 정해진다(모든 서버·재접속에서 같음).
	  - 진행은 서버가 본 행동으로만 센다(처치·휴식·쳐내기·구르기·보스 도전·중간 보스·강해지기).
	  - 다 하면 "받기" → 불씨(예시 데이터). 세 개 다 받으면 보너스 불씨 한 번. 놓쳐도 벌칙 없음(다음 날 새 퀘스트).
	  - 튜토리얼을 마친 뒤부터 보인다(첫 3분은 튜토리얼에 집중).
	보상은 불씨(게임 재화)뿐이다. 유료 상품·외형 판매와 묶지 않는다.
]]

local Hash = require(script.Parent.Parent.Engine.Util.Hash)

export type QuestDef = { key: string, event: string, target: number, embers: number, tier: number }

export type Quest = { key: string, progress: number, claimed: boolean }

export type State = { day: number, list: { Quest }, bonusClaimed: boolean }

local DailyQuests = {}

DailyQuests.COUNT = 3
DailyQuests.ALL_DONE_BONUS = 50 -- 세 개 다 받으면(예시 데이터)

-- 퀘스트 목록(예시 데이터). tier 1 = 쉬움, 2 = 보통, 3 = 어려움
DailyQuests.POOL = {
	{ key = "kill_5", event = "kill", target = 5, embers = 40, tier = 1 },
	{ key = "rest_2", event = "rest", target = 2, embers = 30, tier = 1 },
	{ key = "roll_10", event = "roll", target = 10, embers = 30, tier = 1 },
	{ key = "parry_5", event = "parry", target = 5, embers = 50, tier = 2 },
	{ key = "kill_12", event = "kill", target = 12, embers = 80, tier = 2 },
	{ key = "level_1", event = "level", target = 1, embers = 50, tier = 2 },
	{ key = "boss_try", event = "boss", target = 1, embers = 70, tier = 3 },
	{ key = "midboss_1", event = "midboss", target = 1, embers = 70, tier = 3 },
} :: { QuestDef }

local byKey: { [string]: QuestDef } = {}
for _, def in DailyQuests.POOL do
	byKey[def.key] = def
end
DailyQuests.byKey = byKey

DailyQuests.EVENTS =
	{ kill = true, rest = true, roll = true, parry = true, level = true, boss = true, midboss = true }

function DailyQuests.new(): State
	return { day = -1, list = {}, bonusClaimed = false }
end

-- 그날의 퀘스트 키 3개(쉬움·보통·어려움 순). 같은 day 면 늘 같다.
function DailyQuests.pick(day: number): { string }
	local rng = Hash.rng(day * 7919 + 17)
	local out: { string } = {}
	for tier = 1, DailyQuests.COUNT do
		local options: { QuestDef } = {}
		for _, def in DailyQuests.POOL do
			if def.tier == tier then
				table.insert(options, def)
			end
		end
		local index = Hash.int(rng, #options) -- 1..#options
		table.insert(out, options[math.clamp(index, 1, #options)].key)
	end
	return out
end

-- 날이 바뀌었으면 새 퀘스트로. 반환: 바뀌었는지. 시계가 뒤로 가도 지난 날 퀘스트로 돌아가지 않는다.
function DailyQuests.ensureDay(q: State, day: number): boolean
	if q.day >= day and #q.list == DailyQuests.COUNT then
		return false
	end
	if q.day > day then
		return false
	end
	-- 같은 날인데 목록이 망가졌으면(손상 데이터) 다시 뽑되 이미 받은 것으로 둔다(보상 두 번 방지)
	local sameDay = q.day == day
	q.day = day
	q.list = {}
	q.bonusClaimed = sameDay
	for _, key in DailyQuests.pick(day) do
		local def = byKey[key]
		table.insert(q.list, {
			key = key,
			progress = if sameDay then def.target else 0,
			claimed = sameDay,
		})
	end
	return true
end

function DailyQuests.isDone(quest: Quest): boolean
	local def = byKey[quest.key]
	return def ~= nil and quest.progress >= def.target
end

--[[
	행동 하나를 센다. 반환: 이번에 막 끝난 퀘스트 키 목록(알림용)
]]
function DailyQuests.event(q: State, event: string, amount: number?): { string }
	local finished: { string } = {}
	local n = math.max(0, math.floor(amount or 1))
	if n == 0 or not DailyQuests.EVENTS[event] then
		return finished
	end
	for _, quest in q.list do
		local def = byKey[quest.key]
		if def and def.event == event and quest.progress < def.target then
			quest.progress = math.min(def.target, quest.progress + n)
			if quest.progress >= def.target then
				table.insert(finished, quest.key)
			end
		end
	end
	return finished
end

--[[
	index 번째 퀘스트 보상 받기. 반환: 불씨(못 받으면 nil), 이유("not_done" | "claimed" | "range"), 보너스 불씨
]]
function DailyQuests.claim(q: State, index: number): (number?, string?, number)
	local quest = q.list[index]
	if quest == nil then
		return nil, "range", 0
	end
	if quest.claimed then
		return nil, "claimed", 0
	end
	if not DailyQuests.isDone(quest) then
		return nil, "not_done", 0
	end
	quest.claimed = true
	local bonus = 0
	if not q.bonusClaimed then
		local all = true
		for _, other in q.list do
			if not other.claimed then
				all = false
			end
		end
		if all then
			q.bonusClaimed = true
			bonus = DailyQuests.ALL_DONE_BONUS
		end
	end
	return byKey[quest.key].embers, nil, bonus
end

-- 받을 수 있는 것이 남았나 / 아직 안 끝낸 것이 있나(다음 목표 안내)
function DailyQuests.summary(q: State): (number, number)
	local ready, open = 0, 0
	for _, quest in q.list do
		if not quest.claimed then
			if DailyQuests.isDone(quest) then
				ready += 1
			else
				open += 1
			end
		end
	end
	return ready, open
end

-- 화면용(StateSync)
function DailyQuests.view(q: State): { { [string]: any } }
	local out = {}
	for i, quest in q.list do
		local def = byKey[quest.key]
		if def then
			table.insert(out, {
				index = i,
				key = quest.key,
				nameKey = "quest." .. quest.key,
				progress = quest.progress,
				target = def.target,
				embers = def.embers,
				done = quest.progress >= def.target,
				claimed = quest.claimed,
			})
		end
	end
	return out
end

-- 저장된 값 보정(모르는 키·이상한 숫자·개수 초과는 버림)
function DailyQuests.clean(raw: any): State
	local q = DailyQuests.new()
	if type(raw) ~= "table" then
		return q
	end
	if type(raw.day) == "number" and raw.day == raw.day and math.abs(raw.day) < 2 ^ 31 then
		q.day = math.floor(raw.day)
	end
	q.bonusClaimed = raw.bonusClaimed == true
	if type(raw.list) == "table" then
		for _, item in raw.list do
			if #q.list >= DailyQuests.COUNT then
				break
			end
			if type(item) == "table" and type(item.key) == "string" and byKey[item.key] then
				local def = byKey[item.key]
				local progress = if type(item.progress) == "number"
						and item.progress == item.progress
					then math.clamp(math.floor(item.progress), 0, def.target)
					else 0
				table.insert(q.list, { key = item.key, progress = progress, claimed = item.claimed == true })
			end
		end
	end
	if #q.list ~= DailyQuests.COUNT then
		-- 개수가 안 맞으면 비운다 → ensureDay 가 다시 뽑는다(같은 날이면 전부 받은 것으로 — 보상 두 번 없음)
		q.list = {}
	end
	return q
end

return DailyQuests
