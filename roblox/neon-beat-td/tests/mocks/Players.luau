--!strict
-- Players 서비스 / Player 모킹
local Signal = require("./Signal")

local Players = {}

function Players.newPlayer(userId: number, props: { [string]: any }?)
	local p = {
		UserId = userId,
		Name = "Player" .. userId,
		DisplayName = "Player" .. userId,
		MembershipType = "None",
		AccountAge = 30,
		kicked = nil :: string?,
	}
	for k, v in props or {} do
		(p :: any)[k] = v
	end
	function p.Kick(self, reason: string?)
		self.kicked = reason or "kicked"
	end
	return p
end

function Players.new()
	local svc = {
		PlayerAdded = Signal.new(),
		PlayerRemoving = Signal.new(),
		PlayerMembershipChanged = Signal.new(),
		_players = {} :: { any },
	}
	function svc.GetPlayers(self)
		return table.clone(self._players)
	end
	function svc.GetPlayerByUserId(self, userId: number)
		for _, p in self._players do
			if p.UserId == userId then
				return p
			end
		end
		return nil
	end
	function svc.add(self, player)
		table.insert(self._players, player)
		self.PlayerAdded:Fire(player)
		return player
	end
	function svc.remove(self, player)
		local i = table.find(self._players, player)
		if i then
			table.remove(self._players, i)
		end
		self.PlayerRemoving:Fire(player)
	end
	return svc
end

return Players
