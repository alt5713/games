--!strict
--[[
	읽기 쉬움·누르기 쉬움 규칙(품질 Phase 3). 숫자만 있는 순수 모듈 — 클라이언트 UI(Make·화면 컨트롤러)와
	테스트(tests/ui.spec, 스모크의 화면 검사)가 같은 숫자를 쓴다.

	  - 터치 대상(버튼)은 가로·세로 MIN_TOUCH 픽셀 이상(아이 손가락 기준, 모바일 권장 44~48 중 큰 값).
	  - 글자는 MIN_TEXT 픽셀 아래로 작아지지 않는다(TextScaled 라도 UITextSizeConstraint.MinTextSize).
	  - 화면 바로 아래 요소(ScreenGui 의 자식)는 Scale 기반 UDim2(가로·세로 Scale > 0) + 필요하면 UISizeConstraint.
	  - 문장은 짧게: 온보딩 문장은 MAX_GUIDE_CHARS 글자 이하(한국어 기준).
]]

local Readability = {}

Readability.MIN_TOUCH = 48 -- 픽셀
Readability.MIN_TEXT = 14 -- 픽셀(일반 글자)
Readability.MIN_TEXT_BUTTON = 16 -- 픽셀(버튼 글자)
Readability.MAX_TEXT = 28
Readability.MAX_GUIDE_CHARS = 24 -- 온보딩 짧은 문장(공백 포함, 한국어)

-- 화면 크기에서 Scale·Offset 으로 정한 한 축의 실제 픽셀(제약 min/max 포함)
function Readability.pixels(
	scale: number,
	offset: number,
	parentPixels: number,
	min: number?,
	max: number?
): number
	local px = scale * parentPixels + offset
	if min then
		px = math.max(px, min)
	end
	if max then
		px = math.min(px, max)
	end
	return px
end

-- 버튼이 누르기 충분히 큰가
function Readability.touchOk(width: number, height: number): boolean
	return width >= Readability.MIN_TOUCH - 1e-6 and height >= Readability.MIN_TOUCH - 1e-6
end

-- 문장 길이(UTF-8 글자 수)
function Readability.chars(text: string): number
	return utf8.len(text) or #text
end

return Readability
