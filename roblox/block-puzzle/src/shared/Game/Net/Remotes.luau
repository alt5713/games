--!strict
--[[
	RemoteEvent 목록과 요청별 인자 검증·레이트 리밋.
	서버가 ReplicatedStorage.Remotes 아래에 만들고 클라이언트는 기다려 쓴다.
	RemoteFunction 은 쓰지 않는다(서버가 클라이언트 응답을 기다리지 않도록).
]]

local Shared = script.Parent.Parent.Parent
local Validate = require(Shared.Engine.Security.Validate)
local Levels = require(Shared.Levels)
local Pieces = require(Shared.Puzzle.Pieces)

local Game = script.Parent.Parent
local Monetization = require(Game.Config.Monetization)
local Sandbox = require(Game.Sandbox)
local Skins = require(Game.Config.Skins)

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

Remotes.ToServer = table.freeze({
	RequestSync = "RequestSync",
	StartLevel = "StartLevel",
	StartDaily = "StartDaily",
	StartWeekly = "StartWeekly",
	OpenSandbox = "OpenSandbox",
	Place = "Place",
	Remove = "Remove",
	Undo = "Undo",
	ResetBoard = "ResetBoard",
	LeaveBoard = "LeaveBoard",
	RequestHint = "RequestHint",
	UseSkip = "UseSkip",
	SaveBuild = "SaveBuild",
	LoadBuild = "LoadBuild",
	PublishBuild = "PublishBuild",
	LikeBuild = "LikeBuild",
	ReportBuild = "ReportBuild",
	VersusInvite = "VersusInvite",
	VersusRespond = "VersusRespond",
	SetSkin = "SetSkin",
	PromptPurchase = "PromptPurchase",
	ClaimLogin = "ClaimLogin",
	ClaimQuest = "ClaimQuest",
})

Remotes.ToClient = table.freeze({
	StateSync = "StateSync",
	BoardSync = "BoardSync",
	Hint = "Hint",
	Result = "Result",
	Notify = "Notify",
	VersusState = "VersusState",
	VersusInvited = "VersusInvited",
	Showcase = "Showcase",
	Leaderboard = "Leaderboard",
	Welcome = "Welcome",
})

export type Rule = {
	args: { Validate.Validator },
	capacity: number,
	refill: number,
}

local purchasable: { [string]: boolean } = {}
for _, pass in Monetization.passes do
	purchasable[pass.key] = true
end
for _, product in Monetization.products do
	purchasable[product.key] = true
end
local slotSet: { [string]: boolean } = {}
for _, slot in Sandbox.SLOTS do
	slotSet[slot] = true
end
local publishSet = table.clone(slotSet)
publishSet.none = true

local coord = Validate.number(-30, 30, true)
local userId = Validate.number(1, 2 ^ 53, true)

Remotes.Rules = table.freeze({
	RequestSync = { args = {}, capacity = 3, refill = 0.5 },
	StartLevel = { args = { Validate.oneOf(Levels.byId) }, capacity = 4, refill = 1 },
	StartDaily = { args = {}, capacity = 3, refill = 0.5 },
	StartWeekly = { args = {}, capacity = 3, refill = 0.5 },
	OpenSandbox = { args = {}, capacity = 3, refill = 0.5 },
	Place = {
		args = { Validate.oneOf(Pieces.byKey), Validate.number(1, 24, true), coord, coord, coord },
		capacity = 12,
		refill = 6,
	},
	Remove = { args = { Validate.number(1, 100000, true) }, capacity = 12, refill = 6 },
	Undo = { args = {}, capacity = 10, refill = 5 },
	ResetBoard = { args = {}, capacity = 3, refill = 0.5 },
	LeaveBoard = { args = {}, capacity = 3, refill = 0.5 },
	RequestHint = { args = {}, capacity = 3, refill = 0.5 },
	UseSkip = { args = {}, capacity = 2, refill = 0.2 },
	SaveBuild = {
		args = { Validate.oneOf(slotSet), Validate.oneOf(Sandbox.TITLES) },
		capacity = 3,
		refill = 0.3,
	},
	LoadBuild = { args = { Validate.oneOf(slotSet) }, capacity = 3, refill = 0.3 },
	PublishBuild = { args = { Validate.oneOf(publishSet) }, capacity = 3, refill = 0.3 },
	LikeBuild = { args = { userId }, capacity = 5, refill = 1 },
	ReportBuild = { args = { userId }, capacity = 3, refill = 0.1 },
	VersusInvite = { args = { userId, Validate.oneOf(Levels.byId) }, capacity = 3, refill = 0.2 },
	VersusRespond = { args = { userId, Validate.boolean() }, capacity = 4, refill = 0.5 },
	SetSkin = { args = { Validate.oneOf(Skins.byKey) }, capacity = 4, refill = 1 },
	PromptPurchase = { args = { Validate.oneOf(purchasable) }, capacity = 3, refill = 0.5 },
	ClaimLogin = { args = {}, capacity = 2, refill = 0.5 },
	ClaimQuest = { args = { Validate.number(1, 3, true) }, capacity = 4, refill = 1 },
} :: { [string]: Rule })

return table.freeze(Remotes)
