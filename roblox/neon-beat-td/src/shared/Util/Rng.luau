--!strict
-- 결정적 난수 생성기 (mulberry32). 테스트 재현성과 서버/헤드리스 동일 동작을 위해 사용.
-- 소환 같은 실제 확률 판정은 서버에서만 수행한다. 시드는 서버가 정한다.

local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { state: number }, Rng))

local function imul(a: number, b: number): number
	-- 32비트 정수 곱 (JS Math.imul 동일)
	local aHi, aLo = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
	local bHi, bLo = bit32.rshift(b, 16), bit32.band(b, 0xFFFF)
	local lo = aLo * bLo
	local mid = bit32.band(aHi * bLo + aLo * bHi, 0xFFFF)
	return bit32.band(lo + bit32.lshift(mid, 16), 0xFFFFFFFF)
end

function Rng.new(seed: number?): Rng
	local s = math.floor(seed or (os.clock() * 1e6)) % 4294967296
	return setmetatable({ state = s }, Rng)
end

-- [0, 1) 실수
function Rng.next(self: Rng): number
	self.state = bit32.band(self.state + 0x6D2B79F5, 0xFFFFFFFF)
	local t = self.state
	t = imul(bit32.bxor(t, bit32.rshift(t, 15)), bit32.bor(t, 1))
	t = bit32.bxor(t, t + imul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61)))
	t = bit32.band(t, 0xFFFFFFFF)
	return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
end

-- [min, max] 정수
function Rng.int(self: Rng, min: number, max: number): number
	return min + math.floor(self:next() * (max - min + 1))
end

function Rng.pick<T>(self: Rng, list: { T }): T
	return list[self:int(1, #list)]
end

return Rng
