--!strict
--[[
	고스트 미리보기 계산 건너뛰기(순수 함수, tests/security.spec.luau 의 성능 묶음).
	마우스·손가락·카메라·선택 조각·회전·층·판 버전이 그대로면 지난 프레임 결과를 다시 쓴다
	→ 가만히 있을 때 매 프레임 레이캐스트를 하지 않는다(모바일 배터리·발열).
]]

export type Key = {
	px: number,
	py: number,
	cam: { number }?,
	piece: string?,
	rot: number,
	layer: number,
	version: number,
}

local HoverCache = {}

HoverCache.PIXEL_EPSILON = 0.5
HoverCache.CAMERA_EPSILON = 1e-3

function HoverCache.key(
	px: number,
	py: number,
	cam: { number }?,
	piece: string?,
	rot: number,
	layer: number,
	version: number
): Key
	return { px = px, py = py, cam = cam, piece = piece, rot = rot, layer = layer, version = version }
end

-- cam = { 위치 x, y, z, 바라보는 방향 x, y, z } (Roblox 타입 없이 숫자만 — Lune 에서 테스트)
local function sameCamera(a: { number }?, b: { number }?): boolean
	if a == nil or b == nil then
		return a == b
	end
	local ca, cb = a :: { number }, b :: { number }
	for i = 1, 6 do
		if math.abs((ca[i] or 0) - (cb[i] or 0)) > HoverCache.CAMERA_EPSILON then
			return false
		end
	end
	return true
end

function HoverCache.same(a: Key?, b: Key): boolean
	if a == nil then
		return false
	end
	local prev = a :: Key
	return math.abs(prev.px - b.px) <= HoverCache.PIXEL_EPSILON
		and math.abs(prev.py - b.py) <= HoverCache.PIXEL_EPSILON
		and prev.piece == b.piece
		and prev.rot == b.rot
		and prev.layer == b.layer
		and prev.version == b.version
		and sameCamera(prev.cam, b.cam)
end

return table.freeze(HoverCache)
