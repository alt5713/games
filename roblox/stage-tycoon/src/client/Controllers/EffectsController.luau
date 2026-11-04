--!strict
--[[
	연출(클라이언트 전용, 게임 결과에 영향 없음):
	  - 손맛(품질 Phase 2): 스냅샷 차이(UI/Feedback)로 구매·건설 시작·완공·업그레이드·수집을 판정해
	    TweenService 스케일 펀치 + 파티클 + Roblox 기본 사운드 + "+팬" 팝업. 수치는 Config/Effects.
	  - 건설 패드 상태 색+글자(UI/HudModel.padState): 살 수 있음/팬 부족/무대 건설 중
	  - 공연 결과: 해당 플롯 무대 위 색종이 + 내 공연이면 팝업
	  - 뽑기 결과: 팝업
	  - 월드 문구(건설 패드·건물·연습생 이름표·ProximityPrompt) 현지화(Locale/WorldText)
	파트 수를 연출 예산(Effects.MAX_ACTIVE_PARTS)으로 제한해 저사양 기기에서도 가볍게 유지한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)
local Catalog = require(ReplicatedStorage.Shared.Trainees.Catalog)
local Effects = require(ReplicatedStorage.Shared.Config.Effects)
local Feedback = require(ReplicatedStorage.Shared.UI.Feedback)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local HudModel = require(ReplicatedStorage.Shared.UI.HudModel)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local WorldText = require(ReplicatedStorage.Shared.Locale.WorldText)

local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local EffectsController = {}

local t = StateController.t
local MAX_CONFETTI = 40
local activeParts = 0 -- 지금 떠 있는 연출용 파트 수 (Effects.budget)
local confettiAt: (Vector3) -> ()
local CONFETTI_COLORS = {
	Color3.fromRGB(255, 120, 190),
	Color3.fromRGB(255, 220, 90),
	Color3.fromRGB(110, 200, 255),
	Color3.fromRGB(150, 240, 150),
}

-- 불꽃놀이(개발자 상품 cheer_fireworks, 외형 전용): 무대 위로 솟는 빛 기둥 + 색종이 두 번
local function fireworksAt(position: Vector3)
	for burst = 0, 2 do
		task.delay(burst * 0.6, function()
			local rocket = Instance.new("Part")
			rocket.Anchored = true
			rocket.CanCollide = false
			rocket.CanQuery = false
			rocket.Material = Enum.Material.Neon
			rocket.Size = Vector3.new(0.5, 3, 0.5)
			rocket.Color = CONFETTI_COLORS[burst + 1]
			rocket.Position = position + Vector3.new((burst - 1) * 8, 0, 0)
			rocket.Parent = Workspace
			local tween = TweenService:Create(rocket, TweenInfo.new(0.6), {
				Position = rocket.Position + Vector3.new(0, 24, 0),
				Transparency = 0.6,
			})
			tween:Play()
			tween.Completed:Wait()
			rocket:Destroy()
		end)
	end
	task.delay(0.7, function()
		confettiAt(position + Vector3.new(0, 10, 0))
	end)
end

function confettiAt(position: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "Confetti"
	folder.Parent = Workspace
	local count = Effects.budget(activeParts, MAX_CONFETTI)
	activeParts += count
	for i = 1, count do
		local piece = Instance.new("Part")
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CastShadow = false
		piece.Size = Vector3.new(0.6, 0.1, 0.6)
		piece.Color = CONFETTI_COLORS[(i % #CONFETTI_COLORS) + 1]
		piece.Material = Enum.Material.Neon
		local offset = Vector3.new(math.random(-14, 14), math.random(10, 18), math.random(-6, 6))
		piece.Position = position + offset
		piece.Parent = folder
		TweenService:Create(piece, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = position + Vector3.new(offset.X, 0, offset.Z),
			Orientation = Vector3.new(math.random(0, 360), math.random(0, 360), 0),
			Transparency = 1,
		}):Play()
	end
	task.delay(2.5, function()
		activeParts -= count
		folder:Destroy()
	end)
end

-- ── 손맛 연출 (품질 Phase 2) ─────────────────────────────────────────────

local soundCache: { [string]: Sound } = {}

-- 설정에서 효과음을 끈 경우(프로필 settings.sfx = false) 재생하지 않는다.
local function sfxEnabled(): boolean
	local settings = StateController.snapshot.settings
	return not (type(settings) == "table" and settings.sfx == false)
end

local function reducedMotion(): boolean
	local settings = StateController.snapshot.settings
	return type(settings) == "table" and settings.reducedMotion == true
end

function EffectsController.playSound(kind: string)
	local spec = Effects.SOUNDS[kind]
	if spec == nil or not sfxEnabled() then
		return
	end
	local sound: Sound? = soundCache[kind]
	if sound == nil then
		local created = Instance.new("Sound")
		created.Name = "Sfx_" .. kind
		created.SoundId = spec.id
		created.Volume = spec.volume
		created.PlaybackSpeed = spec.speed
		created.Parent = SoundService
		soundCache[kind] = created
		sound = created
	end
	SoundService:PlayLocalSound(sound :: Sound)
end

local function myPlot(): Model?
	local plots = Workspace:FindFirstChild("Plots")
	local slot = Players.LocalPlayer:GetAttribute("PlotSlot")
	local plot = plots and slot and plots:FindFirstChild(("Plot_%s"):format(tostring(slot)))
	return if plot and plot:IsA("Model") then plot else nil
end

-- 서버가 막 만든 모델은 복제가 조금 늦을 수 있어 잠깐 기다린다.
local function findModel(id: string): Model?
	local plot = myPlot()
	local folder = plot and plot:FindFirstChild("Buildings")
	if folder == nil then
		return nil
	end
	local model = folder:FindFirstChild(id) or folder:FindFirstChild("Constructing_" .. id)
	if model == nil then
		model = folder:WaitForChild(id, 1)
	end
	return if model and model:IsA("Model") then model else nil
end

-- 모델 스케일 펀치: 커졌다가(Quad Out) 원래 크기로(Back Out). 로컬에서만 바뀐다.
local function punch(model: Model, spec: Effects.Punch)
	if reducedMotion() then
		return
	end
	local original = model:GetScale()
	local value = Instance.new("NumberValue")
	value.Value = 1
	value.Changed:Connect(function(scale)
		if model.Parent then
			model:ScaleTo(original * scale)
		end
	end)
	local up = TweenService:Create(
		value,
		TweenInfo.new(spec.upTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = spec.scale }
	)
	local down = TweenService:Create(
		value,
		TweenInfo.new(spec.downTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Value = 1 }
	)
	up.Completed:Connect(function()
		down:Play()
	end)
	down.Completed:Connect(function()
		if model.Parent then
			model:ScaleTo(original)
		end
		value:Destroy()
	end)
	up:Play()
end

-- 엔진 기본 텍스처 파티클을 한 번 뿜는다.
local function burst(part: BasePart, count: number, color: Color3)
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	emitter.LightEmission = 0.7
	emitter.Lifetime = NumberRange.new(Effects.PARTICLE_LIFETIME * 0.6, Effects.PARTICLE_LIFETIME)
	emitter.Speed = NumberRange.new(8, 16)
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.Size = NumberSequence.new(0.6, 0)
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(if reducedMotion() then math.ceil(count / 3) else count)
	task.delay(Effects.PARTICLE_LIFETIME + 0.2, function()
		attachment:Destroy()
	end)
end

-- 업그레이드: 바닥에서 퍼지는 네온 고리(Cylinder)
local function ring(position: Vector3, color: Color3)
	if Effects.budget(activeParts, 1) == 0 or reducedMotion() then
		return
	end
	activeParts += 1
	local spec = Effects.RING
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.new(spec.thickness, spec.startSize, spec.startSize)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Parent = Workspace
	local tween = TweenService:Create(part, TweenInfo.new(spec.time, Enum.EasingStyle.Quad), {
		Size = Vector3.new(spec.thickness, spec.endSize, spec.endSize),
		Transparency = 1,
	})
	tween.Completed:Connect(function()
		activeParts -= 1
		part:Destroy()
	end)
	tween:Play()
end

-- 월드 "+N 팬" 팝업 (BillboardGui 가 위로 떠오르며 사라짐)
local function worldPopup(part: BasePart, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 48)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 90
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Theme.Font
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	gui.Parent = part
	local info = TweenInfo.new(Effects.POPUP.time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffset = Vector3.new(0, 3 + Effects.POPUP.rise, 0) }):Play()
	local fade = TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 })
	fade.Completed:Connect(function()
		gui:Destroy()
	end)
	fade:Play()
