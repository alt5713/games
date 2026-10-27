--!strict
--[[
	서버가 보낸 최신 상태와 변경 구독.
	  state    : 진행 요약(Snapshot)
	  signs    : 도움 표식을 놓은 사람 목록
	  ranking  : 오늘의 타임어택 순위
	  lockTarget : 지금 고정한 대상(Model) 또는 nil
]]

local Store = {}

Store.state = nil :: { [string]: any }?
Store.signs = {} :: { any }
Store.ranking = nil :: { [string]: any }?
Store.lockTarget = nil :: Model?

local listeners: { [string]: { (any) -> () } } = {}

function Store.set(key: string, value: any)
	(Store :: any)[key] = value
	for _, fn in table.clone(listeners[key] or {}) do
		task.spawn(fn, value)
	end
end

function Store.subscribe(key: string, fn: (any) -> ())
	listeners[key] = listeners[key] or {}
	table.insert(listeners[key], fn)
	local current = (Store :: any)[key]
	if current ~= nil then
		task.spawn(fn, current)
	end
end

return Store
