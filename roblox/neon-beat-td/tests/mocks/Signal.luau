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
end

return Signal
