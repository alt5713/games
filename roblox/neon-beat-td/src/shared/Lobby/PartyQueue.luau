--!strict
-- 로비 대기열(큐 패드) 순수 로직. 서버 LobbyService 가 Heartbeat 로 update(dt) 를 호출한다.
-- 패드마다 맵·모드가 정해져 있고, 1명 이상 올라오면 카운트다운, 4명이 차면 3초로 단축.

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

local PartyQueue = {}
PartyQueue.__index = PartyQueue

export type PadDef = { id: string, mapId: string, modeId: string }
export type Launch = { padId: string, mapId: string, modeId: string, userIds: { number } }

local FULL_COUNTDOWN = 3

function PartyQueue.new(pads: { PadDef }, countdown: number?)
	local self = setmetatable({}, PartyQueue)
	self.countdown = countdown or GameConfig.QUEUE_COUNTDOWN
	self.pads = {} :: { [string]: { def: PadDef, members: { number }, timer: number? } }
	self.playerPad = {} :: { [number]: string }
	for _, def in pads do
		assert(GameConfig.isMap(def.mapId), "unknown map " .. def.mapId)
		assert(GameConfig.isMode(def.modeId), "unknown mode " .. def.modeId)
		self.pads[def.id] = { def = def, members = {}, timer = nil }
	end
	return self
end

function PartyQueue:join(userId: number, padId: string): (boolean, string?)
	local pad = self.pads[padId]
	if not pad then
		return false, "bad_pad"
	end
	if self.playerPad[userId] == padId then
		return true, nil
	end
	if #pad.members >= GameConfig.MAX_PARTY_SIZE then
		return false, "pad_full"
	end
	self:leave(userId)
	table.insert(pad.members, userId)
	self.playerPad[userId] = padId
	if pad.timer == nil then
		pad.timer = self.countdown
	end
	if #pad.members >= GameConfig.MAX_PARTY_SIZE then
		pad.timer = math.min(pad.timer :: number, FULL_COUNTDOWN)
	end
	return true, nil
end

function PartyQueue:leave(userId: number)
	local padId = self.playerPad[userId]
	if not padId then
		return
	end
	local pad = self.pads[padId]
	local i = table.find(pad.members, userId)
	if i then
		table.remove(pad.members, i)
	end
	self.playerPad[userId] = nil
	if #pad.members == 0 then
		pad.timer = nil
	end
end

function PartyQueue:getPad(padId: string): { def: PadDef, members: { number }, timer: number? }?
	local pad = self.pads[padId]
	if not pad then
		return nil
	end
	return { def = pad.def, members = table.clone(pad.members), timer = pad.timer }
end

function PartyQueue:update(dt: number): { Launch }
	local launches: { Launch } = {}
	for padId, pad in self.pads do
		if pad.timer ~= nil then
			pad.timer -= dt
			if pad.timer <= 0 and #pad.members > 0 then
				table.insert(launches, {
					padId = padId,
					mapId = pad.def.mapId,
					modeId = pad.def.modeId,
					userIds = table.clone(pad.members),
				})
				for _, uid in pad.members do
					self.playerPad[uid] = nil
				end
				pad.members = {}
				pad.timer = nil
			end
		end
	end
	table.sort(launches, function(a, b)
		return a.padId < b.padId
	end)
	return launches
end

-- TeleportData 는 클라이언트를 거쳐 전달될 수 있으므로 매치 서버에서 반드시 재검증한다.
function PartyQueue.buildTeleportData(launch: Launch): { [string]: any }
	return { v = 1, mapId = launch.mapId, modeId = launch.modeId, party = table.clone(launch.userIds) }
end

function PartyQueue.parseTeleportData(data: any): { mapId: string, modeId: string, party: { number } }
	local result = { mapId = GameConfig.MAPS[1] :: string, modeId = "normal", party = {} :: { number } }
	if type(data) ~= "table" or data.v ~= 1 then
		return result
	end
	if GameConfig.isMap(data.mapId) then
		result.mapId = data.mapId
	end
	if GameConfig.isMode(data.modeId) then
		result.modeId = data.modeId
	end
	if type(data.party) == "table" then
		for i, uid in data.party do
			if i > 16 or #result.party >= GameConfig.MAX_PARTY_SIZE then
				break
			end
			if
				type(uid) == "number"
				and uid == math.floor(uid)
				and uid > 0
				and not table.find(result.party, uid)
			then
				table.insert(result.party, uid)
			end
		end
	end
	return result
end

return PartyQueue
