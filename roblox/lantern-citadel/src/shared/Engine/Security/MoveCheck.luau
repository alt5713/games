--!strict
--[[
	이동 속도 검사(가벼운 순간이동·속도 핵 방어). 캐릭터 이동은 클라이언트가 하므로
	서버는 매 프레임 위치를 보고 허용 속도보다 빠른 이동이 이어지면 마지막 정상 위치로 되돌린다.
	떨어지는 것(세로)은 따로 크게 허용한다. 서버가 직접 옮긴 경우(부활·소환)는 teleport 로 알린다.
]]

export type State = {
	lastX: number,
	lastY: number,
	lastZ: number,
	goodX: number,
	goodY: number,
	goodZ: number,
	strikes: number,
}

export type Verdict = "ok" | "suspect" | "rewind"

local MoveCheck = {}

local FALL_ALLOWANCE = 220 -- 초당 세로 허용

function MoveCheck.new(x: number, y: number, z: number): State
	return { lastX = x, lastY = y, lastZ = z, goodX = x, goodY = y, goodZ = z, strikes = 0 }
end

function MoveCheck.teleport(self: State, x: number, y: number, z: number)
	self.lastX, self.lastY, self.lastZ = x, y, z
	self.goodX, self.goodY, self.goodZ = x, y, z
	self.strikes = 0
end

function MoveCheck.step(
	self: State,
	x: number,
	y: number,
	z: number,
	dt: number,
	maxSpeed: number,
	maxStrikes: number
): Verdict
	if dt <= 0 then
		return "ok"
	end
	local dx, dz = x - self.lastX, z - self.lastZ
	local dy = y - self.lastY
	local horizontal = math.sqrt(dx * dx + dz * dz) / dt
	local upward = math.max(0, dy) / dt
	local downward = math.max(0, -dy) / dt
	self.lastX, self.lastY, self.lastZ = x, y, z
	local tooFast = horizontal > maxSpeed or upward > maxSpeed * 1.5 or downward > FALL_ALLOWANCE
	if not tooFast then
		self.strikes = math.max(0, self.strikes - 1)
		if self.strikes == 0 then
			self.goodX, self.goodY, self.goodZ = x, y, z
		end
		return "ok"
	end
	self.strikes += 1
	if self.strikes >= maxStrikes then
		self.strikes = 0
		self.lastX, self.lastY, self.lastZ = self.goodX, self.goodY, self.goodZ
		return "rewind"
	end
	return "suspect"
end

return MoveCheck
