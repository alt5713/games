--!strict
-- 클라이언트 스모크 테스트용 가짜 Instance (엔진 없이 UI 코드를 실제로 실행해 nil 오류 등을 잡는다).
-- 속성 저장 / 부모-자식 트리 / 이벤트(Signal) / 자주 쓰는 메서드만 흉내 낸다. 렌더링은 하지 않는다.

local roblox = require("@lune/roblox")
local Signal = require("./Signal")

local FakeInstance = {}

local GUI_CLASSES = {
	ScreenGui = true,
	Frame = true,
	TextLabel = true,
	TextButton = true,
	ImageLabel = true,
	ImageButton = true,
	ScrollingFrame = true,
	BillboardGui = true,
	TextBox = true,
}
local PART_CLASSES = { Part = true, SpawnLocation = true, MeshPart = true }
local EVENTS = {
	Activated = true,
	MouseButton1Click = true,
	InputBegan = true,
	InputEnded = true,
	Triggered = true,
	ChildAdded = true,
	ChildRemoved = true,
	Changed = true,
	Touched = true,
	Completed = true,
	OnClientEvent = true,
	OnServerEvent = true,
	CharacterAdded = true,
}

local function defaults(className: string): { [string]: any }
	local d: { [string]: any } = { Name = className, Archivable = true }
	if GUI_CLASSES[className] then
		d.Size = roblox.UDim2.new()
		d.Position = roblox.UDim2.new()
		d.AnchorPoint = roblox.Vector2.new()
		d.Visible = true
		d.Text = ""
		d.TextTransparency = 0
		d.BackgroundTransparency = 0
		d.AbsoluteSize = roblox.Vector2.new(100, 40)
		d.AbsolutePosition = roblox.Vector2.new()
		d.ZIndex = 1
		d.LayoutOrder = 0
		d.Enabled = true
		d.CanvasSize = roblox.UDim2.new()
	elseif PART_CLASSES[className] then
		d.Size = roblox.Vector3.new(4, 1, 2)
		d.CFrame = roblox.CFrame.new()
		d.Position = roblox.Vector3.new()
		d.Transparency = 0
		d.Anchored = false
		d.CanCollide = true
	elseif className == "UIScale" then
		d.Scale = 1
	elseif className == "UIStroke" then
		d.Thickness = 1
	end
	return d
end

local BASES: { [string]: { string } } = {
	TextButton = { "GuiButton", "GuiObject", "GuiBase2d" },
	ImageButton = { "GuiButton", "GuiObject", "GuiBase2d" },
	TextLabel = { "GuiObject", "GuiBase2d" },
	Frame = { "GuiObject", "GuiBase2d" },
	ScrollingFrame = { "GuiObject", "GuiBase2d" },
	ImageLabel = { "GuiObject", "GuiBase2d" },
	ScreenGui = { "LayerCollector", "GuiBase2d" },
	BillboardGui = { "LayerCollector", "GuiBase2d" },
	Part = { "BasePart", "PVInstance" },
	SpawnLocation = { "Part", "BasePart", "PVInstance" },
	Model = { "PVInstance" },
	UIListLayout = { "UIGridStyleLayout", "UILayout" },
	UIGridLayout = { "UIGridStyleLayout", "UILayout" },
}

local MARK = {} -- typeof 판별용

function FakeInstance.isFake(v: any): boolean
	return type(v) == "table" and rawget(v, "__fake") == MARK
end

