--!strict
-- 루트 ScreenGui + 반응형 UIScale (Layout.scale)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Store = require(script.Parent.Parent.Store)
local Make = require(script.Parent.Make)

local Root = {}

local gui: ScreenGui = Make.new("ScreenGui", {
	Name = "NeonBeatUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
})
local scale: UIScale = Make.new("UIScale", { Parent = gui })

Root.gui = gui
Root.isTouch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local function viewport(): Vector2
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else Layout.REFERENCE
end

function Root.viewport(): Vector2
	return viewport()
end

function Root.uiScale(): number
	return scale.Scale
end

local function refresh()
	scale.Scale = Layout.scale(viewport(), Store.get("textScale"), Root.isTouch)
end

refresh()
Store.on("textScale", refresh)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
end

return Root