end

local function collectorPart(): BasePart?
	local plot = myPlot()
	local pad = plot and plot:FindFirstChild("Collector")
	return if pad and pad:IsA("BasePart") then pad else nil
end

local autoIncome = 0
local autoIncomeAt = 0

local function play(event: Feedback.Event)
	local kind = event.kind
	if kind == "purchase" or kind == "built" or kind == "upgrade" or kind == "construct" then
		EffectsController.playSound(kind)
		local id = event.id
		if id == nil then
			return
		end
		task.spawn(function()
			local model = findModel(id)
			local part = model and model.PrimaryPart
			if model == nil or part == nil then
				return
			end
			local building = Buildings.get(id)
			local color = if building and building.kind == "upgrade" then Theme.Warn else Theme.Accent
			if kind ~= "construct" then
				punch(model, Effects.PUNCH[kind] or Effects.PUNCH.purchase)
				burst(part, Effects.PARTICLES[kind] or Effects.PARTICLES.purchase, color)
			end
			if kind == "upgrade" then
				ring(part.Position - Vector3.new(0, part.Size.Y / 2 - 0.2, 0), color)
			elseif kind == "built" then
				confettiAt(part.Position + Vector3.new(0, 2, 0))
			end
		end)
	elseif kind == "collect" then
		EffectsController.playSound("collect")
		local text = t("ui.plus_fans", { amount = Format.short(event.amount or 0) })
		HudController.popup(text, Theme.Warn)
		local pad = collectorPart()
		if pad then
			worldPopup(pad, text, Theme.Warn)
			burst(pad, Effects.PARTICLES.collect, Theme.Warn)
		end
	elseif kind == "autoIncome" then
		autoIncome += event.amount or 0
		local now = os.clock()
		if now - autoIncomeAt >= Effects.POPUP.autoIncomeEvery then
			autoIncomeAt = now
			HudController.popup(t("ui.plus_fans", { amount = Format.short(autoIncome) }), Theme.Warn)
			autoIncome = 0
		end
	elseif kind == "rebirth" then
		EffectsController.playSound("rebirth")
		local plot = myPlot()
		local base = plot and plot.PrimaryPart
		if base then
			confettiAt(base.Position + Vector3.new(0, 4, 0))
		end
	end