function FakeInstance.new(className: string, parent: any?): any
	local props = defaults(className)
	local children: { any } = {}
	local signals: { [string]: any } = {}
	local attributes: { [string]: any } = {}
	local self: any = { __fake = MARK, ClassName = className }
	local methods: { [string]: any } = {}

	local function setParent(newParent: any)
		local old = props.Parent
		if old == newParent then
			return
		end
		if old and FakeInstance.isFake(old) then
			old:_removeChild(self)
		end
		props.Parent = newParent
		if newParent and FakeInstance.isFake(newParent) then
			newParent:_addChild(self)
		end
	end

	function methods._addChild(_, c)
		table.insert(children, c)
		if signals.ChildAdded then
			signals.ChildAdded:Fire(c)
		end
	end
	function methods._removeChild(_, c)
		local i = table.find(children, c)
		if i then
			table.remove(children, i)
		end
	end
	function methods.GetChildren()
		return table.clone(children)
	end
	function methods.GetDescendants()
		local out = {}
		local function walk(list)
			for _, c in list do
				table.insert(out, c)
				walk(c:GetChildren())
			end
		end
		walk(children)
		return out
	end
	function methods.FindFirstChild(_, name: string, recursive: boolean?)
		for _, c in children do
			if c.Name == name then
				return c
			end
		end
		if recursive then
			for _, c in children do
				local found = c:FindFirstChild(name, true)
				if found then
					return found
				end
			end
		end
		return nil
	end
	function methods.WaitForChild(s, name: string, _timeout: number?)
		return s:FindFirstChild(name)
	end
	function methods.IsA(_, name: string)
		if name == className or name == "Instance" then
			return true
		end
		return table.find(BASES[className] or {}, name) ~= nil
	end
	function methods.FindFirstChildOfClass(_, name: string)
		for _, c in children do
			if c.ClassName == name then
				return c
			end
		end
		return nil
	end
	function methods.FindFirstChildWhichIsA(_, name: string)
		for _, c in children do
			if c:IsA(name) then
				return c
			end
		end
		return nil
	end
	function methods.FindFirstAncestorOfClass(_, name: string)
		local p = props.Parent
		while p do
			if FakeInstance.isFake(p) and p.ClassName == name then
				return p
			end
			p = if FakeInstance.isFake(p) then p.Parent else nil
		end
		return nil
	end
	function methods.Destroy()
		for _, c in table.clone(children) do
			c:Destroy()
		end
		setParent(nil)
		rawset(self, "__destroyed", true)
	end
	function methods.ClearAllChildren()
		for _, c in table.clone(children) do
			c:Destroy()
		end
	end
	function methods.SetAttribute(_, k: string, v: any)
		attributes[k] = v
	end
	function methods.GetAttribute(_, k: string)
		return attributes[k]
	end
	function methods.GetPropertyChangedSignal(_, prop: string)
		local key = "__changed_" .. prop
		signals[key] = signals[key] or Signal.new()
		return signals[key]
	end
	function methods.Clone()
		local c = FakeInstance.new(className)
		for k, v in props do
			if k ~= "Parent" then
				c[k] = v
			end
		end
		return c
	end
	function methods.GetFullName()
		return props.Name
	end
	function methods.SetPrimaryPartCFrame(_, cf)
		props.CFrame = cf
	end
	function methods.PivotTo(_, cf)
		props.CFrame = cf
	end
	-- Sound / ParticleEmitter: 호출 횟수만 기록 (연출 테스트용)
	function methods.Play(s)
		s.PlayCount = (s.PlayCount or 0) + 1
	end
	function methods.Stop() end
	function methods.Emit(s, n: number?)
		s.EmitCount = (s.EmitCount or 0) + (n or 1)
	end
	function methods.GetPivot()
		return props.CFrame or roblox.CFrame.new()
	end

	setmetatable(self, {
		__index = function(_, key)
			if methods[key] then
				return methods[key]
			end
			if EVENTS[key] then
				signals[key] = signals[key] or Signal.new()
				return signals[key]
			end
			if key == "Parent" then
				return props.Parent
			end
			local v = props[key]
			if v ~= nil then
				return v
			end
			-- 이름이 같은 자식 (Roblox 의 instance.ChildName 접근)
			for _, c in children do
				if c.Name == key then
					return c
				end
			end
			return nil
		end,
		__newindex = function(_, key, value)
			if key == "Parent" then
				setParent(value)
				return
			end
			if EVENTS[key] then
				error("cannot assign event " .. key)
			end
			local old = props[key]
			props[key] = value
			local sig = signals["__changed_" .. key]
			if sig and old ~= value then
				sig:Fire()
			end
		end,
		__tostring = function()
			return className .. "(" .. tostring(props.Name) .. ")"
		end,
	})
	if parent then
		setParent(parent)
	end
	return self
end

-- typeof 대체: 가짜 Instance → "Instance", Signal → "RBXScriptSignal"
function FakeInstance.typeof(v: any): string
	if FakeInstance.isFake(v) then
		return "Instance"
	end
	if type(v) == "table" and getmetatable(v) == Signal then
		return "RBXScriptSignal"
	end
	return typeof(v)
end

FakeInstance.Signal = Signal

return FakeInstance
