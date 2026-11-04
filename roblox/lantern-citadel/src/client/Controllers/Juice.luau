--!strict
--[[
	손맛 연출 실행기(품질 Phase 2). "무엇을" 은 Shared/Game/Feel(테스트됨), 숫자는 Shared/Game/Config/Feel.
	  - sound(name, at?)   : 기본 제공 소리(rbxasset://sounds) 재생. 음 배열(notes)은 높낮이를 바꿔 차례로(코드 합성).
	                         Sound 인스턴스는 이름마다 하나만 만들어 다시 쓴다(at 이 있으면 3D 위치용 하나 더).
	  - popup(text, kind)  : 숫자 팝업(최대 POPUP_MAX 개, 오래된 것부터 재사용) — 위로 떠오르며 사라진다.
	  - punch(gui, kind)   : UIScale 로 HUD 요소를 톡 튀게 하고, 필요하면 카메라를 짧게 흔든다.
	  - particles(kind)    : 내 캐릭터 둘레 불씨 조각(미리 만든 ParticleEmitter 하나에서 Emit, 초당 상한).
	  - flash()            : 화면 번쩍임(2페이즈 전환·승리).
	  - watchTelegraphs()  : 바닥 예고 표시를 내 화면에서만 깜빡이게(서버 복제 없음).
	판정에는 영향이 없다. 연출이 실패해도(pcall) 게임은 계속된다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)

local Shared = ReplicatedStorage.Shared
local BossDefs = require(Shared.Enemies.BossDefs)
local FeelConfig = require(Shared.Game.Config.Feel)
local FeelLogic = require(Shared.Game.Feel)
local Throttle = require(Shared.Engine.Util.Throttle)

local Juice = {}

local player = Players.LocalPlayer

local popupLayer: Frame? = nil
local flashFrame: Frame? = nil
local popupPool: { TextLabel } = {}
local popupNext = 0
local soundPool: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {}
local emitter: ParticleEmitter? = nil
local budget = FeelLogic.newBudget()
local shakeUntil = 0
local shakeAmount = 0
local muted = false

local function themeColor(name: string?): Color3
	local value = name and (Theme :: any)[name]
	return if typeof(value) == "Color3" then value else Theme.TEXT
end

function Juice.mount(screen: ScreenGui)
	popupPool = {}
	popupNext = 0
	popupLayer = Make.new("Frame", {
		Name = "Popups",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromScale(0.5, 0.3),
		ZIndex = 8,
		Parent = screen,
	})
	flashFrame = Make.new("Frame", {
		Name = "Flash",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
		Parent = screen,
	})
end

function Juice.setMuted(value: boolean)
	muted = value
end

local function soundFor(name: string, def: FeelConfig.Sound, at: Vector3?): Sound
	local key = if at then name .. "@3d" else name
	local existing = soundPool[key]
	if existing and existing.Parent then
		return existing
	end
	local sound = Instance.new("Sound")
	sound.Name = "LC_" .. key
	sound.SoundId = def.id
	sound.Volume = def.volume
	if at then
		-- 3D 소리: 보이지 않는 작은 고정 파트에 달아 그 자리에서 들리게 한다(하나만 만들어 옮겨 씀)
		local anchor = Instance.new("Part")
		anchor.Name = "LC_SoundAnchor"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Parent = workspace.CurrentCamera
		sound.RollOffMaxDistance = 120
		sound.Parent = anchor
	else
		sound.Parent = SoundService
	end
	soundPool[key] = sound
	return sound
end

-- 이름 있는 효과음을 낸다. at 을 주면 그 위치에서(3D).
function Juice.sound(name: string, at: Vector3?)
	if muted then
		return
	end
	local def = FeelConfig.sounds[name]
	if def == nil then
		return
	end
	local now = os.clock()
	if not FeelLogic.canPlay(def, lastPlayed[name], now) then
		return
	end
	lastPlayed[name] = now
	pcall(function()
		local sound = soundFor(name, def, at)
		if at then
			local anchor = sound.Parent :: BasePart
			anchor.CFrame = CFrame.new(at)
		end
		for _, note in FeelLogic.soundPlan(def, math.random() * 2 - 1) do
			task.delay(note.at, function()
				pcall(function()
					sound.PlaybackSpeed = note.speed
					sound.Volume = note.volume
					sound.TimePosition = 0
					sound:Play()
				end)
			end)
		end
	end)
end

-- 숫자 팝업. kind 는 Config.Feel.popups 키(색·크기·떠오름)
function Juice.popup(text: string, kind: string?)
	local layer = popupLayer
	if layer == nil then
		return
	end
	local style = FeelConfig.popups[kind or "status"] or FeelConfig.popups.status
	popupNext += 1
	local index = ((popupNext - 1) % FeelConfig.POPUP_MAX) + 1
	local label = popupPool[index]
	if label == nil or label.Parent == nil then
		label = Make.label("", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.new(0.6, 0, 0.16, 0),
			TextStrokeTransparency = 0.15,
			ZIndex = 9,
			Parent = layer,
		})
		popupPool[index] = label
	end
	local x, y = FeelLogic.popupOffset(index)
	label.Text = text
	label.TextColor3 = themeColor(style.color)
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.15
	label.Visible = true
	label.Position = UDim2.new(0.5, x, 0.5, y)
	local scale = label:FindFirstChildOfClass("UIScale") or Make.new("UIScale", { Parent = label })
	scale.Scale = style.scale * 1.3
	pcall(function()
		TweenService:Create(
			scale,
			TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = style.scale }
		):Play()
		TweenService
			:Create(label, TweenInfo.new(style.life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.new(0.5, x, 0.5, y - style.rise),
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			})
			:Play()
	end)
