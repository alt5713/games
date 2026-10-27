--!strict
--[[
	결정적 난수. 같은 날·같은 주에 모든 서버가 같은 "오늘의 퍼즐"·"주간 대결" 레벨을 고르도록 시드를 쓴다.
	Roblox Random 이 없는 Lune 테스트에서도 같은 결과가 나와야 해서 직접 구현했다(32비트 xorshift).
]]

export type Rng = { state: number }

local Hash = {}

function Hash.string(text: string): number
	local h = 2166136261
	for i = 1, #text do
		h = bit32.bxor(h, string.byte(text, i))
		h = (h * 16777619) % 4294967296
	end
	return h
end

function Hash.rng(seed: number): Rng
	local state = math.floor(seed) % 4294967296
	if state == 0 then
		state = 0x9E3779B9
	end
	return { state = state }
end

-- [0, 1) 실수
function Hash.next(rng: Rng): number
	local x = rng.state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	rng.state = x
	return x / 4294967296
end

-- 1..n 정수
function Hash.int(rng: Rng, n: number): number
	return math.floor(Hash.next(rng) * n) + 1
end

-- weights: { 가중치 } 중 하나의 인덱스. 합이 0 이면 nil
function Hash.weighted(rng: Rng, weights: { number }): number?
	local total = 0
	for _, w in weights do
		total += math.max(0, w)
	end
	if total <= 0 then
		return nil
	end
	local roll = Hash.next(rng) * total
	for index, w in weights do
		roll -= math.max(0, w)
		if roll < 0 then
			return index
		end
	end
	return #weights
end

return Hash
