--!strict
--[[
	첫 세션 리텐션·참여 규칙(순수 함수, Lune 테스트). Roblox Creator Rewards 의 두 축에 맞춘다.
	  - 일일 참여: 하루 10분 이상 플레이한 날 → "오늘 10분" 지표, 오늘의 퍼즐·무료 힌트 충전이 매일 켤 이유
	  - 신규 유저 유입: 친구 초대 링크로 들어온 신규 유저 → 초대한 사람·들어온 사람 모두 외형 보상(우정 스킨)
	보상은 모두 외형 또는 무료 힌트 1개(예시 데이터)뿐이다. 진행·별·순위에는 영향이 없다.
	체류 시간을 억지로 늘리는 장치(대기 타이머, 접속 유지 보상)는 넣지 않는다.

	튜토리얼 3단계(서버가 실제 행동으로 판정)
	  1 조각 놓기   : 아무 조각이나 작업대에 놓는다
	  2 완성하기    : 레벨 하나를 완성한다
	  3 돌려서 놓기 : R/T 로 돌린 조각(회전 번호 ≠ 1)을 놓는다
]]

local Day = require(script.Parent.Parent.Engine.Util.Day)
local Tuning = require(script.Parent.Config.Tuning)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

type Profile = ProfileTemplate.Profile

local Retention = {}

Retention.TUTORIAL = table.freeze({
	table.freeze({ key = "place", text = "tut.step1" }),
	table.freeze({ key = "clear", text = "tut.step2" }),
	table.freeze({ key = "rotate", text = "tut.step3" }),
})
Retention.TUTORIAL_STEPS = #Retention.TUTORIAL

-- 한 번만 기록하는 온보딩 퍼널(AnalyticsService:LogOnboardingFunnelStepEvent). 번호는 바꾸지 말 것.
Retention.ONBOARDING = table.freeze({
	joined = { step = 1, name = "Joined" },
	first_place = { step = 2, name = "FirstPiecePlaced" },
	first_clear = { step = 3, name = "FirstLevelCleared" },
	tutorial_done = { step = 4, name = "TutorialDone" },
	level3_clear = { step = 5, name = "Level3Cleared" },
	played_10min = { step = 6, name = "Played10Minutes" },
	level10_clear = { step = 7, name = "Level10Cleared" },
})

-- 매일 되풀이하는 퍼널(AnalyticsService:LogFunnelStepEvent). 오늘의 퍼즐 하루 단위.
Retention.DAILY_FUNNEL = "DailyPuzzle"
Retention.DAILY_STEPS = table.freeze({
	opened = { step = 1, name = "Opened" },
	first_place = { step = 2, name = "FirstPiecePlaced" },
	cleared = { step = 3, name = "Cleared" },
})

Retention.TEN_MINUTES = 600
Retention.LAPSED_DAYS = 7 -- 이만큼 안 왔다 돌아오면 "복귀 유저"로 센다(예시 데이터)
Retention.MAX_FRIENDS_TRACKED = 50

-- ── 튜토리얼 ─────────────────────────────────────────────

export type TutorialEvent = "place" | "clear"
export type TutorialResult = { advanced: boolean, step: number, done: boolean, rewardHints: number }

-- 행동 하나를 넣으면 튜토리얼이 한 단계 나아갔는지 알려 준다. rotated 는 놓은 조각의 회전 번호 ≠ 1.
function Retention.tutorialEvent(profile: Profile, event: TutorialEvent, rotated: boolean?): TutorialResult
	local tutorial = profile.tutorial
	if tutorial.done then
		return { advanced = false, step = tutorial.step, done = true, rewardHints = 0 }
	end
	local nextStep = Retention.TUTORIAL[tutorial.step + 1]
	local e: string = event
	local matches = nextStep ~= nil
		and (
			(nextStep.key == "place" and e == "place")
			or (nextStep.key == "clear" and e == "clear")
			or (nextStep.key == "rotate" and event == "place" and rotated == true)
		)
	if not matches then
		return { advanced = false, step = tutorial.step, done = false, rewardHints = 0 }
	end
	tutorial.step += 1
	local reward = 0
	if tutorial.step >= Retention.TUTORIAL_STEPS then
		tutorial.done = true
		reward = Tuning.TUTORIAL_REWARD_HINTS
		profile.hints.tokens += reward
	end
	return { advanced = true, step = tutorial.step, done = tutorial.done, rewardHints = reward }
end

