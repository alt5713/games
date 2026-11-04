--!strict
--[[
	Actions 에 넘길 컨텍스트(서버 시각, 패스, 친구 보너스, 판매 패드 근처 여부)를 만든다.
	판매 가능 여부는 서버가 검증한 배 위치(ShipService.trustedPosition)로만 판정한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FriendService = require(script.Parent.FriendService)
local MonetizationService = require(script.Parent.MonetizationService)
local ShipService = require(script.Parent.ShipService)
local WorldService = require(script.Parent.WorldService)

local Actions = require(ReplicatedStorage.Shared.Game.Actions)

local PlayerContext = {}

function PlayerContext.build(player: Player): Actions.Context
	local position = ShipService.trustedPosition(player)
	return {
		now = os.time(),
		passes = MonetizationService.passesFor(player),
		friendInServer = FriendService.hasFriendInServer(player),
		premium = MonetizationService.isPremium(player),
		atSellPad = if position and ShipService.isSeated(player)
			then WorldService.padZoneNear(position)
			else nil,
	}
end

return PlayerContext
