--!strict
--[[
	월드 글자(등불·문 표지판, 순위판)를 내 언어로 바꾼다(폴리싱 Phase 7).
	서버는 기본(한국어) 글자와 함께 키를 속성으로 단다:
	  ProximityPrompt : LC_ActionKey, LC_ObjectKey
	  TextLabel       : LC_TextKey + 자리표시 값 LC_Arg_<이름>
	클라이언트가 바꾼 글자는 내 화면에만 보인다(복제되지 않음).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local Localizer = {}

local function argsOf(inst: Instance): { [string]: any }
	local args = {}
	for name, value in inst:GetAttributes() do
		local key = name:match("^LC_Arg_(%w+)$")
		if key then
			args[key] = value
		end
	end
	return args
end

function Localizer.apply(inst: Instance)
	if inst:IsA("ProximityPrompt") then
		local action = inst:GetAttribute("LC_ActionKey")
		local object = inst:GetAttribute("LC_ObjectKey")
		if type(action) == "string" then
			inst.ActionText = Strings.get(action)
		end
		if type(object) == "string" then
			inst.ObjectText = Strings.get(object)
		end
	elseif inst:IsA("TextLabel") then
		local key = inst:GetAttribute("LC_TextKey")
		if type(key) == "string" then
			inst.Text = Strings.format(key, argsOf(inst))
		end
	end
end

function Localizer.applyAll(root: Instance?)
	if root == nil then
		return
	end
	for _, inst in root:GetDescendants() do
		Localizer.apply(inst)
	end
end

function Localizer.start()
	local function hook(root: Instance)
		Localizer.applyAll(root)
		root.DescendantAdded:Connect(function(inst)
			task.defer(Localizer.apply, inst)
		end)
	end
	local citadel = workspace:FindFirstChild("Citadel")
	if citadel then
		hook(citadel)
	else
		local connection: RBXScriptConnection? = nil
		connection = workspace.ChildAdded:Connect(function(child)
			if child.Name == "Citadel" then
				hook(child)
				if connection then
					connection:Disconnect()
				end
			end
		end)
	end
end

return Localizer
