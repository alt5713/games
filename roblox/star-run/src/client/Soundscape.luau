--[[
	배경음악(구역별, 기본 꺼짐)과 주변 소리(사라지는 발판 경고음).
	  - 음악: MusicConfig 에 음원이 있고 enabled 일 때만. 구역이 바뀌면 2초 동안 바꿔 튼다.
	  - 사라지는 발판: 서버가 FadeState 를 "warn" 으로 바꾸면 가까이(30 이내) 있을 때 작게 소리.
	  - 소리 끄기(Soundscape.setEnabled): 효과음·음악 모두.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))
local MusicConfig = require(Shared:WaitForChild("MusicConfig"))

local Soundscape = {}

local player = Players.LocalPlayer
local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "StarRunMusic"
musicGroup.Parent = SoundService

local current: Sound? = nil
local currentZone = 0
local function playZone(zone: number)
	if zone == currentZone then
		return
	end
	currentZone = zone
	local id, volume = MusicConfig.track(zone)
	local old = current
	current = nil
	if old then
		local t = TweenService:Create(old, TweenInfo.new(MusicConfig.FADE_SECONDS), { Volume = 0 })
		t.Completed:Connect(function()
			old:Destroy()
		end)
		t:Play()
	end
	if id == nil then
		return
	end
	local s = Instance.new("Sound")
	s.Name = "Music_" .. zone
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = musicGroup
	s.Parent = SoundService
	pcall(function()
		s:Play()
	end)
	TweenService:Create(s, TweenInfo.new(MusicConfig.FADE_SECONDS), { Volume = volume }):Play()
	current = s
end

function Soundscape.setEnabled(on: boolean, sfx)
	musicGroup.Volume = if on then 1 else 0
	if sfx then
		sfx.setEnabled(on)
	end
end

function Soundscape.start(sfx)
	local function zoneNow(): number
		local index = player:GetAttribute("CheckpointIndex")
		return Course.zoneOf(math.min((if typeof(index) == "number" then index else 0) + 1, Course.STAGE_COUNT))
	end
	player:GetAttributeChangedSignal("CheckpointIndex"):Connect(function()
		playZone(zoneNow())
	end)
	playZone(zoneNow())

	-- 사라지는 발판 경고음
	local world = workspace:WaitForChild("StarRunWorld")
	local courseFolder = world:WaitForChild("Course")
	local data = Course.build()
	local function hook(part: Instance)
		local id = part:GetAttribute("PieceId")
		local piece = typeof(id) == "number" and data.pieces[id] or nil
		if piece == nil or piece.fade == nil or not part:IsA("BasePart") then
			return
		end
		part:GetAttributeChangedSignal("FadeState"):Connect(function()
			if part:GetAttribute("FadeState") ~= "warn" then
				return
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - part.Position).Magnitude < 30 then
				sfx.play("fadeWarn")
			end
		end)
	end
	for _, part in courseFolder:GetChildren() do
		hook(part)
	end
	courseFolder.ChildAdded:Connect(hook)
end

return Soundscape
