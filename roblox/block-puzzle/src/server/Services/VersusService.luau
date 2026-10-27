--!strict
--[[
	친구 대결: 같은 서버의 친구(또는 다른 플레이어)에게 레벨을 골라 대결을 신청한다.
	수락하면 두 사람 작업대에 같은 레벨이 열리고, 카운트다운 후 동시에 시작한다.
	진행 상황(채운 칸 수)은 0.25초마다 두 사람에게 보낸다. 힌트·스킵은 쓸 수 없다.
	신청자는 자기가 열어 둔 레벨만 고를 수 있다. 대결 결과는 승패 기록만 남고 캠페인 별에는 들어가지 않는다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)
local PuzzleService = require(script.Parent.PuzzleService)

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Levels)
local Progress = require(Shared.Game.Progress)
local Tuning = require(Shared.Game.Config.Tuning)
local Versus = require(Shared.Game.Versus)

local VersusService = {}

type Invite = { from: number, to: number, levelId: string, expires: number }

local invites: { [string]: Invite } = {}
local matches: { [number]: Versus.Match } = {}
local matchOf: { [number]: number } = {}
local nextMatchId = 1

local function inviteKey(from: number, to: number): string
	return from .. ">" .. to
end

local function playerName(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	return if player then player.DisplayName else tostring(userId)
end

local function statePayload(match: Versus.Match): { [string]: any }
	local level = Levels.byId[match.levelId]
	local total = if level then Levels.target(level).count else 0
	local players = {}
	for _, ranked in Versus.ranking(match) do
		table.insert(players, {
			userId = ranked.userId,
			name = playerName(ranked.userId),
			rank = ranked.rank,
			finished = ranked.finished,
			time = math.floor(ranked.time * 10) / 10,
			filled = ranked.filled,
			total = total,
		})
	end
	return {
		matchId = match.id,
		levelId = match.levelId,
		state = match.state,
		startIn = math.max(0, match.startAt - os.clock()),
		timeLeft = math.max(0, match.endAt - os.clock()),
		players = players,
		winner = Versus.winner(match),
	}
end

local function send(match: Versus.Match)
	local payload = statePayload(match)
	for _, userId in match.order do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			NetService.fire(player, "VersusState", payload)
		end
	end
end

local function finishMatch(match: Versus.Match)
	local winner = Versus.winner(match)
	for _, userId in match.order do
		local player = Players:GetPlayerByUserId(userId)
		local profile = player and DataService.get(player)
		if player and profile and not match.entries[userId].left then
			Progress.recordVersus(profile, winner == userId)
			PuzzleService.finishLock(player)
			Bus.dirty:fire(player)
		end
		matchOf[userId] = nil
	end
	send(match)
	matches[match.id] = nil
end

local function busy(userId: number): boolean
	return matchOf[userId] ~= nil
end

function VersusService.start()
	NetService.on("VersusInvite", function(player: Player, targetId: number, levelId: string)
		local target = Players:GetPlayerByUserId(targetId)
		local profile = DataService.get(player)
		local level = Levels.byId[levelId]
		if
			target == nil
			or target == player
			or profile == nil
			or level == nil
			or busy(targetId)
			or busy(player.UserId)
		then
			NetService.notify(player, "err.versus_target")
			return
		end
		if not Progress.isUnlocked(profile, level.number) then
			NetService.notify(player, "err.locked")
			return
		end
		invites[inviteKey(player.UserId, targetId)] = {
			from = player.UserId,
			to = targetId,
			levelId = levelId,
			expires = os.clock() + Tuning.VERSUS_INVITE_SECONDS,
		}
		NetService.fire(
			target,
			"VersusInvited",
			{ fromUserId = player.UserId, fromName = player.DisplayName, levelId = levelId }
		)
		NetService.notify(player, "msg.versus_invite_sent", { name = target.DisplayName })
	end)

	NetService.on("VersusRespond", function(player: Player, fromId: number, accept: boolean)
		local key = inviteKey(fromId, player.UserId)
		local invite = invites[key]
		invites[key] = nil
		local inviter = Players:GetPlayerByUserId(fromId)
		if invite == nil or inviter == nil or os.clock() > invite.expires then
			NetService.notify(player, "err.versus_expired")
			return
		end
		if not accept then
			NetService.notify(inviter, "msg.versus_declined", { name = player.DisplayName })
			return
		end
		if busy(fromId) or busy(player.UserId) then
			NetService.notify(player, "err.versus_target")
			return
		end
		local level = Levels.byId[invite.levelId]
		local id = nextMatchId
		nextMatchId += 1
		local match = Versus.new(
			id,
			invite.levelId,
			{ fromId, player.UserId },
			os.clock(),
			Tuning.VERSUS_COUNTDOWN,
			Tuning.VERSUS_TIME_LIMIT
		)
		matches[id] = match
		for _, userId in match.order do
			matchOf[userId] = id
			local p = Players:GetPlayerByUserId(userId)
			if p then
				PuzzleService.startLevel(p, "versus", level, id)
			end
		end
		send(match)
	end)

	Bus.boardProgress:connect(function(player: Player, filled: number)
		local id = matchOf[player.UserId]
		local match = id and matches[id]
		if match then
			Versus.progress(match, player.UserId, filled)
		end
	end)

	Bus.puzzleCompleted:connect(function(player: Player, info: { [string]: any })
		local id = matchOf[player.UserId]
		local match = id and matches[id]
		if match and info.matchId == id then
			Versus.finish(match, player.UserId, os.clock(), info.moves or 0, info.filled or 0)
			send(match)
			if match.state == "done" then
				finishMatch(match)
			end
		end
	end)

	local function leave(player: Player)
		local id = matchOf[player.UserId]
		local match = id and matches[id]
		if match then
			Versus.leave(match, player.UserId)
			matchOf[player.UserId] = nil
			if match.state == "done" then
				finishMatch(match)
			else
				send(match)
			end
		end
	end

	Bus.boardLeft:connect(function(player: Player, mode: string)
		if mode == "versus" then
			leave(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		leave(player)
		for key, invite in invites do
			if invite.from == player.UserId or invite.to == player.UserId then
				invites[key] = nil
			end
		end
	end)

	task.spawn(function()
		local lastSend = 0
		while true do
			task.wait(0.25)
			local now = os.clock()
			for _, match in matches do
				local before = match.state
				local changed = Versus.tick(match, now)
				if changed and before == "countdown" and match.state == "playing" then
					for _, userId in match.order do
						local p = Players:GetPlayerByUserId(userId)
						if p then
							PuzzleService.unlock(p)
						end
					end
				end
				if match.state == "done" then
					finishMatch(match)
				elseif changed or now - lastSend > 0.5 then
					send(match)
				end
			end
			if now - lastSend > 0.5 then
				lastSend = now
			end
		end
	end)
end

return VersusService
