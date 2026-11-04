--!strict
--[[
	[C 확장 포인트 — 인터페이스만] 채굴 노드.

	C(별광맥 항로)에서는 소행성(노드)을 "압력 게이지"로 파쇄해 조각을 만들고, 조각은 A 와 같은
	Suction 으로 수거한다. 이 파일은 그 노드가 지켜야 할 모양(타입)과 등록 창구만 정의한다.
	A 는 노드를 쓰지 않으므로 레지스트리는 비어 있다. 파쇄 판정 로직은 C 에서 구현한다.

	구현 예시(C 쪽):
		MiningNode.register({
			id = "blue_crystal_rock",
			hardness = 3,           -- 필요한 레이저 단계(Types.ShipStats.power 재사용 가능)
			pressureWindow = { 0.6, 0.8 }, -- 초록 칸(0..1)
			yields = { { itemId = "blue_crystal", min = 2, max = 4 } },
			respawnSeconds = 60,
		})
]]

export type Yield = { itemId: string, min: number, max: number }

export type NodeDef = {
	id: string,
	hardness: number,
	pressureWindow: { number }, -- { 시작, 끝 } 0..1
	yields: { Yield },
	respawnSeconds: number,
}

-- C 에서 구현할 파쇄 판정기 모양
export type Breaker = {
	-- 압력 값(0..1)을 서버가 받은 시각 기준으로 판정해 성공 여부와 조각 목록을 돌려준다.
	tryBreak: (self: Breaker, node: NodeDef, pressure: number, laserPower: number) -> (boolean, { Yield }),
}

local MiningNode = {}

local registry: { [string]: NodeDef } = {}

function MiningNode.validate(def: any): (boolean, string?)
	if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then
		return false, "id"
	end
	if type(def.hardness) ~= "number" or def.hardness < 1 then
		return false, "hardness"
	end
	local window = def.pressureWindow
	if type(window) ~= "table" or type(window[1]) ~= "number" or type(window[2]) ~= "number" then
		return false, "pressureWindow"
	end
	if window[1] < 0 or window[2] > 1 or window[1] >= window[2] then
		return false, "pressureWindow"
	end
	if type(def.yields) ~= "table" or #def.yields == 0 then
		return false, "yields"
	end
	for _, yield in def.yields do
		if
			type(yield.itemId) ~= "string"
			or type(yield.min) ~= "number"
			or type(yield.max) ~= "number"
			or yield.min > yield.max
		then
			return false, "yields"
		end
	end
	if type(def.respawnSeconds) ~= "number" or def.respawnSeconds < 0 then
		return false, "respawnSeconds"
	end
	return true, nil
end

function MiningNode.register(def: NodeDef)
	local ok, field = MiningNode.validate(def)
	assert(ok, "invalid mining node: " .. tostring(field))
	assert(registry[def.id] == nil, "duplicate mining node " .. def.id)
	registry[def.id] = table.freeze(table.clone(def))
end

function MiningNode.get(id: string): NodeDef?
	return registry[id]
end

function MiningNode.all(): { [string]: NodeDef }
	return table.clone(registry)
end

-- 테스트 전용
function MiningNode._clear()
	table.clear(registry)
end

-- Breaker 구현체가 인터페이스를 지키는지
function MiningNode.conformsBreaker(breaker: any): boolean
	return type(breaker) == "table" and type(breaker.tryBreak) == "function"
end

return MiningNode
