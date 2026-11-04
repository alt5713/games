--!strict
--[[
	간단한 효과(로블록스 연령 등급 "약함" 기준): 피 대신 불씨 조각이 흩어지고 사라진다. 피·비명 소리 없음.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Build = require(script.Parent.Build)
local FeelConfig = require(ReplicatedStorage.Shared.Game.Config.Feel)

local Fx = {}

-- 불씨 조각이 위로 흩어지며 사라진다(적이 쓰러질 때, 보스 처치 때).
-- 품질 Phase 2: 조각마다 파트·스레드를 만들던 것을 보이지 않는 파트 하나 + ParticleEmitter:Emit 으로 바꿨다.
-- 소리도 같은 파트에서(기본 제공 소리, 모두에게 3D 로 들림). count 는 Config/Feel.PARTICLES 와 맞춘다.
function Fx.burst(parent: Instance, at: Vector3, color: Color3, count: number?)
	local n = count or FeelConfig.PARTICLES.enemy_burst
	local holder = Build.part({
		Name = "EmberBurst",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(at),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
	pcall(function()
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Color = ColorSequence.new(color, Color3.fromRGB(255, 150, 70))
		emitter.LightEmission = 0.8
		emitter.Size = NumberSequence.new(0.6, 0)
		emitter.Transparency = NumberSequence.new(0, 1)
		emitter.Lifetime = NumberRange.new(0.6, 1.1)
		emitter.Speed = NumberRange.new(6, 12)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, 8, 0)
		emitter.Parent = holder
		emitter:Emit(n)
		local def = FeelConfig.sounds.enemy_burst
		local sound = Instance.new("Sound")
		sound.SoundId = def.id
		sound.Volume = def.volume
		sound.PlaybackSpeed = def.speed
		sound.RollOffMaxDistance = 90
		sound.Parent = holder
		sound:Play()
	end)
	task.delay(1.5, function()
		if holder.Parent then
			holder:Destroy()
		end
	end)
end

-- 충격파 고리(2페이즈 전환 등)
function Fx.ring(parent: Instance, at: Vector3, color: Color3, radius: number)
	local ring = Build.part({
		Name = "Shockwave",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 2, 2),
		CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	task.spawn(function()
		for step = 1, 12 do
			local alpha = step / 12
			local d = 2 + (radius * 2 - 2) * alpha
			ring.Size = Vector3.new(0.3, d, d)
			ring.Transparency = 0.3 + 0.7 * alpha
			task.wait(0.04)
		end
		ring:Destroy()
	end)
end

return Fx
