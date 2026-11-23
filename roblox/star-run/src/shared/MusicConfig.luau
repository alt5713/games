--[[
	구역별 배경음악 설정. 기본은 꺼 둔다(enabled = false, 음원 ID 비움).

	채우는 방법(사람이 직접):
	  1. 쓰고 싶은 음원의 사용 허락(라이선스)을 먼저 확인한다. 다른 게임·회사의 음악은 넣지 않는다.
	  2. Roblox 에 올라가 있고 이 게임에서 쓸 수 있는 음원의 ID 를 "rbxassetid://숫자" 형식으로 soundId 에 넣는다.
	  3. enabled 를 true 로 바꾼다. (tests/run.luau 가 형식을 검사한다)
	음원이 비어 있거나 불러오기에 실패하면 음악 없이 조용히 진행한다.
]]

local MusicConfig = {}

MusicConfig.enabled = false
MusicConfig.FADE_SECONDS = 2

MusicConfig.zones = {
	{ name = "별밭", soundId = "", volume = 0.35 },
	{ name = "구름다리", soundId = "", volume = 0.35 },
	{ name = "달빛 정원", soundId = "", volume = 0.3 },
}

-- 이 구역에서 틀 음원(없으면 nil)
function MusicConfig.track(zone: number): (string?, number)
	local z = MusicConfig.zones[zone]
	if not MusicConfig.enabled or z == nil or z.soundId == "" then
		return nil, 0
	end
	return z.soundId, z.volume
end

return MusicConfig