end

-- 건설 패드 색·글자를 내 언어·현재 팬으로 갱신(로컬 전용, 판정은 서버).
local function refreshPads(snapshot: { [string]: any })
	local plot = myPlot()
	local folder = plot and plot:FindFirstChild("Buttons")
	if folder == nil then
		return
	end
	for _, pad in folder:GetChildren() do
		local id = pad:GetAttribute("BuildingId")
		if pad:IsA("BasePart") and type(id) == "string" then
			local state = HudModel.padState(snapshot, id, StateController.language)
			pad.Color = state.color
			pad.Material = if state.enabled then Enum.Material.Neon else Enum.Material.SmoothPlastic
			local gui = pad:FindFirstChild("Label")
			local label = gui and gui:FindFirstChild("Text")
			if label and label:IsA("TextLabel") then
				label:SetAttribute(WorldText.STATE, state.text)
				WorldText.relocalize(label, StateController.language)
			end
			local prompt = pad:FindFirstChild("BuildPrompt")
			if prompt and prompt:IsA("ProximityPrompt") then
				prompt.ActionText = if state.enabled then t("ui.build") else state.text
			end
		end
	end
end

-- 서버가 만든 월드 문구(건설 패드·건물 이름·연습생 이름표·ProximityPrompt)를 내 언어로 바꾼다(로컬 전용).
local function localizeInstance(instance: Instance)
	if instance:IsA("TextLabel") then
		WorldText.relocalize(instance, StateController.language)
	elseif instance:IsA("ProximityPrompt") then
		local pad = instance.Parent
		local id = pad and pad:GetAttribute("BuildingId")
		if instance.Name == "BuildPrompt" and type(id) == "string" then
			local building = Buildings.get(id)
			instance.ActionText = t("ui.build")
			instance.ObjectText = if building
				then ("%s · %s %s"):format(t(building.nameKey), Format.short(building.cost), t("ui.fans"))
				else ""
		elseif instance.Name == "CollectPrompt" then
			instance.ActionText = t("ui.collect")
		end
	end
