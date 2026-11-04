--!strict
--[[
	손맛 연출(클라이언트 전용, 화면에만 보임 — 판정과 무관).
	  - sound(name, speed?)   : Roblox 기본 소리(Game/Config/Feel.SOUNDS). 이름마다 Sound 하나를 만들어 다시 쓴다.
	  - punch(gui)            : UIScale 로 살짝 커졌다 돌아오기
	  - popup(text, color?)   : 화면 가운데 위로 떠오르며 사라지는 숫자·문구
	  - burst(position, kind) : 파티클 한 번 뿜기. 파트+이미터 하나를 계속 다시 쓴다(인스턴스 생성 최소화).
	  - pulse(gui, on)        : 안내 하이라이트(테두리가 깜빡임). 온보딩·막힘 안내에 쓴다.
	모든 연출 수치는 Game/Config/Feel 에 있다. Studio 가 아닌 환경(Lune 스모크)에서 서비스가 없으면 조용히 건너뛴다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Feel = require(ReplicatedStorage.Shared.Game.Config.Feel)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)

local Fx = {}

local layer: Frame? = nil
local sounds: { [string]: Sound } = {}
local emitterPart: Part? = nil
local emitter: ParticleEmitter? = nil
local pulses: { [Instance]: { stroke: UIStroke, tween: any } } = {}
local muted = false

local function service(name: string): any
	local ok, result = pcall(function()
		return game:GetService(name)
	end)
	return if ok then result else nil
end

local function tween(target: Instance, info: TweenInfo, goal: { [string]: any }): any
	local TweenService = service("TweenService")
	if TweenService == nil or TweenService.Create == nil then
		return nil
	end
	local ok, t = pcall(function()
		return TweenService:Create(target, info, goal)
	end)
	if ok and t then
		t:Play()
		return t
	end
	return nil
end

function Fx.mount(screen: ScreenGui)
	layer = Make.new("Frame", {
		Name = "FxLayer",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = screen,
	})
	-- 언어를 바꿔 화면을 다시 만들면 하이라이트 기록도 버린다(가리키던 버튼이 사라졌으므로)
	pulses = {}
end

function Fx.setMuted(value: boolean)
	muted = value
end

function Fx.sound(name: string, speed: number?)
	local def = Feel.SOUNDS[name]
	if def == nil or muted then
		return
	end
	local sound: Sound? = sounds[name]
	if not sound then
		local holder = service("SoundService")
		if holder == nil or typeof(holder) ~= "Instance" then
			return
		end
		local created = Instance.new("Sound")
		created.Name = "Fx_" .. name
		created.SoundId = def.id
		created.Volume = def.volume
		created.Parent = holder
		sounds[name] = created
		sound = created
	end
	local s = sound :: Sound
	s.PlaybackSpeed = speed or def.speed
	pcall(function()
		s.TimePosition = 0
		s:Play()
	end)
end

function Fx.punch(gui: GuiObject?)
	if gui == nil then
		return
	end
	local scale = gui:FindFirstChild("FxScale") :: UIScale?
	if scale == nil then
		local created = Instance.new("UIScale")
		created.Name = "FxScale"
		created.Parent = gui
		scale = created
	end
	local s = scale :: UIScale
	local p = Feel.PUNCH
	s.Scale = 1
	local up = tween(
		s,
		TweenInfo.new(p.upTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = p.scale }
	)
	if up then
		task.delay(p.upTime, function()
			tween(
				s,
				TweenInfo.new(p.downTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
		end)
	end
end

-- 화면 가운데(조금 위)에서 떠오르는 문구. offsetY 로 여러 개를 겹치지 않게 쌓는다.
function Fx.popup(text: string, color: Color3?, offsetY: number?, scale: number?)
	if layer == nil then
		return
	end
	local cfg = Feel.POPUP
	local size = math.floor(cfg.textSize * (scale or 1))
	local label = Make.label(text, {
		Name = "Popup",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, offsetY or 0),
		Size = UDim2.new(0.5, 0, 0, size + 12),
		TextColor3 = color or Theme.ACCENT,
		TextStrokeTransparency = 0.2,
		ZIndex = 21,
		Parent = layer,
	})
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
	if constraint then
		constraint.MaxTextSize = size
	end
	Fx.punch(label)
	task.delay(cfg.holdTime, function()
		tween(label, TweenInfo.new(cfg.time, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, 0.42, (offsetY or 0) - cfg.rise),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		task.delay(cfg.time, function()
			label:Destroy()
		end)
	end)
end

local function ensureEmitter(): (Part?, ParticleEmitter?)
	if emitterPart and emitterPart.Parent then
		return emitterPart, emitter
	end
	local part = Instance.new("Part")
	part.Name = "FxEmitter"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.LightEmission = 0.6
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = part
	part.Parent = workspace
	emitterPart, emitter = part, e
	return part, e
end

-- kind: "place" | "layer" | "clear" (Feel.PARTICLES)
function Fx.burst(position: Vector3, kind: string, color: Color3?)
	local def = Feel.PARTICLES[kind]
	if def == nil then
		return
	end
	local part, e = ensureEmitter()
	if part == nil or e == nil then
		return
	end
	part.Position = position
	e.Color = ColorSequence.new(color or Theme.ACCENT)
	e.Lifetime = NumberRange.new(def.lifetime * 0.6, def.lifetime)
	e.Speed = NumberRange.new(def.speed * 0.5, def.speed)
	e.Size = NumberSequence.new(def.size, 0)
	pcall(function()
		e:Emit(def.count)
	end)
end

-- 안내 하이라이트: 노란 테두리가 숨 쉬듯 깜빡인다. on=false 면 끈다.
function Fx.pulse(gui: GuiObject?, on: boolean)
	if gui == nil then
		return
	end
	local existing = pulses[gui]
	if not on then
		if existing then
			if existing.tween then
				pcall(function()
					existing.tween:Cancel()
				end)
			end
			existing.stroke:Destroy()
			pulses[gui] = nil
		end
		return
	end
	if existing then
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Name = "FxPulse"
	stroke.Color = Theme.ACCENT
	stroke.Thickness = 5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = gui
	local t = tween(
		stroke,
		TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Thickness = 1, Transparency = 0.5 }
	)
	pulses[gui] = { stroke = stroke, tween = t }
end

function Fx.clearPulses()
	for gui in pulses do
		Fx.pulse(gui :: GuiObject, false)
	end
end

return Fx
