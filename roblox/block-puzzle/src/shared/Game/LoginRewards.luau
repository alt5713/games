--!strict
--[[
	출석 보상 달력(7칸, 순수 함수, tests/quests.spec.luau). 하루에 한 번 "받기"를 누르면 다음 칸 보상을 받는다.
	연속 출석이 아니라 **받은 날 수**로 칸이 넘어간다 → 하루 빠져도 진행을 잃지 않는다(아이에게 압박 주지 않기).
	보상: 힌트 토큰·스킵 토큰(게임 재화)과 7일째 외형 스킨. 결제와 무관.
]]

local Balance = require(script.Parent.Config.Balance)
local Day = require(script.Parent.Parent.Engine.Util.Day)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

type Profile = ProfileTemplate.Profile

export type Reward = Balance.CalendarReward

local LoginRewards = {}

LoginRewards.CYCLE = #Balance.LOGIN_CALENDAR

-- 다음에 받을 칸(1..7)
function LoginRewards.nextSlot(profile: Profile): number
	return profile.login.days % LoginRewards.CYCLE + 1
end

function LoginRewards.available(profile: Profile, now: number): boolean
	return profile.login.lastDay ~= Day.index(now)
end

-- 반환: 성공 여부, 받은 보상, 칸 번호
function LoginRewards.claim(profile: Profile, now: number): (boolean, Reward?, number)
	if not LoginRewards.available(profile, now) then
		return false, nil, 0
	end
	local slot = LoginRewards.nextSlot(profile)
	local reward: Reward = Balance.LOGIN_CALENDAR[slot]
	profile.login.lastDay = Day.index(now)
	profile.login.days += 1
	if reward.hints then
		profile.hints.tokens += reward.hints
	end
	if reward.skips then
		profile.skipTokens += reward.skips
	end
	if reward.unlock then
		profile.unlocks[reward.unlock] = true
	end
	return true, reward, slot
end

export type Calendar = { slot: number, available: boolean, days: number, rewards: { Reward } }

function LoginRewards.view(profile: Profile, now: number): Calendar
	return {
		slot = LoginRewards.nextSlot(profile),
		available = LoginRewards.available(profile, now),
		days = profile.login.days,
		rewards = Balance.LOGIN_CALENDAR :: any,
	}
end

return table.freeze(LoginRewards)
