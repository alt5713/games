--!strict
--[[
	재방문 루프 설정 (예시 데이터).
	  - 7일 연속 출석 보상
	  - 오늘의 의뢰 3개(매일 바뀜)
	  - 오늘의 비행 10분 보상 상자(Creator Rewards 일일 참여 기준 10분과 맞춤)
	  - 오늘의 별똥별 행성: 그 행성 판매소에서 팔면 +25%
	  - 친구와 같은 서버에 있으면 판매 +10%
]]

local DailyQuests = require(script.Parent.Parent.Parent.Engine.Rewards.DailyQuests)
local DailyReward = require(script.Parent.Parent.Parent.Engine.Rewards.DailyReward)
local Progression = require(script.Parent.Progression)

local loginRewards: { DailyReward.Reward } = {
	{ credits = 100 },
	{ credits = 200 },
	{ credits = 300 },
	{ credits = 400, boostMinutes = 10 },
	{ credits = 600 },
	{ credits = 800 },
	{ credits = 1500, boostMinutes = 30 },
}

local questPool: { DailyQuests.QuestDef } = {
	{ id = "collect_60", kind = "collect", target = 60, reward = 150 },
	{ id = "collect_150", kind = "collect", target = 150, reward = 350 },
	{ id = "stardust_40", kind = "collectItem", itemId = "stardust", target = 40, reward = 150 },
	{ id = "scrap_15", kind = "collectItem", itemId = "scrap_can", target = 15, reward = 200 },
	{ id = "sell_3", kind = "sell", target = 3, reward = 200 },
	{ id = "earn_800", kind = "earn", target = 800, reward = 300 },
	{ id = "boss_30", kind = "bossHit", target = 30, reward = 300 },
	{ id = "travel_2", kind = "travel", target = 2, reward = 150 },
}

local questById: { [string]: DailyQuests.QuestDef } = {}
for _, quest in questPool do
	questById[quest.id] = table.freeze(quest)
end

return table.freeze({
	loginRewards = table.freeze(loginRewards),
	questPool = table.freeze(questPool),
	questById = table.freeze(questById),
	QUESTS_PER_DAY = 3,
	PLAYTIME_GOAL_SECONDS = 10 * 60,
	PLAYTIME_REWARD = Progression.PLAYTIME_REWARD,
	FEATURED_ZONE_BONUS = Progression.FEATURED_ZONE_BONUS,
	FRIEND_BONUS = Progression.FRIEND_BONUS,
})
