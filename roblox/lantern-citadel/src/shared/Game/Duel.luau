--!strict
--[[
	동의형 결투(PvP) 규칙 — docs/pvp-consent-design.md 를 코드로 옮긴 순수 상태 기계(Roblox API 없음).

	  requested(받은 사람이 PVP_REQUEST_SECONDS 안에 수락) → countdown(PVP_COUNTDOWN) → fighting → 끝
	  - 서로 동의한 두 사람만, 둘 다 결투장(Layout.duelRing) 안에 있을 때만 서로 맞는다(canHit).
	  - 기본 꺼짐. 켜려면: 누적 플레이 PVP_MIN_PLAY_SECONDS 이상 + 지금 슬롯으로 보스를 한 번 이상 깸(신규 유저 보호).
	  - 1:1 만. 이미 결투·신청 중이면 또 못 함. 레벨 차이 PVP_MAX_LEVEL_GAP 초과면 신청 불가.
	  - 같은 상대 재신청은 PVP_REQUEST_COOLDOWN 뒤에. 거절하면 그 상대의 신청을 PVP_DECLINE_BLOCK 동안 자동 거절.
	  - 결투장 밖에 PVP_OUTSIDE_FORFEIT 초 있거나 나가면 기권. PVP_MAX_SECONDS 가 지나면 무승부.
	  - 지는 쪽도 아무것도 잃지 않는다(불씨·외형·레벨 그대로, 승패 수만 기록 — 서버가 처리).
	플레이어 키는 아무 값이나 된다(서버는 Player, 테스트는 숫자).
]]

local Tuning = require(script.Parent.Config.Tuning)

export type State = "requested" | "countdown" | "fighting"

export type Match = {
	id: number,
	a: any, -- 신청한 사람
	b: any, -- 받은 사람
	state: State,
	since: number,
	outside: { [any]: number }, -- 결투장 밖으로 나간 시각
}

-- 서버가 매번 채워 주는 한 사람의 상태
export type Info = {
	enabled: boolean, -- 결투 신청 받기 켬
	playSeconds: number,
	bossCleared: boolean,
	level: number,
	inRing: boolean,
	available: boolean, -- 살아 있음 + 보스전·협동 중 아님
}

export type Event = {
	kind: string, -- "expired" | "fight" | "finish"
	match: Match,
	winner: any?,
	reason: string?, -- finish: "defeat" | "forfeit_outside" | "left" | "time"
}

export type Registry = {
	matches: { [number]: Match },
	byPlayer: { [any]: number },
	nextId: number,
	lastRequest: { [any]: { [any]: number } },
	declinedUntil: { [any]: { [any]: number } },
}

local Duel = {}

function Duel.new(): Registry
	return { matches = {}, byPlayer = {}, nextId = 0, lastRequest = {}, declinedUntil = {} }
end

-- 신규 유저 보호: 결투 받기를 켤 수 있는지. 반환: 가능 여부, 이유("new_player" | "need_boss")
function Duel.canEnable(playSeconds: number, bossCleared: boolean): (boolean, string?)
	if playSeconds < Tuning.PVP_MIN_PLAY_SECONDS then
		return false, "new_player"
	end
	if not bossCleared then
		return false, "need_boss"
	end
	return true, nil
end

local function eligible(info: Info): (boolean, string?)
	if not info.enabled then
		return false, "off"
	end
	local ok, reason = Duel.canEnable(info.playSeconds, info.bossCleared)
	if not ok then
		return false, reason
	end
	if not info.available then
		return false, "busy"
	end
	if not info.inRing then
		return false, "ring"
	end
	return true, nil
end

function Duel.matchOf(self: Registry, player: any): Match?
	local id = self.byPlayer[player]
	return if id then self.matches[id] else nil
end

function Duel.opponent(self: Registry, player: any): any
	local match = Duel.matchOf(self, player)
	if match == nil then
		return nil
	end
	return if match.a == player then match.b else match.a
end

local function stamp(map: { [any]: { [any]: number } }, a: any, b: any): number?
	local row = map[a]
	return if row then row[b] else nil
end

local function setStamp(map: { [any]: { [any]: number } }, a: any, b: any, value: number)
	local row = map[a] or {}
	map[a] = row
	row[b] = value
end