end

-- HUD 요소를 톡 튀게(UIScale) + 카메라 흔들림
function Juice.punch(target: GuiObject?, kind: string)
	local def = FeelConfig.punches[kind]
	if def == nil then
		return
	end
	if target then
		local scale = target:FindFirstChildOfClass("UIScale") or Make.new("UIScale", { Parent = target })
		scale.Scale = def.scale
		pcall(function()
			TweenService:Create(scale, TweenInfo.new(def.time, Enum.EasingStyle.Quad), { Scale = 1 }):Play()
		end)
	end
	if def.shake and def.shakeTime then
		shakeAmount = math.max(if os.clock() < shakeUntil then shakeAmount else 0, def.shake)
		shakeUntil = math.max(shakeUntil, os.clock() + def.shakeTime)
	end
end

local function ensureEmitter(): ParticleEmitter?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root == nil then
		return nil
	end
	if emitter and emitter.Parent and emitter.Parent.Parent == root then
		return emitter
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "LC_JuiceAttachment"
	attachment.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Name = "LC_Embers"
	e.Enabled = false
	e.LightEmission = 0.8
	e.Color = ColorSequence.new(Theme.ACCENT, Color3.fromRGB(255, 150, 70))
	e.Size = NumberSequence.new(0.35, 0)
	e.Transparency = NumberSequence.new(0, 1)
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(4, 8)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 6, 0)
	e.Parent = attachment
	emitter = e
	return e
end

-- 내 캐릭터 둘레 불씨 조각(초당 상한 안에서)
function Juice.particles(kind: string)
	local want = FeelConfig.PARTICLES[kind]
	if want == nil then
		return
	end
	local count = FeelLogic.take(budget, want, os.clock())
	if count <= 0 then
		return
	end
	pcall(function()
		local e = ensureEmitter()
		if e then
			e:Emit(count)
		end
	end)
end

function Juice.flash(color: Color3?)
	local frame = flashFrame
	if frame == nil then
		return
	end
	frame.BackgroundColor3 = color or Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 0.45
	frame.Visible = true
	pcall(function()
		local tween =
			TweenService:Create(frame, TweenInfo.new(FeelConfig.PHASE_FLASH), { BackgroundTransparency = 1 })
		tween:Play()
		tween.Completed:Connect(function()
			frame.Visible = false
		end)
	end)
end

-- 서버 CombatFx → 팝업·소리·펀치·파티클. targets: HUD 부분 이름 → GuiObject
function Juice.playFx(plan: FeelLogic.FxPlan, text: string?, targets: { [string]: GuiObject }?)
	if plan.sound then
		Juice.sound(plan.sound)
	end
	if text and text ~= "" then
		Juice.popup(text, plan.popup)
	end
	if plan.punch then
		local target = if plan.target and targets then targets[plan.target] else nil
		Juice.punch(target, plan.punch)
	end
	if plan.particles then
		Juice.particles(plan.particles)
	end
end

-- 바닥 예고 표시(Effects 폴더의 Telegraph 모델)를 내 화면에서 깜빡이게 한다
function Juice.watchTelegraphs()
	local root = workspace:FindFirstChild("Citadel")
	local effects = root and root:FindFirstChild("Effects")
	if effects == nil then
		return
	end
	local active: { [Model]: number } = {}
	effects.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Model") and child.Name == "Telegraph" then
			active[child] = os.clock()
		end
	end)
	local throttle = Throttle.new(20) -- 20Hz 면 깜빡임으로 충분하다(비용 절약)
	RunService.RenderStepped:Connect(function(dt: number)
		if not Throttle.tick(throttle, dt) or next(active) == nil then
			return
		end
		local now = os.clock()
		local low, high = FeelConfig.TELEGRAPH_TRANSPARENCY[1], FeelConfig.TELEGRAPH_TRANSPARENCY[2]
		for model, startedAt in active do
			if model.Parent == nil then
				active[model] = nil
			else
				-- 판정 IMMINENT_CUE 초 전부터("지금!") 더 빨리 깜빡인다
				local duration = (model:GetAttribute("LC_Duration") :: number?) or math.huge
				local imminent = now - startedAt >= duration - BossDefs.IMMINENT_CUE
				local hz = if imminent
					then FeelConfig.TELEGRAPH_PULSE_HZ_IMMINENT
					else FeelConfig.TELEGRAPH_PULSE_HZ
				local wave = (math.sin((now - startedAt) * hz * math.pi * 2) + 1) / 2
				local alpha = low + (high - low) * wave
				for _, part in model:GetChildren() do
					if part:IsA("BasePart") then
						part.LocalTransparencyModifier = alpha
					end
				end
			end
		end
	end)
end

function Juice.start()
	-- 카메라 흔들림은 매 프레임이어야 자연스럽다(흔들릴 때만 일함) — 프레임 루프 허용 목록
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now < shakeUntil then
			local cam = workspace.CurrentCamera
			if cam then
				local a = shakeAmount
				cam.CFrame *= CFrame.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
			end
		end
	end)
	Juice.watchTelegraphs()
end

return Juice
