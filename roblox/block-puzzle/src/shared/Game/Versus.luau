--!strict
--[[
	친구 대결(같은 서버, 같은 레벨 동시 풀기) 경기 상태 — 순수 상태 기계.
	  countdown → playing → done
	먼저 완성한 사람이 이긴다. 시간 제한이 지나면 완성한 사람끼리 시간순, 못 한 사람은 채운 칸 순.
	대결 중에는 힌트·스킵을 쓸 수 없다(서버 PuzzleService 가 막음).
]]

export type Entry = {
	userId: number,
	finished: boolean,
	time: number,
	moves: number,
	filled: number,
	left: boolean,
}

export type Match = {
	id: number,
	levelId: string,
	state: string,
	startAt: number,
	endAt: number,
	entries: { [number]: Entry },
	order: { number },
}

export type Ranked = { userId: number, rank: number, finished: boolean, time: number, filled: number }

local Versus = {}

function Versus.new(
	id: number,
	levelId: string,
	userIds: { number },
	now: number,
	countdown: number,
	limit: number
): Match
	local entries = {}
	for _, userId in userIds do
		entries[userId] = { userId = userId, finished = false, time = 0, moves = 0, filled = 0, left = false }
	end
	return {
		id = id,
		levelId = levelId,
		state = "countdown",
		startAt = now + countdown,
		endAt = now + countdown + limit,
		entries = entries,
		order = table.clone(userIds),
	}
end

local function allDone(match: Match): boolean
	for _, entry in match.entries do
		if not entry.finished and not entry.left then
			return false
		end
	end
	return true
end

-- 반환: 상태가 바뀌었는지
function Versus.tick(match: Match, now: number): boolean
	if match.state == "countdown" and now >= match.startAt then
		match.state = "playing"
		return true
	end
	if match.state == "playing" and (now >= match.endAt or allDone(match)) then
		match.state = "done"
		return true
	end
	return false
end

function Versus.progress(match: Match, userId: number, filled: number)
	local entry = match.entries[userId]
	if entry and match.state == "playing" then
		entry.filled = filled
	end
end

-- 완성 보고. 반환: 받아들였는지
function Versus.finish(match: Match, userId: number, now: number, moves: number, filled: number): boolean
	local entry = match.entries[userId]
	if entry == nil or match.state ~= "playing" or entry.finished or entry.left then
		return false
	end
	entry.finished = true
	entry.time = math.max(0, now - match.startAt)
	entry.moves = moves
	entry.filled = filled
	if allDone(match) then
		match.state = "done"
	end
	return true
end

function Versus.leave(match: Match, userId: number)
	local entry = match.entries[userId]
	if entry then
		entry.left = true
		if match.state ~= "done" and allDone(match) then
			match.state = "done"
		end
	end
end

function Versus.ranking(match: Match): { Ranked }
	local list = {}
	for _, userId in match.order do
		table.insert(list, match.entries[userId])
	end
	table.sort(list, function(a: Entry, b: Entry)
		if a.left ~= b.left then
			return not a.left
		end
		if a.finished ~= b.finished then
			return a.finished
		end
		if a.finished then
			if a.time ~= b.time then
				return a.time < b.time
			end
			return a.moves < b.moves
		end
		return a.filled > b.filled
	end)
	local out = {}
	for i, entry in list do
		table.insert(out, {
			userId = entry.userId,
			rank = i,
			finished = entry.finished,
			time = entry.time,
			filled = entry.filled,
		})
	end
	return out
end

function Versus.winner(match: Match): number?
	if match.state ~= "done" then
		return nil
	end
	local ranked = Versus.ranking(match)
	local first = ranked[1]
	if first and first.finished then
		return first.userId
	end
	return nil
end

return Versus
