--!strict
--[[
	서버가 보낸 최신 상태와 변경 구독.
	  state       : 프로필 요약(Snapshot)
	  board       : 지금 판(BoardSync) 또는 nil
	  showcase    : 전시 작품 목록
	  leaderboard : 주간 대결 순위
]]

local Store = {}

Store.state = nil :: { [string]: any }?
Store.board = nil :: { [string]: any }?
Store.showcase = {} :: { any }
Store.leaderboard = nil :: { [string]: any }?
Store.versus = nil :: { [string]: any }?

local listeners: { [string]: { (any) -> () } } = {}

function Store.set(key: string, value: any)
	(Store :: any)[key] = value
	local list = listeners[key]
	if list == nil then
		return
	end
	for _, fn in table.clone(list) do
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