end

function EffectsController.start()
	local localPlayer = Players.LocalPlayer

	StateController.remote(Remotes.ToClient.Celebrate).OnClientEvent:Connect(function(info)
		if type(info) ~= "table" then
			return
		end
		local plots = Workspace:FindFirstChild("Plots")
		local plot = plots and plots:FindFirstChild(("Plot_%s"):format(tostring(info.slot)))
		local base = plot and (plot :: Model).PrimaryPart
		if base then
			fireworksAt(base.Position + Vector3.new(0, 4, -36))
		end
	end)

	StateController.remote(Remotes.ToClient.ShowResult).OnClientEvent:Connect(function(result)
		if type(result) ~= "table" then
			return
		end
		local plots = Workspace:FindFirstChild("Plots")
		local plot = plots and plots:FindFirstChild(("Plot_%s"):format(tostring(result.slot)))
		local base = plot and (plot :: Model).PrimaryPart
		if base then
			confettiAt(base.Position + Vector3.new(0, 4, -36))
		end
		if result.userId == localPlayer.UserId then
			local text = t("msg.show_done", { amount = Format.short(result.amount or 0) })
			if (result.bonusPercent or 0) > 0 then
				text ..= " · " .. t("ui.joint_bonus", { percent = result.bonusPercent })
			end
			HudController.toast(text, Theme.Good:Lerp(Theme.Panel, 0.5))
		end
	end)

	StateController.remote(Remotes.ToClient.DrawResult).OnClientEvent:Connect(function(result)
		if type(result) ~= "table" then
			return
		end
		local trainee = Catalog.get(result.id)
		if trainee then
			-- 서버는 DrawResult 하나만 보내고, 문구는 여기서 한 번만 만든다.
			local headline = if result.result == "new"
				then t("msg.new_trainee", { name = t(trainee.nameKey) })
				elseif result.result == "levelup" then t(
					"msg.dupe_trainee",
					{ name = t(trainee.nameKey) }
				)
				else t(trainee.nameKey)
			HudController.toast(
				("%s · %s · %s"):format(
					headline,
					t("r." .. trainee.rarity),
					t("ui.level", { level = result.level })
				),
				Theme.RarityColor[trainee.rarity]:Lerp(Theme.Panel, 0.6)
			)
		end
	end)

	-- 손맛 연출 + 패드 상태 (스냅샷마다)
	StateController.changed:Connect(function(snapshot, previous)
		for _, event in Feedback.diff(previous, snapshot) do
			play(event)
		end
		refreshPads(snapshot)
	end)
	-- 서버 거절 알림(팬 부족 등)에는 낮은 효과음
	StateController.remote(Remotes.ToClient.Notify).OnClientEvent:Connect(function(key)
		if type(key) == "string" and key:sub(1, 4) == "err." then
			EffectsController.playSound("denied")
		end
	end)

	-- 서버가 패드·이름표를 다시 만들 때마다(구매·라인업 변경 후) 문구를 현지화한다.
	-- 속성이 붙은 뒤에 처리하도록 한 프레임 미룬다.
	Workspace.DescendantAdded:Connect(function(instance)
		if instance:IsA("TextLabel") or instance:IsA("ProximityPrompt") then
			task.defer(function()
				localizeInstance(instance)
				-- 새로 만든 건설 패드는 상태 색·글자를 바로 입힌다.
				if instance.Name == "BuildPrompt" then
					refreshPads(StateController.snapshot)
				end
			end)
		end
	end)
	for _, instance in Workspace:GetDescendants() do
		localizeInstance(instance)
	end
end

return EffectsController
