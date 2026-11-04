--!strict
--[[
	RemoteEvent 이름 목록. 서버가 ReplicatedStorage.Remotes 아래에 만들고 클라이언트는 기다려 쓴다.
	ToServer: 클라이언트 → 서버 요청(모두 서버에서 검증·레이트 리밋)
	ToClient: 서버 → 클라이언트 알림
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)
local CosmeticCatalog = require(script.Parent.Parent.Cosmetics.Catalog)
local Catalog = require(script.Parent.Parent.Trainees.Catalog)
local DailyQuests = require(script.Parent.Parent.Rewards.DailyQuests)
local Show = require(script.Parent.Parent.Performance.Show)
local Validate = require(script.Parent.Parent.Security.Validate)

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

-- SetSetting 으로 바꿀 수 있는 설정 키 (프로필 settings 와 같은 이름)
Remotes.SETTINGS = table.freeze({ sfx = true, reducedMotion = true })

Remotes.ToServer = table.freeze({
	Purchase = "Purchase",
	Collect = "Collect",
	Rebirth = "Rebirth",
	DrawTrainee = "DrawTrainee",
	SetLineup = "SetLineup",
	PerformShow = "PerformShow",
	ClaimDaily = "ClaimDaily",
	RequestSync = "RequestSync",
	EquipCosmetic = "EquipCosmetic",
	ClaimQuest = "ClaimQuest",
	SetSetting = "SetSetting",
})

Remotes.ToClient = table.freeze({
	StateSync = "StateSync",
	Notify = "Notify",
	DrawResult = "DrawResult",
	ShowResult = "ShowResult",
	Celebrate = "Celebrate",
	OfflineReport = "OfflineReport",
})

export type Rule = {
	args: { Validate.Validator },
	capacity: number, -- 순간 허용 횟수
	refill: number, -- 초당 회복량
}

--[[
	ToServer 원격별 인자 검증과 레이트 리밋 (수치는 사람 손 속도 기준의 여유 있는 값).
	여기에 없는 원격은 NetService 가 등록을 거부한다.
]]
Remotes.Rules = table.freeze({
	Purchase = { args = { Validate.oneOf(Buildings.byId) }, capacity = 5, refill = 2 },
	Collect = { args = {}, capacity = 5, refill = 2 },
	Rebirth = { args = {}, capacity = 2, refill = 0.2 },
	DrawTrainee = { args = {}, capacity = 3, refill = 1 },
	SetLineup = {
		args = { Validate.array(Validate.oneOf(Catalog.byId), Show.LINEUP_MAX) },
		capacity = 5,
		refill = 1,
	},
	PerformShow = { args = {}, capacity = 2, refill = 0.5 },
	ClaimDaily = { args = {}, capacity = 2, refill = 0.2 },
	RequestSync = { args = {}, capacity = 3, refill = 0.5 },
	EquipCosmetic = { args = { Validate.oneOf(CosmeticCatalog.byId) }, capacity = 3, refill = 0.5 },
	-- 품질 Phase 5: 일일 퀘스트 받기 (1..3 정수만)
	ClaimQuest = { args = { Validate.number(1, DailyQuests.COUNT, true) }, capacity = 3, refill = 0.5 },
	-- 품질 Phase 8: 설정(효과음·움직임 줄이기) — 키 허용 목록 + 불리언만
	SetSetting = { args = { Validate.oneOf(Remotes.SETTINGS), Validate.boolean() }, capacity = 4, refill = 1 },
} :: { [string]: Rule })

return table.freeze(Remotes)