--[[
	a 가 b 에게 결투를 신청한다.
	반환: 성공 여부, 이유
	  "self" | "busy"(둘 중 하나가 이미 결투·신청 중) | "off" | "new_player" | "need_boss" | "ring"
	  | "target_unavailable"(상대가 꺼 두었거나 보호 중 — 이유를 숨김) | "level_gap" | "cooldown" | "blocked"
]]
function Duel.request(
	self: Registry,
	a: any,
	b: any,
	infoA: Info,
	infoB: Info,
	now: number
): (boolean, string?)
	if a == b then
		return false, "self"
	end
	if self.byPlayer[a] or self.byPlayer[b] then
		return false, "busy"
	end
	local okA, reasonA = eligible(infoA)
	if not okA then
		return false, reasonA
	end
	-- 상대가 왜 안 되는지는 알려 주지 않는다(꺼 둠·신규 보호를 드러내지 않음)
	if not (eligible(infoB)) then
		return false, "target_unavailable"
	end
	if math.abs(infoA.level - infoB.level) > Tuning.PVP_MAX_LEVEL_GAP then
		return false, "level_gap"
	end
	local blocked = stamp(self.declinedUntil, b, a)
	if blocked and now < blocked then
		return false, "blocked"
	end
	local last = stamp(self.lastRequest, a, b)
	if last and now - last < Tuning.PVP_REQUEST_COOLDOWN then
		return false, "cooldown"
	end
	setStamp(self.lastRequest, a, b, now)
	self.nextId += 1
	local match: Match = { id = self.nextId, a = a, b = b, state = "requested", since = now, outside = {} }
	self.matches[match.id] = match
	self.byPlayer[a] = match.id
	self.byPlayer[b] = match.id
	return true, nil
end

local function remove(self: Registry, match: Match)
	self.matches[match.id] = nil
	if self.byPlayer[match.a] == match.id then
		self.byPlayer[match.a] = nil
	end
	if self.byPlayer[match.b] == match.id then
		self.byPlayer[match.b] = nil
	end
end

--[[
	b 가 a 의 신청에 답한다. 수락하면 countdown 이 시작된다(둘 다 다시 조건 확인).
	반환: 성공 여부, 이유("no_request" | 조건 실패 이유)
]]
function Duel.respond(
	self: Registry,
	b: any,
	a: any,
	accept: boolean,
	infoA: Info,
	infoB: Info,
	now: number
): (boolean, string?)
	local match = Duel.matchOf(self, b)
	if match == nil or match.state ~= "requested" or match.b ~= b or match.a ~= a then
		return false, "no_request"
	end
	if not accept then
		remove(self, match)
		setStamp(self.declinedUntil, b, a, now + Tuning.PVP_DECLINE_BLOCK)
		return true, "declined"
	end
	local okB, reasonB = eligible(infoB)
	if not okB then
		return false, reasonB
	end
	if not (eligible(infoA)) then
		remove(self, match)
		return false, "target_unavailable"
	end
	match.state = "countdown"
	match.since = now
	return true, nil
end

-- 둘 다 같은 결투에서 싸우는 중일 때만 true(판정의 유일한 문)
function Duel.canHit(self: Registry, attacker: any, victim: any): boolean
	local match = Duel.matchOf(self, attacker)
	return match ~= nil and match.state == "fighting" and Duel.opponent(self, attacker) == victim
end

local function finish(self: Registry, match: Match, winner: any, reason: string): Event
	remove(self, match)
	return { kind = "finish", match = match, winner = winner, reason = reason }
end

-- 한쪽이 졌다(체력 0). 반환: 끝 이벤트(그 사람이 결투 중이 아니면 nil)
function Duel.defeat(self: Registry, loser: any): Event?
	local match = Duel.matchOf(self, loser)
	if match == nil or match.state ~= "fighting" then
		return nil
	end
	return finish(self, match, Duel.opponent(self, loser), "defeat")
end

-- 나갔다(퇴장·쓰러짐 등). 신청 단계면 조용히 취소, 결투 중이면 상대 승리.
function Duel.leave(self: Registry, player: any): Event?
	local match = Duel.matchOf(self, player)
	if match == nil then
		return nil
	end
	if match.state == "requested" then
		remove(self, match)
		return { kind = "expired", match = match }
	end
	return finish(self, match, Duel.opponent(self, player), "left")
end

--[[
	시간을 흘린다. inRing(player) 는 지금 결투장 안에 있는지 서버가 알려 준다.
	반환: 이벤트 목록
]]
function Duel.step(self: Registry, now: number, inRing: (any) -> boolean): { Event }
	local events: { Event } = {}
	local ids = {}
	for id in self.matches do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local match = self.matches[id]
		if match.state == "requested" then
			if now - match.since >= Tuning.PVP_REQUEST_SECONDS then
				remove(self, match)
				table.insert(events, { kind = "expired", match = match })
			end
		else
			-- 결투장 밖 기권(카운트다운 중에도)
			local forfeiter = nil
			for _, player in { match.a, match.b } do
				if inRing(player) then
					match.outside[player] = nil
				else
					local since = match.outside[player] or now
					match.outside[player] = since
					if now - since >= Tuning.PVP_OUTSIDE_FORFEIT and forfeiter == nil then
						forfeiter = player
					end
				end
			end
			if forfeiter ~= nil then
				local winner = if forfeiter == match.a then match.b else match.a
				table.insert(events, finish(self, match, winner, "forfeit_outside"))
			elseif match.state == "countdown" and now - match.since >= Tuning.PVP_COUNTDOWN then
				match.state = "fighting"
				match.since = now
				table.insert(events, { kind = "fight", match = match })
			elseif match.state == "fighting" and now - match.since >= Tuning.PVP_MAX_SECONDS then
				table.insert(events, finish(self, match, nil, "time"))
			end
		end
	end
	return events
end

return Duel
