--!strict
--[[
	연출(클라이언트 전용, 게임 결과에 영향 없음):
	  - 공연 결과: 해당 플롯 무대 위 색종이 + 내 공연이면 팝업
	  - 뽑기 결과: 팝업
	  - 월드 문구(건설 패드·건물·연습생 이름표·ProximityPrompt) 현지화(Locale/WorldText)
	파트 수를 제한해(MAX_CONFETTI) 저사양 기기에서도 가볍게 유지한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Buildings = require(ReplicatedStorage.Shared.Config.Buildings)
local Catalog = require(ReplicatedStorage.Shared.Trainees.Catalog)
local Format = require(ReplicatedStorage.Shared.Economy.Format)
local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
local WorldText = require(ReplicatedStorage.Shared.Locale.WorldText)

local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local EffectsController = {}

local t = StateController.t
local MAX_CONFETTI = 40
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
	for i = 1, MAX_CONFETTI do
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
		folder:Destroy()
	end)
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

	-- 서버가 패드·이름표를 다시 만들 때마다(구매·라인업 변경 후) 문구를 현지화한다.
	-- 속성이 붙은 뒤에 처리하도록 한 프레임 미룬다.
	Workspace.DescendantAdded:Connect(function(instance)
		if instance:IsA("TextLabel") or instance:IsA("ProximityPrompt") then
			task.defer(localizeInstance, instance)
		end
	end)
	for _, instance in Workspace:GetDescendants() do
		localizeInstance(instance)
	end
end

return EffectsController
