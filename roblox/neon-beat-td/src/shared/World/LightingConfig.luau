--!strict
-- 조명 설정 (순수 데이터). 서버 LightingService 가 Lighting 서비스에 적용한다.
-- 밤 무대 분위기: 어두운 하늘 + 은은한 보라 주변광 + 네온이 번지는 블룸. 외부 에셋 없음.

local LightingConfig = {}

LightingConfig.PROPERTIES = {
	ClockTime = 0, -- 밤
	Brightness = 1.2,
	Ambient = Color3.fromRGB(40, 30, 70),
	OutdoorAmbient = Color3.fromRGB(60, 45, 100),
	EnvironmentDiffuseScale = 0.4,
	EnvironmentSpecularScale = 0.6,
	GlobalShadows = false, -- 성능: 기본 도형 맵이라 그림자 없이도 충분 (모바일 배려)
	FogColor = Color3.fromRGB(20, 12, 40),
	FogStart = 140,
	FogEnd = 520,
} :: { [string]: any }

-- 후처리 효과 (이름으로 하나씩만 만든다)
LightingConfig.EFFECTS = {
	{
		className = "BloomEffect",
		name = "NeonBloom",
		props = { Intensity = 0.7, Size = 24, Threshold = 0.85 },
	},
	{
		className = "ColorCorrectionEffect",
		name = "NeonGrade",
		props = {
			Saturation = 0.15,
			Contrast = 0.08,
			Brightness = 0.02,
			TintColor = Color3.fromRGB(255, 240, 255),
		},
	},
	{
		className = "Atmosphere",
		name = "NeonHaze",
		props = {
			Density = 0.28,
			Offset = 0.1,
			Color = Color3.fromRGB(90, 60, 160),
			Decay = Color3.fromRGB(40, 20, 80),
			Glare = 0,
			Haze = 1.2,
		},
	},
} :: { { className: string, name: string, props: { [string]: any } } }

-- 움직임 줄이기와 별개로, 저사양 기기를 위해 블룸 세기를 낮출 때 쓰는 값
LightingConfig.LOW_BLOOM = 0.35

return LightingConfig
