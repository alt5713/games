--!strict
-- 클라이언트 상태 저장소 + 변경 구독. 서버가 보낸 값만 담는다 (권위는 서버).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.Localization.Strings)

local Store = {}

Store.state = {
	lang = Strings.DEFAULT :: string,
	profile = nil :: any,
	match = nil :: any, -- { mapId, modeId, origin: Vector3, totalWaves }
	snapshot = nil :: any,
	units = {} :: { any },
	selectedUnitId = nil :: number?,
	placing = nil :: any,
	reducedMotion = false,
	textScale = 1,
	sfx = true,
	dailyPopup = false, -- 출석 팝업이 열려 있는지 (가이드 순서)
	pointer = false, -- (터치) 배치 위치를 골랐는지
}

local listeners: { [string]: { (any) -> () } } = {}

function Store.on(key: string, fn: (any) -> ())
	listeners[key] = listeners[key] or {}
	table.insert(listeners[key], fn)
	return function()
		local i = table.find(listeners[key], fn)
		if i then
			table.remove(listeners[key], i)
		end
	end
end

function Store.set(key: string, value: any)
	(Store.state :: any)[key] = value
	for _, fn in (listeners[key] or {}) :: { (any) -> () } do
		task.spawn(fn, value)
	end
end

function Store.get(key: string): any
	return (Store.state :: any)[key]
end

function Store.t(key: string, args: { [string]: any }?): string
	return Strings.get(Store.state.lang, key, args)
end

return Store
