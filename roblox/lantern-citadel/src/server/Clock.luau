--!strict
--[[
	서버 전투 시계. 기본은 os.clock. 헤드리스 통합 테스트(tests/server_flow.luau)는 set 으로 바꿔
	시간을 직접 흘린다. 저장·일일 기록처럼 날짜가 필요한 곳은 wall()(os.time)을 쓴다.
]]

local Clock = {}

local nowFn: () -> number = os.clock
local wallFn: () -> number = os.time

function Clock.now(): number
	return nowFn()
end

function Clock.wall(): number
	return wallFn()
end

function Clock.set(now: () -> number, wall: (() -> number)?)
	nowFn = now
	if wall then
		wallFn = wall
	end
end

return Clock
