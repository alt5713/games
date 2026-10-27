--!strict
--[[
	오늘의 의뢰. 날짜 시드로 의뢰 풀에서 count 개를 고른다(같은 날이면 모든 서버가 같은 의뢰).
	진행은 게임 이벤트(kind, amount, itemId)로 올리고, 다 채운 의뢰는 한 번만 보상을 받는다.
	재방문 루프: 매일 바뀌는 의뢰 → "오늘 첫 게임"으로 들어올 이유(Creator Rewards 일일 참여).
]]

local Hash = require(script.Parent.Parent.Util.Hash)

export type QuestKind =
	"collect"
	| "collectItem"
	| "sell"
	| "earn"
	| "bossHit"
	| "travel"
	-- C 확장(별광맥 항로)
	| "mine"
	| "contract"
	| "trade"
	| "raidHit"

export type QuestDef = {
	id: string,
	kind: QuestKind,
	target: number,
	reward: number,
	itemId: string?,
}

export type State = {
	day: number,
	ids: { string },
	progress: { number },
	claimed: { boolean },
}

local DailyQuests = {}

function DailyQuests.newState(): State
	return { day = -1, ids = {}, progress = {}, claimed = {} }
end

function DailyQuests.pick(day: number, pool: { QuestDef }, count: number, salt: string?): { string }
	local rng = Hash.rng(day * 7919 + Hash.string(salt or "quests"))
	local remaining = table.clone(pool)
	local picked = {}
	while #picked < count and #remaining > 0 do
		local index = Hash.int(rng, #remaining)
		table.insert(picked, remaining[index].id)
		table.remove(remaining, index)
	end
	return picked
end

-- 날짜가 바뀌었으면 새 의뢰로 교체한다. 반환: 교체했는지
function DailyQuests.refresh(
	state: State,
	day: number,
	pool: { QuestDef },
	count: number,
	salt: string?
): boolean
	if state.day == day and #state.ids > 0 then
		return false
	end
	state.day = day
	state.ids = DailyQuests.pick(day, pool, count, salt)
	state.progress = table.create(#state.ids, 0)
	state.claimed = table.create(#state.ids, false)
	return true
end

-- 반환: 이번 이벤트로 새로 완료된 의뢰 인덱스 목록
function DailyQuests.record(
	state: State,
	byId: { [string]: QuestDef },
	kind: QuestKind,
	amount: number,
	itemId: string?
): { number }
	local finished = {}
	if amount <= 0 then
		return finished
	end
	for index, questId in state.ids do
		local def = byId[questId]
		if def and def.kind == kind and (def.itemId == nil or def.itemId == itemId) then
			local before = state.progress[index] or 0
			if before < def.target then
				local after = math.min(def.target, before + amount)
				state.progress[index] = after
				if after >= def.target then
					table.insert(finished, index)
				end
			end
		end
	end
	return finished
end

-- 반환: 보상 크레딧(받을 수 없으면 nil)
function DailyQuests.claim(state: State, byId: { [string]: QuestDef }, index: number): number?
	local questId = state.ids[index]
	local def = questId and byId[questId]
	if def == nil or state.claimed[index] or (state.progress[index] or 0) < def.target then
		return nil
	end
	state.claimed[index] = true
	return def.reward
end

return DailyQuests
