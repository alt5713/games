--!strict
--[[
	일일 보스 타임어택(재방문 훅 — Creator Rewards 일일 참여 대응).
	  - UTC 날마다 "오늘의 태엽" 변형이 하나 정해진다(같은 날은 모든 서버가 같음).
	  - 기록은 서버가 잰다: 빛의 장막을 지난 순간 ~ 보스가 쓰러진 순간.
	  - 순위에는 혼자 깬 기록만 올라간다(도우미가 있으면 기록만 안 남고 보상은 같음).
	  - 기록이 이론상 최소 시간보다 빠르면 버린다(서버 시계를 써도 이상치 방어).
	  - 돈으로 순위를 살 수 없다: 판매 상품은 외형뿐이고 능력치에 영향이 없다.
]]

local BossDefs = require(script.Parent.Parent.Enemies.BossDefs)
local Day = require(script.Parent.Parent.Engine.Util.Day)
local Hash = require(script.Parent.Parent.Engine.Util.Hash)
local Moves = require(script.Parent.Parent.Combat.Moves)
local Tuning = require(script.Parent.Config.Tuning)

export type Modifier = {
	key: string,
	windupScale: number,
	speedScale: number,
	poiseScale: number,
	phase2At: number,
}

export type Run = {
	day: number,
	startedAt: number,
	members: number,
	finished: boolean,
	won: boolean,
}

local modifiers: { Modifier } = {
	{ key = "steady", windupScale = 1, speedScale = 1, poiseScale = 1, phase2At = BossDefs.PHASE2_AT },
	{
		key = "quick_gears",
		windupScale = 0.9,
		speedScale = 1.12,
		poiseScale = 1,
		phase2At = BossDefs.PHASE2_AT,
	},
	{
		key = "iron_spring",
		windupScale = 1,
		speedScale = 1,
		poiseScale = 1.35,
		phase2At = BossDefs.PHASE2_AT,
	},
	{ key = "early_overwind", windupScale = 1, speedScale = 1, poiseScale = 1, phase2At = 0.65 },
}

local byKey: { [string]: Modifier } = {}
for _, m in modifiers do
	byKey[m.key] = m
end

local TimeAttack = {}

TimeAttack.modifiers = modifiers
TimeAttack.modifierByKey = byKey

function TimeAttack.dayIndex(unixTime: number): number
	return Day.index(unixTime)
end

function TimeAttack.modifierFor(day: number): Modifier
	local rng = Hash.rng(Hash.string("lantern-daily-" .. day))
	return modifiers[Hash.int(rng, #modifiers)]
end

-- 보스 시드도 날마다 바뀐다(패턴 순서 변화). 같은 날은 같다.
function TimeAttack.seedFor(day: number): number
	return Hash.string("warden-seed-" .. day)
end

-- 이론상 최소 시간(초): 보스 체력 ÷ (최대 DPS × 치명타 여유), 전환 연출·등장 시간 포함
function TimeAttack.minPlausibleSeconds(bossHp: number): number
	local dps = Moves.maxDps() * 1.6
	local fight = bossHp / dps + BossDefs.INTRO_TIME + BossDefs.TRANSITION_TIME
	return math.max(Tuning.MIN_RUN_SECONDS_FLOOR, math.floor(fight))
end

function TimeAttack.start(day: number, startedAt: number, members: number): Run
	return { day = day, startedAt = startedAt, members = members, finished = false, won = false }
end

--[[
	끝난 기록 검사. 반환: 순위 등록 가능 여부, 기록(0.1초 단위 정수), 거절 이유
	이유: "not_won" | "coop" | "too_fast"
]]
function TimeAttack.finish(
	run: Run,
	finishedAt: number,
	won: boolean,
	bossHp: number
): (boolean, number, string?)
	run.finished = true
	run.won = won
	local seconds = finishedAt - run.startedAt
	local tenths = math.max(1, math.floor(seconds * 10 + 0.5))
	if not won then
		return false, tenths, "not_won"
	end
	if run.members > 1 then
		return false, tenths, "coop"
	end
	if seconds < TimeAttack.minPlausibleSeconds(bossHp) then
		return false, tenths, "too_fast"
	end
	return true, tenths, nil
end

-- 개인 최고 기록 갱신(오늘·전체). 반환: 오늘 최고인지, 전체 최고인지
function TimeAttack.recordBest(records: any, day: number, tenths: number): (boolean, boolean)
	local dailyBest = false
	if records.dailyDay ~= day then
		records.dailyDay = day
		records.dailyBestTenths = 0
	end
	if records.dailyBestTenths == 0 or tenths < records.dailyBestTenths then
		records.dailyBestTenths = tenths
		dailyBest = true
	end
	local allBest = false
	if records.bestTenths == 0 or tenths < records.bestTenths then
		records.bestTenths = tenths
		allBest = true
	end
	return dailyBest, allBest
end

return TimeAttack
