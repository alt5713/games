--!strict
--[[
	일일 퀘스트 3개(순수 함수, tests/quests.spec.luau). 매일 UTC 자정에 바뀌고, 그날은 모든 서버·유저가 같은 3개를 받는다.
	행동은 서버가 실제로 본 것(Bus.gameEvent)만 센다. 보상은 힌트 토큰(게임 재화)뿐.
	첫 칸은 늘 쉬운 "조각 놓기" 계열이라 첫날 아이도 하나는 바로 받는다.
]]

local Balance = require(script.Parent.Config.Balance)
local Day = require(script.Parent.Parent.Engine.Util.Day)
local Hash = require(script.Parent.Parent.Engine.Util.Hash)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

type Profile = ProfileTemplate.Profile

export type Event = "place" | "rotate" | "clear" | "three_star" | "daily"
export type QuestDef = { key: string, event: string, target: number, textKey: string, easy: boolean }

local DailyQuests = {}

DailyQuests.POOL = table.freeze({
	table.freeze({ key = "place10", event = "place", target = 10, textKey = "quest.place", easy = true }),
	table.freeze({ key = "place20", event = "place", target = 20, textKey = "quest.place", easy = true }),
	table.freeze({ key = "rotate5", event = "rotate", target = 5, textKey = "quest.rotate", easy = true }),
	table.freeze({ key = "clear2", event = "clear", target = 2, textKey = "quest.clear", easy = false }),
	table.freeze({ key = "clear3", event = "clear", target = 3, textKey = "quest.clear", easy = false }),
	table.freeze({
		key = "star1",
		event = "three_star",
		target = 1,
		textKey = "quest.three_star",
		easy = false,
	}),
	table.freeze({ key = "daily1", event = "daily", target = 1, textKey = "quest.daily", easy = false }),
} :: { QuestDef })

local byKey: { [string]: QuestDef } = {}
for _, def in DailyQuests.POOL do
	byKey[def.key] = def
end
DailyQuests.byKey = byKey

-- 그날의 퀘스트 3개(서로 다른 행동). 첫 칸은 easy.
function DailyQuests.forDay(day: number): { QuestDef }
	local rng = Hash.rng(Hash.string("quests:" .. tostring(day)))
	local easy, rest = {}, {}
	for _, def in DailyQuests.POOL do
		table.insert(if def.easy then easy else rest, def)
	end
	local picked: { QuestDef } = { easy[Hash.int(rng, #easy)] }
	local usedEvents: { [string]: boolean } = { [picked[1].event] = true }
	local candidates = table.clone(rest)
	for _, def in easy do
		if def ~= picked[1] then
			table.insert(candidates, def)
		end
	end
	while #picked < Balance.QUESTS.PER_DAY and #candidates > 0 do
		local index = Hash.int(rng, #candidates)
		local def = table.remove(candidates, index) :: QuestDef
		if not usedEvents[def.event] then
			usedEvents[def.event] = true
			table.insert(picked, def)
		end
	end
	return picked
end

-- 날짜가 바뀌었으면 새 퀘스트로 바꾼다(진행·받기 초기화)
function DailyQuests.refresh(profile: Profile, now: number)
	local today = Day.index(now)
	local q = profile.quests
	if q.day == today and #q.keys == Balance.QUESTS.PER_DAY then
		return
	end
	local keys, progress, claimed = {}, {}, {}
	for i, def in DailyQuests.forDay(today) do
		keys[i] = def.key
		progress[i] = 0
		claimed[i] = false
	end
	profile.quests = { day = today, keys = keys, progress = progress, claimed = claimed }
end

-- 행동을 기록한다. 반환: 이번에 막 완료된 퀘스트 번호들
function DailyQuests.record(profile: Profile, now: number, event: Event, amount: number?): { number }
	DailyQuests.refresh(profile, now)
	local q = profile.quests
	local finished = {}
	for i, key in q.keys do
		local def = byKey[key]
		if def and def.event == event and q.progress[i] < def.target then
			q.progress[i] = math.min(def.target, q.progress[i] + (amount or 1))
			if q.progress[i] >= def.target then
				table.insert(finished, i)
			end
		end
	end
	return finished
end

-- 보상 받기. 반환: 성공 여부, 실패 이유("not_done" | "claimed" | "unknown"), 받은 힌트 수
function DailyQuests.claim(profile: Profile, now: number, index: number): (boolean, string?, number)
	DailyQuests.refresh(profile, now)
	local q = profile.quests
	local def = byKey[q.keys[index] or ""]
	if def == nil then
		return false, "unknown", 0
	end
	if q.claimed[index] then
		return false, "claimed", 0
	end
	if q.progress[index] < def.target then
		return false, "not_done", 0
	end
	q.claimed[index] = true
	local reward = Balance.QUESTS.REWARD_HINTS
	profile.hints.tokens += reward
	return true, nil, reward
end

export type QuestView = {
	key: string,
	textKey: string,
	target: number,
	progress: number,
	done: boolean,
	claimed: boolean,
	rewardHints: number,
}

function DailyQuests.view(profile: Profile, now: number): { QuestView }
	DailyQuests.refresh(profile, now)
	local q = profile.quests
	local out = {}
	for i, key in q.keys do
		local def = byKey[key]
		if def then
			table.insert(out, {
				key = key,
				textKey = def.textKey,
				target = def.target,
				progress = q.progress[i],
				done = q.progress[i] >= def.target,
				claimed = q.claimed[i] == true,
				rewardHints = Balance.QUESTS.REWARD_HINTS,
			})
		end
	end
	return out
end

-- 지금 받을 수 있는(완료했지만 안 받은) 퀘스트 수
function DailyQuests.claimable(profile: Profile, now: number): number
	local count = 0
	for _, v in DailyQuests.view(profile, now) do
		if v.done and not v.claimed then
			count += 1
		end
	end
	return count
end

return table.freeze(DailyQuests)
