--!strict
-- 제어 가능한 가짜 시계 (레이트 리밋/세션 락 테스트용)
local Clock = {}

function Clock.new(start: number?)
	local c = { t = start or 1000 }
	function c.now(): number
		return c.t
	end
	function c.advance(dt: number)
		c.t += dt
	end
	return c
end

return Clock
