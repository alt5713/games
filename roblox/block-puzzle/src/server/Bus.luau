--!strict
--[[
	서버 서비스 사이의 작은 이벤트 버스(순환 require 를 피하려고 씀).
	  dirty(player)        : 프로필이 바뀌었으니 상태를 다시 보내라
	  profileLoaded(player): 프로필 로드 완료
	  playerLeaving(player): 저장 직전 정리
]]

export type Signal = {
	connect: (self: Signal, fn: (...any) -> ()) -> () -> (),
	fire: (self: Signal, ...any) -> (),
}

local function newSignal(): Signal
	local listeners: { (...any) -> () } = {}
	local signal = {}
	function signal.connect(_self: Signal, fn: (...any) -> ()): () -> ()
		table.insert(listeners, fn)
		return function()
			local index = table.find(listeners, fn)
			if index then
				table.remove(listeners, index)
			end
		end
	end
	function signal.fire(_self: Signal, ...: any)
		for _, fn in table.clone(listeners) do
			task.spawn(fn, ...)
		end
	end
	return signal :: Signal
end

return {
	dirty = newSignal(),
	profileLoaded = newSignal(),
	playerLeaving = newSignal(),
	newSignal = newSignal,
}
