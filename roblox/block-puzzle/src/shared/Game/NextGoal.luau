--!strict
--[[
	"다음 목표" 한 줄(순수 함수, tests/quests.spec.luau). 로비·판 위 어디서나 늘 보이게 해서 "이제 뭐 하지?"를 없앤다.
	우선순위: 튜토리얼 → 출석 받기 → 다 한 퀘스트 받기 → 다음 레벨 → 오늘의 퍼즐 → 별 3개 도전 → 자유 모드
]]

local Levels = require(script.Parent.Parent.Levels)
local DailyQuests = require(script.Parent.DailyQuests)
local LoginRewards = require(script.Parent.LoginRewards)
local Progress = require(script.Parent.Progress)
local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)

export type Goal = { kind: string, textKey: string, args: { [string]: any }, levelId: string? }

local NextGoal = {}

function NextGoal.compute(profile: ProfileTemplate.Profile, now: number): Goal
	if not profile.tutorial.done then
		return { kind = "tutorial", textKey = "goal.tutorial", args = {} }
	end
	if LoginRewards.available(profile, now) then
		return { kind = "login", textKey = "goal.login", args = {} }
	end
	local claimable = DailyQuests.claimable(profile, now)
	if claimable > 0 then
		return { kind = "quest", textKey = "goal.quest", args = { count = claimable } }
	end
	for _, level in Levels.list do
		if Progress.isUnlocked(profile, level.number) and not Progress.isPassed(profile, level) then
			return {
				kind = "level",
				textKey = "goal.level",
				args = { number = level.number, name = level.name },
				levelId = level.id,
			}
		end
	end
	if not Progress.dailyDone(profile, now) then
		return { kind = "daily", textKey = "goal.daily", args = {} }
	end
	for _, level in Levels.list do
		local record = profile.levels[level.id]
		if record and record.stars < 3 then
			return {
				kind = "three_star",
				textKey = "goal.three_star",
				args = { number = level.number, name = level.name },
				levelId = level.id,
			}
		end
	end
	return { kind = "sandbox", textKey = "goal.sandbox", args = {} }
end

return table.freeze(NextGoal)
