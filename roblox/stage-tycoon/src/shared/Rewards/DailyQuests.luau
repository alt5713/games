--!strict
--[[
	일일 퀘스트 3개 (품질 Phase 5, 보상은 게임 재화 팬 — 예시 데이터).
	날짜 경계는 출석과 같은 UTC 자정. 하루가 바뀌면 (날짜, UserId) 로 정해지는 3개를 새로 뽑는다(서버마다 같은 결과).
	진행은 서버가 행동(건설·수집·공연·뽑기·플레이 시간)을 record 로 알려 줄 때만 오른다. 클라이언트는 받기(ClaimQuest)만 요청한다.

	프로필 quests = { day = UTC 날짜 번호, list = { { id, progress, claimed } × 3 } }
]]

local DailyQuests = {}

DailyQuests.COUNT = 3

export type Template = {
	id: string,
	event: string, -- record 로 들어오는 행동 이름
	target: number,
	rewardMinutes: number, -- 보상 = max(minimum, 초당 팬 × 60 × rewardMinutes)
	minimum: number,
	textKey: string, -- "{target}" 자리표시자
}

export type Entry = { id: string, progress: number, claimed: boolean }
export type State = { day: number, list: { Entry } }

-- stylua: ignore
DailyQuests.TEMPLATES = table.freeze({
	{ id = "collect10", event = "collect", target = 10, rewardMinutes = 2, minimum = 150, textKey = "quest.collect" },
	{ id = "build3", event = "build", target = 3, rewardMinutes = 3, minimum = 200, textKey = "quest.build" },
	{ id = "show3", event = "show", target = 3, rewardMinutes = 3, minimum = 200, textKey = "quest.show" },
	{ id = "draw1", event = "draw", target = 1, rewardMinutes = 2, minimum = 150, textKey = "quest.draw" },
	{ id = "play10", event = "play", target = 10, rewardMinutes = 4, minimum = 300, textKey = "quest.play" },
	{ id = "show5", event = "show", target = 5, rewardMinutes = 4, minimum = 300, textKey = "quest.show" },
	{ id = "build5", event = "build", target = 5, rewardMinutes = 4, minimum = 300, textKey = "quest.build" },
}) :: { Template }

local byId: { [string]: Template } = {}
for _, template in DailyQuests.TEMPLATES do
	byId[template.id] = template
end
DailyQuests.byId = byId

function DailyQuests.dayIndex(unix: number): number
	return unix // 86400
end

-- 결정적 의사 난수(LCG). 날짜·유저가 같으면 어느 서버에서도 같은 퀘스트가 나온다.
local function lcg(seed: number): () -> number
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function()
		state = (state * 48271) % 2147483647
		return state
	end
end

-- 오늘의 퀘스트 id 3개 (같은 이벤트는 하루에 한 번만)
function DailyQuests.pick(day: number, userId: number): { string }
	local nextRandom = lcg(day * 7919 + userId * 104729 + 17)
	local pool = table.clone(DailyQuests.TEMPLATES)
	local chosen: { string } = {}
	local usedEvents: { [string]: boolean } = {}
	while #chosen < DailyQuests.COUNT and #pool > 0 do
		local index = (nextRandom() % #pool) + 1
		local template = table.remove(pool, index) :: Template
		if not usedEvents[template.event] then
			usedEvents[template.event] = true
			table.insert(chosen, template.id)
		end
	end
	return chosen
end

-- 날짜가 바뀌었거나 내용이 망가졌으면 새로 뽑는다. 반환: 새로 뽑았는지
function DailyQuests.ensure(state: State, now: number, userId: number): boolean
	local today = DailyQuests.dayIndex(now)
	local valid = type(state.list) == "table" and #state.list == DailyQuests.COUNT
	if valid then
		for _, entry in state.list do
			if type(entry) ~= "table" or byId[entry.id] == nil then
				valid = false
				break
			end
		end
	end
	if state.day == today and valid then
		return false
	end
	state.day = today
	state.list = {}
	for _, id in DailyQuests.pick(today, userId) do
		table.insert(state.list, { id = id, progress = 0, claimed = false })
	end
	return true
end

-- 행동 기록. 반환: 이번에 막 완료된 퀘스트 번호 목록
function DailyQuests.record(state: State, event: string, amount: number?): { number }
	local completed = {}
	local add = amount or 1
	if add ~= add or add <= 0 or add == math.huge then
		return completed
	end
	for index, entry in state.list do
		local template = byId[entry.id]
		if
			template
			and template.event == event
			and not entry.claimed
			and entry.progress < template.target
		then
			entry.progress = math.min(template.target, entry.progress + add)
			if entry.progress >= template.target then
				table.insert(completed, index)
			end
		end
	end
	return completed
end

function DailyQuests.reward(id: string, perSecond: number): number
	local template = byId[id]
	if template == nil then
		return 0
	end
	return math.max(template.minimum, math.floor(perSecond * 60 * template.rewardMinutes))
end

-- 받기. 반환: 성공 여부, 보상(팬), 실패 사유 키
function DailyQuests.claim(state: State, index: number, perSecond: number): (boolean, number, string?)
	local entry = state.list[index]
	local template = entry and byId[entry.id]
	if entry == nil or template == nil then
		return false, 0, "err.unknown"
	end
	if entry.claimed then
		return false, 0, "err.quest_claimed"
	end
	if entry.progress < template.target then
		return false, 0, "err.quest_incomplete"
	end
	entry.claimed = true
	return true, DailyQuests.reward(entry.id, perSecond), nil
end

export type Row = {
	index: number,
	id: string,
	textKey: string,
	target: number,
	progress: number,
	reward: number,
	complete: boolean,
	claimed: boolean,
}

-- 클라이언트 표시용 (스냅샷)
function DailyQuests.view(state: State, perSecond: number): { Row }
	local rows: { Row } = {}
	for index, entry in state.list do
		local template = byId[entry.id]
		if template then
			table.insert(rows, {
				index = index,
				id = entry.id,
				textKey = template.textKey,
				target = template.target,
				progress = math.floor(entry.progress),
				reward = DailyQuests.reward(entry.id, perSecond),
				complete = entry.progress >= template.target,
				claimed = entry.claimed,
			})
		end
	end
	return rows
end

-- 받을 수 있는 퀘스트가 있는지 (하단 버튼 강조용)
function DailyQuests.hasClaimable(state: State): boolean
	for _, entry in state.list do
		local template = byId[entry.id]
		if template and not entry.claimed and entry.progress >= template.target then
			return true
		end
	end
	return false
end

return DailyQuests
