--!strict
--[[
	첫 세션 리텐션 규칙(폴리싱 Phase 5, Creator Rewards 대응). 서버만 상태를 바꾼다.

	튜토리얼 3단계(서버가 실제 행동을 보고 넘김 — 클라이언트가 "다 했어요"를 보낼 수 없음)
	  1. light   : 등불을 켜요(성문 안뜰 등불에서 쉬기)
	  2. moves   : 약공격 TUTORIAL_LIGHTS 번 + 구르기 TUTORIAL_ROLLS 번
	  3. fight   : 적 하나를 쓰러뜨려요
	  다 하면 보상 불씨(TUTORIAL_REWARD) + 다음 추천 목표(등나무 회랑 → 풍향계 기사 → 대기실 등불 → 태엽 파수꾼)

	등불 출석(일일 보상): UTC 날마다 한 번. 놓친 날이 있어도 도장이 지워지지 않고 다음 칸으로 이어진다(아이 친화).
	  7칸 보상표(예시 데이터) — 7번째 칸은 외형(판매 안 함), 그 뒤로는 1칸부터 다시.

	친구 보너스(외형만): 친구와 같은 서버에서 함께 놀면 둘 다 "우정 별빛 망토"를 한 번 받는다.
	  능력치·불씨·물약을 주지 않는다(초대 보상은 외형만).
]]

local Tuning = require(script.Parent.Config.Tuning)

export type Tutorial = {
	step: number, -- 1..3, 다 하면 4
	done: boolean,
	lights: number,
	rolls: number,
}

export type Daily = {
	lastDay: number, -- 마지막으로 받은 UTC 날
	stamps: number, -- 지금까지 받은 횟수
}

export type DailyReward = { embers: number, cosmetic: string? }

export type Goal = { key: string, lantern: string?, midboss: boolean?, boss: boolean? }

local Retention = {}

Retention.TUTORIAL_STEPS = { "light", "moves", "fight" }

-- 7칸 출석 보상(예시 데이터). cosmetic = "category:key"
Retention.DAILY_TABLE = {
	{ embers = 30 },
	{ embers = 40 },
	{ embers = 50 },
	{ embers = 60 },
	{ embers = 70 },
	{ embers = 80 },
	{ embers = 100, cosmetic = "cloak:lantern_stamp_cloak" },
} :: { DailyReward }

Retention.FRIEND_COSMETIC = "cloak:friendship_cloak"

-- 복귀 안내(품질 Phase 5): 이만큼 이상 쉬다 오면 "다시 와 줘서 고마워요" 창 + 작은 선물(예시 데이터)
Retention.RETURN_DAYS = 3
Retention.WELCOME_GIFT = 50

-- 튜토리얼이 끝난 뒤 보여 줄 다음 추천 목표(슬롯 진행으로 고른다)
Retention.GOALS = {
	{ key = "goal.cloister", lantern = "cloister_lantern" },
	{ key = "goal.midboss", midboss = true },
	{ key = "goal.ante", lantern = "ante_lantern" },
	{ key = "goal.boss", boss = true },
} :: { Goal }

function Retention.newTutorial(): Tutorial
	return { step = 1, done = false, lights = 0, rolls = 0 }
end

function Retention.newDaily(): Daily
	return { lastDay = -1, stamps = 0 }
end

--[[
	튜토리얼에 행동 하나를 알린다.
	event: "rest"(첫 등불) | "light" | "roll" | "kill"
	반환: 방금 끝낸 단계 번호(없으면 nil), 튜토리얼을 다 끝냈는지
]]
function Retention.tutorialEvent(t: Tutorial, event: string): (number?, boolean)
	if t.done then
		return nil, false
	end
	if t.step == 1 then
		if event == "rest" then
			t.step = 2
			return 1, false
		end
	elseif t.step == 2 then
		if event == "light" then
			t.lights = math.min(Tuning.TUTORIAL_LIGHTS, t.lights + 1)
		elseif event == "roll" then
			t.rolls = math.min(Tuning.TUTORIAL_ROLLS, t.rolls + 1)
		end
		if t.lights >= Tuning.TUTORIAL_LIGHTS and t.rolls >= Tuning.TUTORIAL_ROLLS then
			t.step = 3
			return 2, false
		end
	elseif t.step == 3 then
		if event == "kill" then
			t.step = 4
			t.done = true
			return 3, true
		end
	end
	return nil, false
