--!strict
--[[
	프레임 루프 줄이기(품질 Phase 8). Heartbeat·RenderStepped 마다 하지 않아도 되는 일을 hz 번만 한다.
	  local t = Throttle.new(10)
	  RunService.Heartbeat:Connect(function(dt) if Throttle.tick(t, dt) then refresh() end end)
	dt 가 아주 크면(멈췄다 돌아옴) 한 번만 참이 되고 밀린 횟수를 쌓지 않는다.
	tests/security.spec 이 클라이언트 프레임 루프가 이걸 쓰는지(허용 목록 밖) 검사한다.
]]

export type Throttle = { period: number, acc: number }

local Throttle = {}

function Throttle.new(hz: number): Throttle
	return { period = 1 / math.max(0.001, hz), acc = 0 }
end

function Throttle.tick(t: Throttle, dt: number): boolean
	t.acc += math.max(0, dt)
	if t.acc < t.period then
		return false
	end
	t.acc = math.min(t.acc - t.period, t.period) -- 밀린 시간은 한 주기까지만 남긴다
	return true
end

return Throttle
