--[[
	효과음 설정. Roblox 클라이언트에 들어 있는 기본 파일(rbxasset://sounds/)만 쓴다.
	확인한 파일 목록(Roblox 클라이언트 content/sounds): action_falling.ogg, action_footsteps_plastic.mp3,
	action_get_up.mp3, action_jump.mp3, action_jump_land.mp3, action_swim.mp3, impact_explosion_03.mp3,
	impact_water.mp3, oof.ogg, ouch.ogg, volume_slider.ogg
]]

local SoundConfig = {}

SoundConfig.KNOWN_FILES = {
	"action_falling.ogg",
	"action_footsteps_plastic.mp3",
	"action_get_up.mp3",
	"action_jump.mp3",
	"action_jump_land.mp3",
	"action_swim.mp3",
	"impact_explosion_03.mp3",
	"impact_water.mp3",
	"oof.ogg",
	"ouch.ogg",
	"volume_slider.ogg",
}

-- 이름 → { file, volume, speed }
SoundConfig.EFFECTS = {
	checkpoint = { file = "volume_slider.ogg", volume = 0.7, speed = 1.2 },
	clear = { file = "impact_explosion_03.mp3", volume = 0.3, speed = 1.3 },
	fall = { file = "action_falling.ogg", volume = 0.5, speed = 1.2 },
	lava = { file = "impact_water.mp3", volume = 0.6, speed = 1.5 },
	jumpPad = { file = "action_jump.mp3", volume = 0.8, speed = 1.35 },
	speedPad = { file = "action_swim.mp3", volume = 0.7, speed = 1.6 },
}

function SoundConfig.id(name: string): string?
	local e = SoundConfig.EFFECTS[name]
	return if e then "rbxasset://sounds/" .. e.file else nil
end

return SoundConfig
