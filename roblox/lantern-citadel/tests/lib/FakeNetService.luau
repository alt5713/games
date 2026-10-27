--!nonstrict
--[[
	tests/server_flow.luau 전용 NetService 대체품. 진짜 NetService 와 같은 RemoteGuard(레이트 리밋 → 인자 검증)를
	거쳐 핸들러를 부르고, 서버가 클라이언트로 보낸 메시지를 기록한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Game.Net.Remotes)
local RemoteGuard = require(game:GetService("ServerScriptService").Server.Engine.RemoteGuard)

local FakeNet = { handlers = {}, sent = {}, clock = 0, violations = {} }

FakeNet.guard = RemoteGuard.new({
	now = function()
		return FakeNet.clock
	end,
	onViolation = function(player, remote, kind)
		table.insert(FakeNet.violations, { player = player, remote = remote, kind = kind })
	end,
})

function FakeNet.init() end
function FakeNet.start() end

function FakeNet.on(name, handler)
	assert(Remotes.ToServer[name], "unknown ToServer remote " .. name)
	assert(Remotes.Rules[name], "missing rule " .. name)
	local wrapped = RemoteGuard.wrap(FakeNet.guard, name, Remotes.Rules[name], handler)
	local previous = FakeNet.handlers[name]
	if previous then
		-- 같은 원격에 핸들러가 여럿이면 모두 부른다(진짜 RemoteEvent 와 같음)
		FakeNet.handlers[name] = function(...)
			local a = previous(...)
			local b = wrapped(...)
			return a and b
		end
	else
		FakeNet.handlers[name] = wrapped
	end
end

-- 클라이언트가 보낸 것처럼 부른다. 반환: 핸들러까지 갔는지
function FakeNet.call(player, name, ...)
	FakeNet.clock += 1 -- 레이트 리밋에 걸리지 않게 시간을 흘린다
	local handler = FakeNet.handlers[name]
	assert(handler, "no handler " .. name)
	return handler(player, ...)
end

-- 시간을 흘리지 않고 연달아 부른다(레이트 리밋 시험)
function FakeNet.burst(player, name, ...)
	return FakeNet.handlers[name](player, ...)
end

function FakeNet.fire(player, name, ...)
	assert(Remotes.ToClient[name], "unknown ToClient remote " .. name)
	table.insert(FakeNet.sent, { player = player, name = name, args = table.pack(...) })
end

function FakeNet.fireAll(name, ...)
	FakeNet.fire(nil, name, ...)
end

function FakeNet.fireList(players, name, ...)
	for _, player in players do
		FakeNet.fire(player, name, ...)
	end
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

-- name 메시지 중 첫 인자가 arg1 인 것의 개수(arg1 이 nil 이면 전부)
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

-- 보스 신호(BossCue)처럼 첫 인자가 표인 메시지에서 kind 를 찾는다
function FakeNet.countKind(player, name, kind)
	local n = 0
	for _, m in FakeNet.sent do
		if
			m.name == name
			and (player == nil or m.player == player)
			and type(m.args[1]) == "table"
			and m.args[1].kind == kind
		then
			n += 1
		end
	end
	return n
end

function FakeNet.mark()
	return #FakeNet.sent
end

function FakeNet.since(mark, player, name)
	local list = {}
	for i = mark + 1, #FakeNet.sent do
		local m = FakeNet.sent[i]
		if m.name == name and (player == nil or m.player == player) then
			table.insert(list, m.args)
		end
	end
	return list
end

return FakeNet
