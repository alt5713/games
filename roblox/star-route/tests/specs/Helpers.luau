--[[
	예시 데이터: 스펙 공용 도우미. 시각·유저 id·시세는 모두 테스트용 예시 데이터다.
	(파일 이름이 .spec 이 아니라 TestEZ 가 테스트로 실행하지 않는다)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Game = ReplicatedStorage.Shared.Game

local Actions = require(Game.Actions)
local Market = require(Game.Config.Market)
local ProfileTemplate = require(Game.Data.ProfileTemplate)

local Helpers = {}

Helpers.NOW = 1800000000 -- 예시 시각

function Helpers.ctx(overrides)
	local c = {
		now = Helpers.NOW,
		passes = {},
		friendInServer = false,
		dockedAt = nil,
		market = Market.new(),
	}
	for k, v in overrides or {} do
		c[k] = v
	end
	return c
end

function Helpers.docked(stationId, overrides)
	local c = Helpers.ctx(overrides)
	c.dockedAt = stationId or "anchor_station"
	return c
end

function Helpers.profile()
	return ProfileTemplate.new()
end

function Helpers.roll(value)
	return function()
		return value
	end
end

-- 튜토리얼을 끝낸 프로필(튜토리얼 보정 없이 규칙만 볼 때)
function Helpers.veteran()
	local p = ProfileTemplate.new()
	Actions.skipTutorial(p)
	return p
end

-- 광석 n 개 싣기(수거 경로)
function Helpers.load(profile, itemId, n, c)
	for _ = 1, n do
		if Actions.collect(profile, itemId, c or Helpers.ctx()) == nil then
			return false
		end
	end
	return true
end

return Helpers