function Retention.tutorialText(profile: Profile): string?
	if profile.tutorial.done then
		return nil
	end
	local step = Retention.TUTORIAL[profile.tutorial.step + 1]
	return if step then step.text else nil
end

-- ── 세션 지표 ────────────────────────────────────────────

export type SessionStart = { isNew: boolean, newDay: boolean, returning: boolean, daysAway: number }

function Retention.beginSession(profile: Profile, now: number): SessionStart
	local stats = profile.stats
	local today = Day.index(now)
	stats.sessions += 1
	local isNew = stats.sessions == 1
	local daysAway = if stats.lastDay >= 0 then today - stats.lastDay else 0
	local newDay = stats.lastDay ~= today
	if stats.firstDay < 0 then
		stats.firstDay = today
	end
	if newDay then
		stats.daysPlayed += 1
		stats.todayDay = today
		stats.todaySeconds = 0
	end
	stats.lastDay = today
	return {
		isNew = isNew,
		newDay = newDay,
		returning = not isNew and daysAway >= Retention.LAPSED_DAYS,
		daysAway = daysAway,
	}
end

export type PlayTick = { reachedTenMinutesToday: boolean, todaySeconds: number }

-- 플레이 시간을 더한다(서버 시계로 잰 초). 오늘 처음 10분을 넘긴 순간 reachedTenMinutesToday = true.
function Retention.addPlayTime(profile: Profile, now: number, seconds: number): PlayTick
	local stats = profile.stats
	local today = Day.index(now)
	seconds = math.clamp(if seconds == seconds then seconds else 0, 0, 3600)
	if stats.todayDay ~= today then
		stats.todayDay = today
		stats.todaySeconds = 0
	end
	local before = stats.todaySeconds
	stats.todaySeconds += seconds
	stats.playSeconds += seconds
	local reached = before < Retention.TEN_MINUTES and stats.todaySeconds >= Retention.TEN_MINUTES
	if reached then
		stats.tenMinuteDays += 1
	end
	return { reachedTenMinutesToday = reached, todaySeconds = stats.todaySeconds }
end

-- 오래 안 오다 돌아온 유저에게 보여 줄 "다시 왔어요" 안내(없으면 nil)
export type Welcome = { daysAway: number }

function Retention.welcomeBack(info: SessionStart, returnDays: number): Welcome?
	if info.isNew or info.daysAway < returnDays then
		return nil
	end
	return { daysAway = info.daysAway }
end

-- ── 온보딩 퍼널 ──────────────────────────────────────────

-- 아직 기록하지 않은 단계면 기록하고 { step, name } 을 돌려준다. 이미 기록했거나 모르는 키면 nil.
-- 단계마다 비트 하나(순서가 섞여도 — 예: 튜토리얼보다 레벨 3을 먼저 깨도 — 각 단계를 1번씩 기록한다).
function Retention.onboardingStep(profile: Profile, key: string): { step: number, name: string }?
	local def = Retention.ONBOARDING[key]
	if def == nil then
		return nil
	end
	local bit = 2 ^ (def.step - 1)
	local mask = profile.stats.onboarding
	if (mask // bit) % 2 == 1 then
		return nil
	end
	profile.stats.onboarding = mask + bit
	return def
end

function Retention.dailyFunnelSession(userId: number, now: number): string
	return ("daily-%d-%d"):format(Day.index(now), userId)
end

-- ── 친구 초대 보너스(외형만) ─────────────────────────────

-- 초대 링크로 들어온 신규 유저. 반환: 보상을 새로 받았는지
function Retention.acceptReferral(
	profile: Profile,
	selfUserId: number,
	referrerId: number,
	isNew: boolean
): boolean
	if not isNew or referrerId == selfUserId or referrerId <= 0 or profile.invite.referredBy ~= 0 then
		return false
	end
	profile.invite.referredBy = referrerId
	local first = not profile.invite.rewarded
	profile.invite.rewarded = true
	return first
end

-- 초대한 사람: 같은 친구는 한 번만 센다. 반환: 처음 받은 보상인지, 이번에 센 친구인지
function Retention.creditInviter(profile: Profile, friendUserId: number): (boolean, boolean)
	local invite = profile.invite
	if table.find(invite.friends, friendUserId) then
		return false, false
	end
	if #invite.friends < Retention.MAX_FRIENDS_TRACKED then
		table.insert(invite.friends, friendUserId)
	end
	invite.referrals += 1
	local first = not invite.rewarded
	invite.rewarded = true
	return first, true
end

return Retention
