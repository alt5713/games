--!strict
--[[
	터치 대상 크기 규칙 (모바일). 화면이 작으면 UIScale 이 MIN_SCALE 까지 줄어드는데,
	그때도 버튼이 MIN_PHYSICAL(48px, Android 48dp·iOS 44pt 권장 이상) 아래로 작아지지 않게 한다.
	Components.button 은 UISizeConstraint 로 SIZE × SIZE 미만이 되지 않게 강제한다.
]]

local TouchTarget = {}

TouchTarget.SIZE = 64 -- UIScale 적용 전 최소 버튼 크기(px)
TouchTarget.MIN_SCALE = 0.75
TouchTarget.MAX_SCALE = 1.25
TouchTarget.MIN_PHYSICAL = 48
TouchTarget.BASE_RESOLUTION = Vector2.new(1280, 720)

-- 화면 크기에 맞는 UIScale (긴 변·짧은 변 중 더 작은 비율)
function TouchTarget.scaleFor(viewport: Vector2): number
	local ratio =
		math.min(viewport.X / TouchTarget.BASE_RESOLUTION.X, viewport.Y / TouchTarget.BASE_RESOLUTION.Y)
	return math.clamp(ratio, TouchTarget.MIN_SCALE, TouchTarget.MAX_SCALE)
end

-- UIScale 적용 후 실제 크기
function TouchTarget.physical(size: number, scale: number): number
	return size * scale
end

-- 가장 작은 화면에서도 충분히 큰지
function TouchTarget.isLargeEnough(size: number): boolean
	return TouchTarget.physical(size, TouchTarget.MIN_SCALE) >= TouchTarget.MIN_PHYSICAL
end

-- 하단 버튼 바가 몇 줄로 접히는지 (count 개, 버튼 폭 width, 간격 gap, 화면 폭 viewportX)
function TouchTarget.barRows(
	count: number,
	width: number,
	gap: number,
	viewportX: number,
	scale: number
): number
	local available = viewportX / scale - 16
	local perRow = math.max(1, math.floor((available + gap) / (width + gap)))
	return math.ceil(count / perRow)
end

return TouchTarget
