--!strict
-- RBXScriptSignal 대용 (테스트 전용)
local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {} :: { (...any) -> () } }, Signal)
end

function Signal:Connect(fn: (...any) -> ())
	table.insert(self._handlers, fn)
	local handlers = self._handlers
	return {
		Connected = true,
		Disconnect = function(conn)
			conn.Connected = false
			local i = table.find(handlers, fn)
			if i then
				table.remove(handlers, i)
			end
		end,
	}
end

function Signal:Fire(...: any)
	for _, fn in table.clone(self._handlers) do
		fn(...)
	end
	local waiting = rawget(self, "_waiting")
	if waiting then
		rawset(self, "_waiting", nil)
		for _, co in waiting do
			coroutine.resume(co, ...)
		end
	end
end

-- RBXScriptSignal:Wait() — 다음 Fire 까지 현재 코루틴을 멈춘다
function Signal:Wait(): ...any
	local waiting = rawget(self, "_waiting") or {}
	rawset(self, "_waiting", waiting)
	table.insert(waiting, coroutine.running())
	return coroutine.yield()
end

return Signal
