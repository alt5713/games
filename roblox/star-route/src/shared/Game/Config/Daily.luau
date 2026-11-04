--!strict
--[[
	재방문 루프 설정 (Creator Rewards 일일 참여 대응, 예시 데이터).
	  - 7일 연속 출석 보상(크레딧 + 4·7일째 시세 정보 부스트)
	  - 오늘의 의뢰 3개(풀 11개에서 날짜 시드로 — 모든 서버가 같은 의뢰)
	  - 오늘의 비행 10분 상자(Creator Rewards 일일 참여 기준 10분과 같은 길이)
	  - 오늘의 광맥: 매일 한 채굴 장소의 희귀 노드가 3배
	  - 오늘의 수요: 매일 한 정거장의 한 광석 시세 +40%
	  - 친구와 같은 서버면 판매 +10%(친구 초대 버튼 → Creator Rewards 사용자 확장)
]]

local DailyQuests = require(script.Parent.Parent.Parent.Engine.Rewards.DailyQuests)
local DailyReward = require(script.Parent.Parent.Parent.Engine.Rewards.DailyReward)
local Progression = require(script.Parent.Progression)

local loginRewards: { DailyReward.Reward } = {
	{ credits = Progression.LOGIN_REWARDS[1] },
	{ credits = Progression.LOGIN_REWARDS[2] },
	{ credits = Progression.LOGIN_REWARDS[3] },
	{ credits = Progression.LOGIN_REWARDS[4], boostMinutes = 10 },
	{ credits = Progression.LOGIN_REWARDS[5] },
	{ credits = Progression.LOGIN_REWARDS[6] },
	{ credits = Progression.LOGIN_REWARDS[7], boostMinutes = 30 },
}

local questPool: { DailyQuests.QuestDef } = {
	{ id = "mine_10", kind = "mine", target = 10, reward = 200 },
	{ id = "mine_25", kind = "mine", target = 25, reward = 450 },
	{ id = "collect_50", kind = "collect", target = 50, reward = 220 },
	{ id = "copper_12", kind = "collectItem", itemId = "sunset_copper", target = 12, reward = 300 },
	{ id = "crystal_20", kind = "collectItem", itemId = "blue_crystal", target = 20, reward = 220 },
	{ id = "sell_3", kind = "sell", target = 3, reward = 200 },
	{ id = "earn_1500", kind = "earn", target = 1500, reward = 350 },
	{ id = "contract_1", kind = "contract", target = 1, reward = 300 },
	{ id = "trade_2", kind = "trade", target = 2, reward = 250 },
	{ id = "travel_2", kind = "travel", target = 2, reward = 220 },
	{ id = "raid_30", kind = "raidHit", target = 30, reward = 350 },
}

local questById: { [string]: DailyQuests.QuestDef } = {}
for _, quest in questPool do
	questById[quest.id] = table.freeze(quest)
end

return table.freeze({
	loginRewards = table.freeze(loginRewards),
	-- 출석 보상의 boostMinutes 는 시세 정보 부스트 시간
	LOGIN_BOOST_KIND = "intel",
	questPool = table.freeze(questPool),
	questById = table.freeze(questById),
	QUESTS_PER_DAY = 3,
	PLAYTIME_GOAL_SECONDS = Progression.PLAYTIME_GOAL_SECONDS,
	PLAYTIME_REWARD = Progression.PLAYTIME_REWARD,
	FRIEND_BONUS = Progression.FRIEND_BONUS,
})