end

-- 화면에 보일 튜토리얼 진행(현재 단계 키와 숫자)
function Retention.tutorialView(t: Tutorial): { [string]: any }
	return {
		step = t.step,
		done = t.done,
		key = if t.done then nil else "tutorial." .. Retention.TUTORIAL_STEPS[t.step],
		lights = t.lights,
		rolls = t.rolls,
		needLights = Tuning.TUTORIAL_LIGHTS,
		needRolls = Tuning.TUTORIAL_ROLLS,
	}
end

-- 다음 추천 목표 키(다 했으면 nil)
function Retention.nextGoal(slot: any): string?
	for _, goal in Retention.GOALS do
		local lantern = goal.lantern
		if lantern and not slot.litLanterns[lantern] then
			return goal.key
		elseif goal.midboss and not slot.midbossCleared then
			return goal.key
		elseif goal.boss and not slot.bossCleared then
			return goal.key
		end
	end
	return nil
end

-- 마지막 접속(출석 도장은 접속하면 자동이라 lastDay = 마지막 접속 날)부터 며칠 지났나. 처음이면 0.
function Retention.daysAway(d: Daily, day: number): number
	if d.lastDay < 0 then
		return 0
	end
	return math.max(0, day - d.lastDay)
end

function Retention.isReturning(d: Daily, day: number): boolean
	return Retention.daysAway(d, day) >= Retention.RETURN_DAYS
end

--[[
	다음 목표는 늘 하나 보인다(품질 Phase 5). 추천 목표 4개를 다 하면 일일 퀘스트 → 오늘의 태엽 기록 순.
	questsReady: 받기만 하면 되는 퀘스트 수, questsOpen: 아직 하는 중인 퀘스트 수
]]
function Retention.nextUp(slot: any, questsReady: number, questsOpen: number): string
	local goal = Retention.nextGoal(slot)
	if goal then
		return goal
	elseif questsReady > 0 then
		return "goal.quest_claim"
	elseif questsOpen > 0 then
		return "goal.quests"
	end
	return "goal.time_attack"
end

--[[
	출석 도장판 7칸 그리기용(품질 Phase 5 일일 보상 패널). filled: 이번 판에서 찍힌 칸, today: 오늘 찍은 칸.
	7칸을 다 찍으면 다음 날부터 새 판(1칸부터). 오늘 7번째를 찍었으면 오늘은 꽉 찬 판을 보여 준다.
]]
function Retention.stampCells(
	stamps: number,
	claimedToday: boolean
): { { index: number, filled: boolean, today: boolean } }
	local total = #Retention.DAILY_TABLE
	local n = math.max(0, math.floor(stamps))
	local filled = n % total
	if filled == 0 and n > 0 and claimedToday then
		filled = total
	end
	local cells = {}
	for i = 1, total do
		table.insert(cells, { index = i, filled = i <= filled, today = claimedToday and i == filled })
	end
	return cells
end

function Retention.canClaimDaily(d: Daily, day: number): boolean
	return d.lastDay < day
end

-- 이번에 받을 칸(1..7)
function Retention.dailySlot(d: Daily): number
	return (d.stamps % #Retention.DAILY_TABLE) + 1
end

--[[
	오늘 출석 도장을 찍는다. 반환: 보상(이미 받았으면 nil), 칸 번호
	시계가 뒤로 가도(서버 날짜가 더 작아도) 두 번 주지 않는다.
]]
function Retention.claimDaily(d: Daily, day: number): (DailyReward?, number)
	if not Retention.canClaimDaily(d, day) then
		return nil, Retention.dailySlot(d)
	end
	local index = Retention.dailySlot(d)
	d.lastDay = day
	d.stamps += 1
	return Retention.DAILY_TABLE[index], index
end

return Retention
