--!strict
--[[
	클라이언트 진입점: 화면(ScreenGui)을 만들고 컨트롤러를 띄운다.
	UIScale 로 화면 크기에 맞추되 터치 버튼이 48px 아래로 작아지지 않게 하한을 둔다(UI/TouchTarget).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TouchTarget = require(ReplicatedStorage.Shared.UI.TouchTarget)

local Controllers = script.Parent.Controllers

local StateController = require(Controllers.StateController)
local HudController = require(Controllers.HudController)
local ShopController = require(Controllers.ShopController)
local TraineeController = require(Controllers.TraineeController)
local DailyController = require(Controllers.DailyController)
local InfoController = require(Controllers.InfoController)
local EngagementController = require(Controllers.EngagementController)
local EffectsController = require(Controllers.EffectsController)
local QuestController = require(Controllers.QuestController)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "StageTycoonHud"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets

local scale = Instance.new("UIScale")
scale.Parent = screen

local function updateScale()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	scale.Scale = TouchTarget.scaleFor(camera.ViewportSize)
	HudController.relayout(camera.ViewportSize, scale.Scale)
end

HudController.build(screen)
ShopController.build(screen)
TraineeController.build(screen)
DailyController.build(screen)
InfoController.build(screen)
EngagementController.build(screen)
QuestController.build(screen)

screen.Parent = player:WaitForChild("PlayerGui")

updateScale()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end

EffectsController.start()
StateController.start()
