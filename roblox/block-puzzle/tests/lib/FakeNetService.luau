--!nonstrict
--[[
	tests/server_flow.luau 전용 NetService 대체품. 진짜 NetService 와 같은 RemoteGuard(레이트 리밋 → 인자 검증)를
	거쳐 핸들러를 부르고, 서버가 클라이언트로 보낸 메시지를 기록한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)
local RemoteGuard = require(game:GetService("ServerScriptService").Server.Engine.RemoteGuard)

local FakeNet = { handlers = {}, sent = {}, clock = 0 }

local guard = RemoteGuard.new({
	now = function()
		return FakeNet.clock
	end,
})

function FakeNet.init() end
function FakeNet.start() end

function FakeNet.on(name, handler)
	assert(Remotes.ToServer[name], "unknown ToServer remote " .. name)
	assert(Remotes.Rules[name], "missing rule " .. name)
	FakeNet.handlers[name] = RemoteGuard.wrap(guard, name, Remotes.Rules[name], handler)
end

-- 클라이언트가 보낸 것처럼 부른다. 반환: 핸들러까지 갔는지
function FakeNet.call(player, name, ...)
	FakeNet.clock += 1 -- 레이트 리밋에 걸리지 않게 시간을 흘린다
	local handler = FakeNet.handlers[name]
	assert(handler, "no handler " .. name)
	return handler(player, ...)
end

function FakeNet.fire(player, name, ...)
	assert(Remotes.ToClient[name], "unknown ToClient remote " .. name)
	table.insert(FakeNet.sent, { player = player, name = name, args = table.pack(...) })
end

function FakeNet.fireAll(name, ...)
	FakeNet.fire(nil, name, ...)
end

function FakeNet.notify(player, key, args)
	FakeNet.fire(player, "Notify", key, args or {})
end

function FakeNet.last(player, name)
	for i = #FakeNet.sent, 1, -1 do
		local m = FakeNet.sent[i]
		if m.name == name and (player == nil or m.player == player or m.player == nil) then
			return m.args[1], m.args
		end
	end
	return nil
end

function FakeNet.count(player, name, arg1)
	local n = 0
	for _, m in FakeNet.sent do
		if
			m.name == name
			and (player == nil or m.player == player)
			and (arg1 == nil or m.args[1] == arg1)
		then
			n += 1
		end
	end
	return n
end

return FakeNet
