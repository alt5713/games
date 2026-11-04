--!strict
-- 숫자·시간·확률 표시 형식

local Format = {}

function Format.number(n: number): string
	local negative = n < 0
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return (if negative then "-" else "") .. out
end

function Format.short(n: number): string
	local a = math.abs(n)
	if a >= 1e6 then
		return (string.format("%.1fM", n / 1e6):gsub("%.0M", "M"))
	elseif a >= 1e4 then
		return (string.format("%.1fK", n / 1e3):gsub("%.0K", "K"))
	end
	return Format.number(n)
end

-- 확률(%) 표시: 정수면 정수, 아니면 소수점 둘째 자리까지 (불필요한 0 제거)
function Format.percent(p: number): string
	if math.abs(p - math.floor(p + 0.5)) < 1e-9 then
		return string.format("%d%%", math.floor(p + 0.5))
	end
	local s = string.format("%.2f", p):gsub("0+$", ""):gsub("%.$", "")
	return s .. "%"
end

function Format.time(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

return Format
