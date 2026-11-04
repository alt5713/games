--!strict
-- 리텐션 화면용 순수 판정:
--   1) 오늘의 할 일 패널: 출석 보상 1줄 + 일일 퀘스트 3줄 (진행 막대·받기 상태)
--   2) 다음 목표: 지금 가장 먼저 하면 좋은 것 한 줄 (항상 화면에 보인다)
--   3) 복귀 안내: 오래(RETURN_HOURS 이상) 쉬다 온 유저에게 "그동안 쌓인 것" 요약
-- 보상 지급·판정은 서버(Quests/EngagementService)가 하고, 여기는 공개 프로필을 읽기만 한다.

local Balance = require(script.Parent.Parent.Config.Balance)
local Evolution = require(script.Parent.Evolution)
local Quests = require(script.Parent.Quests)

local Retention = {}

Retention.RETURN_HOURS = 20 -- 이보다 오래 쉬었다 오면 복귀 안내 창

export type Row = {
	kind: "daily" | "quest",
	id: string?,
	labelKey: string,
	labelArgs: { [string]: any },
	progress: number, -- 0~1
	reward: number, -- 보석
	ready: boolean, -- 지금 받을 수 있음
	done: boolean, -- 이미 받음
}

-- 오늘의 할 일 (출석 + 퀘스트 3개). profile = 공개 프로필 (daily.canClaim/nextStreak 포함)
function Retention.todayRows(profile: any): ({ Row }, number, number)
	local rows: { Row } = {}
	local daily = profile.daily or {}
	local streak = daily.nextStreak or daily.streak or 1
	local index = ((streak - 1) % #Balance.ECONOMY.DAILY_REWARDS) + 1
	table.insert(rows, {
		kind = "daily",
		labelKey = "today.daily",
		labelArgs = { n = streak },
		progress = 1,
		reward = Balance.ECONOMY.DAILY_REWARDS[index],
		ready = daily.canClaim == true,
		done = daily.canClaim ~= true,
	})
	local list = if profile.quests and profile.quests.list then profile.quests.list else {}
	for _, q in list do
		table.insert(rows, {
			kind = "quest",
			id = q.id,
			labelKey = "quest." .. q.kind,
			labelArgs = { n = q.target },
			progress = math.clamp(q.progress / math.max(q.target, 1), 0, 1),
			reward = q.reward,
			ready = not q.claimed and q.progress >= q.target,
			done = q.claimed == true,
		})
	end
	local done = 0
	for _, r in rows do
		if r.done then
			done += 1
		end
	end
	return rows, done, #rows
end

export type Goal = { key: string, args: { [string]: any }?, priority: number }

-- 다음 목표 (가장 우선인 하나). inMatch 면 매치 안 목표.
function Retention.nextGoal(profile: any, inMatch: boolean?, wave: number?): Goal
	local t = profile.tutorial
	if t and not t.done then
		return { key = "goal.tutorial", args = { n = (t.step or 0) + 1, max = 3 }, priority = 1 }
	end
	if inMatch then
		local w = wave or 1
		local target = (w // 5 + 1) * 5
		return { key = "goal.reachWave", args = { n = target }, priority = 2 }
	end
	if profile.daily and profile.daily.canClaim then
		return { key = "goal.daily", priority = 3 }
	end
	local quests = if profile.quests and profile.quests.list then profile.quests.list else {}
	for _, q in quests do
		if not q.claimed and q.progress >= q.target then
			return { key = "goal.claimQuest", args = { gems = q.reward }, priority = 4 }
		end
	end
	for uid in profile.units or {} do
		if Evolution.canEvolve(profile, uid) then
			return { key = "goal.evolve", priority = 5 }
		end
	end
	local cost = Balance.ECONOMY.SUMMON_ONE
	local gems = profile.gems or 0
	if gems >= cost or (profile.summonTickets or 0) > 0 then
		return { key = "goal.summon", priority = 6 }
	end
	local stats = profile.stats or {}
	if (stats.wins or 0) == 0 then
		return { key = "goal.firstWin", priority = 7 }
	end
	-- 가장 많이 진행한 남은 퀘스트
	local best, bestFrac = nil, -1
	for _, q in quests do
		if not q.claimed then
			local frac = q.progress / math.max(q.target, 1)
			if frac > bestFrac then
				best, bestFrac = q, frac
			end
		end
	end
	if best then
		return {
			key = "goal.quest",
			args = {
				left = math.max(0, best.target - best.progress),
				quest = "quest." .. best.kind,
				n = best.target,
			},
			priority = 8,
		}
	end
	if (stats.wins or 0) >= 3 then
		return { key = "goal.tryHard", priority = 9 }
	end
	return { key = "goal.saveGems", args = { n = math.max(0, cost - gems) }, priority = 10 }
end

export type ReturnInfo = {
	hours: number,
	days: number,
	streakKept: boolean, -- 어제 출석해서 연속이 이어짐
	streakWas: number, -- 쉬기 전 연속 출석 일수
	dailyReady: boolean,
	newQuests: number,
}

-- 복귀 요약. data = 저장 프로필(서버), lastSeenAt = 이전 접속 종료 시각(유닉스). 첫 접속·짧은 휴식이면 nil
function Retention.returnSummary(data: any, lastSeenAt: number?, now: number): ReturnInfo?
	if type(lastSeenAt) ~= "number" or lastSeenAt <= 0 or now <= lastSeenAt then
		return nil
	end
	local hours = (now - lastSeenAt) / 3600
	if hours < Retention.RETURN_HOURS then
		return nil
	end
	local today = Quests.dayNumber(now)
	local daily = data.daily or { lastDay = 0, streak = 0 }
	local canClaim = daily.lastDay ~= today
	local questDay = if data.quests then data.quests.day else 0
	return {
		hours = math.floor(hours),
		days = math.max(1, math.floor(hours / 24 + 0.5)),
		streakKept = daily.lastDay == today - 1,
		streakWas = daily.streak or 0,
		dailyReady = canClaim,
		newQuests = if questDay ~= today then Quests.PER_DAY else 0,
	}
end

-- 복귀 창에 보여 줄 문장 키 목록 (순서대로)
function Retention.returnLines(info: ReturnInfo): { { key: string, args: { [string]: any }? } }
	local lines: { { key: string, args: { [string]: any }? } } = {}
	table.insert(lines, { key = "welcomeBack.away", args = { n = info.days } })
	if info.streakWas > 0 then
		if info.streakKept then
			table.insert(lines, { key = "welcomeBack.streakKept", args = { n = info.streakWas + 1 } })
		else
			table.insert(lines, { key = "welcomeBack.streakReset" })
		end
	end
	if info.dailyReady then
		table.insert(lines, { key = "welcomeBack.daily" })
	end
	if info.newQuests > 0 then
		table.insert(lines, { key = "welcomeBack.quests", args = { n = info.newQuests } })
	end
	return lines
end

return Retention
