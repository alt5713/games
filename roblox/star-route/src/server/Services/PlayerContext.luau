--!strict
--[[
	Actions 에 넘길 컨텍스트(서버 시각, 패스, 친구 보너스, 정박 정거장, 서버 시세)를 만든다.
	정박 여부는 서버가 보는 배 위치로만 판정한다(클라이언트가 "정박했다"고 말할 수 없음).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FriendService = require(script.Parent.FriendService)
local MarketService = require(script.Parent.MarketService)
local MonetizationService = require(script.Parent.MonetizationService)
local ShipService = require(script.Parent.ShipService)

local Actions = require(ReplicatedStorage.Shared.Game.Actions)

local PlayerContext = {}

function PlayerContext.build(player: Player): Actions.Context
	return {
		now = os.time(),
		passes = MonetizationService.passesFor(player),
		friendInServer = FriendService.hasFriendInServer(player),
		dockedAt = ShipService.dockedAt(player),
		market = MarketService.market(),
		premium = MonetizationService.isPremium(player),
	}
end

return PlayerContext
