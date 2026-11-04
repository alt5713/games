--!strict
--[[
	같은 서버에 친구가 있는지(판매 +10% 친구 보너스). IsFriendsWith 는 느릴 수 있어
	입장할 때 한 번씩 확인해 캐시한다. 초대 버튼은 클라이언트가 SocialService 로 띄운다.
]]

local Players = game:GetService("Players")

local Bus = require(script.Parent.Parent.Bus)

local FriendService = {}

local friends: { [Player]: { [Player]: boolean } } = {}

local function link(a: Player, b: Player)
	local ok, result = pcall(function()
		return a:IsFriendsWith(b.UserId)
	end)
	if ok and result and a.Parent and b.Parent then
		friends[a] = friends[a] or {}
		friends[b] = friends[b] or {}
		friends[a][b] = true
		friends[b][a] = true
		Bus.dirty:fire(a)
		Bus.dirty:fire(b)
	end
end

function FriendService.hasFriendInServer(player: Player): boolean
	local set = friends[player]
	return set ~= nil and next(set) ~= nil
end

function FriendService.start()
	Players.PlayerAdded:Connect(function(player)
		for _, other in Players:GetPlayers() do
			if other ~= player then
				task.spawn(link, player, other)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local set = friends[player]
		if set then
			for other in set do
				if friends[other] then
					friends[other][player] = nil
					Bus.dirty:fire(other)
				end
			end
		end
		friends[player] = nil
	end)
end

return FriendService
