--!strict
--[[
	사운드·이펙트 자리표시. Config/Audio 의 사운드 id 가 비어 있으면 소리는 내지 않고,
	이펙트는 기본 파티클 + 색, 화면 번쩍임으로 대신한다. 아트·사운드가 준비되면 이 파일만 바꾸면 된다.
	레이저 소리 루프는 레이저를 누르고 있는 동안만 재생한다.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Flight = require(script.Parent.Flight)
local Laser = require(script.Parent.Laser)

local Audio = require(ReplicatedStorage.Shared.Game.Config.Audio)

local Effects = {}

local loop: Sound? = nil

local SOUND_FOR: { [string]: string } = {
	crack = "crack",
	overheat = "overheat",
	pop = "pop",
	discovery = "discovery",
	sell = "sell",
	buy = "buy",
	upgrade = "upgrade",
	warp_charge = "warp_charge",
	warp = "warp",
	contract = "contract",
	raid_appear = "raid_appear",
	raid_win = "raid_win",
	daily = "daily",
	cargo_full = "cargo_full",
}

function Effects.playSound(name: string)
	local id = Audio.sounds[name]
	if id == nil or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 0.6
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 5)
end

function Effects.burst(position: Vector3, color: { number }, amount: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(color[1], color[2], color[3]))
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.9, 0)
	emitter.Speed = NumberRange.new(8, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Rate = 0
	emitter.Parent = anchor
	anchor.Parent = workspace
	emitter:Emit(amount)
	Debris:AddItem(anchor, 2)
end

local function flash(color: Color3)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.TintColor = color
	cc.Brightness = 0.3
	cc.Parent = Lighting
	TweenService:Create(cc, TweenInfo.new(0.6), { Brightness = 0, TintColor = Color3.new(1, 1, 1) }):Play()
	Debris:AddItem(cc, 0.7)
end

function Effects.play(name: string, position: Vector3?, _extra: { [string]: any }?)
	local soundName = SOUND_FOR[name]
	if soundName then
		Effects.playSound(soundName)
	end
	local color = Audio.effects[name]
	local at = position or Flight.position()
	if color and at then
		Effects.burst(at, color, if name == "crack" then 50 elseif name == "pop" then 10 else 30)
	end
	if name == "warp" then
		flash(Color3.fromRGB(200, 170, 255))
	elseif name == "discovery" then
		flash(Color3.fromRGB(170, 255, 230))
	elseif name == "raid_appear" then
		flash(Color3.fromRGB(255, 150, 160))
	end
end

function Effects.start()
	local id = Audio.sounds.laser_loop
	if id ~= "" then
		local sound = Instance.new("Sound")
		sound.SoundId = id
		sound.Looped = true
		sound.Volume = 0.4
		sound.Parent = SoundService
		loop = sound
	end
	task.spawn(function()
		while true do
			task.wait(0.2)
			if loop then
				local on = Laser.isHolding()
				if on and not loop.IsPlaying then
					loop:Play()
				elseif not on and loop.IsPlaying then
					loop:Stop()
				end
			end
		end
	end)
end

return Effects
