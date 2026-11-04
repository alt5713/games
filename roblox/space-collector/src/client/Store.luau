--!strict
--[[
	서버가 보낸 최신 상태(Snapshot)와 변경 구독.
]]

local Store = {}

Store.state = nil :: { [string]: any }?
Store.boss = nil :: { [string]: any }?
Store.leaderboard = {} :: { any }

local listeners: { (any) -> () } = {}

function Store.set(state: { [string]: any })
	Store.state = state
	for _, fn in table.clone(listeners) do
		task.spawn(fn, state)
	end
end

function Store.subscribe(fn: (any) -> ())
	table.insert(listeners, fn)
	if Store.state then
		task.spawn(fn, Store.state)
	end
end

return Store
