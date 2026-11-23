--[[
	구역 조명 바꾸기(클라이언트). 구역에 들어가면 Lighting·대기·빛번짐·색보정을 3초 동안 부드럽게 바꾼다.
	클라이언트에서 바꾸므로 다른 구역에 있는 친구 화면에는 영향이 없다.
	값은 Theme 의 구역 프리셋(굽기·서버가 쓰는 값과 같음).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local Theme = require(Shared:WaitForChild("Theme"))

local Ambience = {}

Ambience.SECONDS = 3

local function rgb(c): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- 체크포인트 번호 → 지금 달리는 구역(구역 끝 체크포인트에 닿으면 다음 구역 조명)
function Ambience.zoneFor(index: number): number
	return Course.zoneOf(math.min(index + 1, Course.STAGE_COUNT))
end

local current = 0
function Ambience.apply(zone: number, instant: boolean?)
	if zone == current then
		return
	end
	current = zone
	local preset = Theme.zone(zone).lighting
	local info = TweenInfo.new(if instant then 0 else Ambience.SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local function tween(target: Instance?, goals)
		if target then
			TweenService:Create(target, info, goals):Play()
		end
	end
	tween(Lighting, {
		ClockTime = preset.ClockTime,
		Brightness = preset.Brightness,
		Ambient = rgb(preset.Ambient),
		OutdoorAmbient = rgb(preset.OutdoorAmbient),
		ExposureCompensation = preset.ExposureCompensation,
	})
	tween(Lighting:FindFirstChild("StarRunAtmosphere"), {
		Density = preset.atmosphere.Density,
		Haze = preset.atmosphere.Haze,
		Glare = preset.atmosphere.Glare,
		Color = rgb(preset.atmosphere.Color),
		Decay = rgb(preset.atmosphere.Decay),
	})
	tween(Lighting:FindFirstChild("StarRunBloom"), {
		Intensity = preset.bloom.Intensity,
		Size = preset.bloom.Size,
		Threshold = preset.bloom.Threshold,
	})
	tween(Lighting:FindFirstChild("StarRunColor"), {
		Brightness = preset.color.Brightness,
		Contrast = preset.color.Contrast,
		Saturation = preset.color.Saturation,
		TintColor = rgb(preset.color.TintColor),
	})
end

function Ambience.start(player: Player)
	local function update(instant: boolean?)
		local index = player:GetAttribute("CheckpointIndex")
		Ambience.apply(Ambience.zoneFor(if typeof(index) == "number" then index else 0), instant)
	end
	player:GetAttributeChangedSignal("CheckpointIndex"):Connect(function()
		update(false)
	end)
	update(true)
end

return Ambience
