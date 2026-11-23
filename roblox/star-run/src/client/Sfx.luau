--[[
	효과음 재생(클라이언트). SoundConfig 의 기본 파일로 Sound 를 한 번씩 만들어 두고 다시 쓴다.
	소리 끄기 설정(Sfx.setEnabled)과 연결된다. 파일이 없거나 재생이 실패해도 조용히 넘어간다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundConfig"))

local Sfx = {}

local enabled = true
local sounds: { [string]: Sound } = {}

local group = Instance.new("SoundGroup")
group.Name = "StarRunEffects"
group.Volume = 1
group.Parent = SoundService

local function get(name: string): Sound?
	if sounds[name] then
		return sounds[name]
	end
	local e = SoundConfig.EFFECTS[name]
	if e == nil then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "Sfx_" .. name
	s.SoundId = SoundConfig.id(name) :: string
	s.Volume = e.volume
	s.PlaybackSpeed = e.speed
	s.SoundGroup = group
	s.Parent = SoundService
	sounds[name] = s
	return s
end

function Sfx.play(name: string)
	if not enabled then
		return
	end
	local s = get(name)
	if s then
		pcall(function()
			s.TimePosition = 0
			s:Play()
		end)
	end
end

function Sfx.setEnabled(on: boolean)
	enabled = on
	group.Volume = if on then 1 else 0
end

function Sfx.isEnabled(): boolean
	return enabled
end

Sfx.group = group

return Sfx
