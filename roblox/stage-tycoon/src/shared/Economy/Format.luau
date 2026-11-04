--!strict
-- 큰 수를 1.23K / 4.5M 처럼 줄여 쓴다. UI·리더보드 공용.

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Format.short(value: number): string
	if value ~= value then
		return "0"
	end
	local sign = if value < 0 then "-" else ""
	local abs = math.abs(value)
	if abs < 1000 then
		return sign .. tostring(math.floor(abs))
	end
	local tier = math.min(math.floor(math.log10(abs) / 3), #SUFFIXES - 1)
	local scaled = abs / 10 ^ (tier * 3)
	local text
	if scaled >= 100 then
		text = string.format("%d", math.floor(scaled))
	elseif scaled >= 10 then
		text = string.format("%.1f", math.floor(scaled * 10) / 10)
	else
		text = string.format("%.2f", math.floor(scaled * 100) / 100)
	end
	if text:find(".", 1, true) then
		text = text:gsub("0+$", ""):gsub("%.$", "")
	end
	return sign .. text .. SUFFIXES[tier + 1]
end

-- 초당 수치처럼 작은 소수가 의미 있는 값: 100 미만이면 소수 한 자리까지
function Format.rate(value: number): string
	if value ~= value then
		return "0"
	end
	if math.abs(value) < 100 then
		local text = string.format("%.1f", math.floor(value * 10) / 10):gsub("%.0$", "")
		return text
	end
	return Format.short(value)
end

function Format.duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h = seconds // 3600
	local m = (seconds % 3600) // 60
	local s = seconds % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

return Format
