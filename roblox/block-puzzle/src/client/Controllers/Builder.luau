--!strict
--[[
	작업대 조작(퍼즐·자유 모드 공용): 조각 고르기 → 고스트 미리보기 → 놓기/빼기.
	  - PC: 마우스로 자리 고르기, 왼쪽 클릭 놓기, 오른쪽 클릭 빼기
	        R 돌리기 · T 눕히기(카메라 기준) · Q/E 아래/위층 · Z/C 시점 · V 위에서 · Backspace 되돌리기 · H 힌트 · 1~9 조각
	  - 모바일: 화면을 눌러 자리 고르기 → "놓기" 버튼, 조각을 누른 뒤 "빼기" 버튼
	고스트는 놓을 수 있으면 조각 색, 겹치거나 범위 밖이면 빨강. 실제 판정은 서버가 한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Make = require(script.Parent.Parent.UI.Make)
local Theme = require(script.Parent.Parent.UI.Theme)
local CameraRig = require(script.Parent.CameraRig)

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Levels)
local Pieces = require(Shared.Puzzle.Pieces)
local Rotation = require(Shared.Puzzle.Rotation)
local Shape = require(Shared.Puzzle.Shape)
local Solver = require(Shared.Puzzle.Solver)
local Sandbox = require(Shared.Game.Sandbox)
local Skins = require(Shared.Game.Config.Skins)
local Strings = require(Shared.Game.Locale.Strings)
local Visual = require(Shared.Game.Visual)

local Builder = {}

local player = Players.LocalPlayer

local root: Frame
local tray: ScrollingFrame
local infoLabel: TextLabel
local tipLabel: TextLabel
local controls: Frame
local sandboxPanel: Frame
local versusLabel: TextLabel
local hintButton: TextButton
local skipButton: TextButton

local board: { [string]: any }? = nil
local boardModel: Model? = nil
local occupied: { [number]: number } = {}
local selected: string? = nil
local rot = 1
local layer = 0
local timerBase = 0
local pointer: Vector2? = nil
local pointerIsViewport = true

local ghostFolder: Folder
local ghost: Model? = nil
local ghostSignature = ""
local hover: { valid: boolean, offset: { number }?, removeId: number? } = { valid = false }
local hintModel: Model? = nil
local hintUntil = 0
local sandboxSlot = 1
local sandboxTitle = 1
local titleKeys: { string } = {}
for key in Sandbox.TITLES do
	table.insert(titleKeys, key)
end
table.sort(titleKeys)

local function skinKey(): string
	local state = Store.state
	return if state and state.skin then state.skin else Skins.DEFAULT
end

local function origin(): Vector3
	return if board then board.origin else Vector3.zero
end

-- ── 회전(카메라 기준 눕히기) ─────────────────────────────

local function yawPower(k: number): number
	local r = 1
	for _ = 1, k % 4 do
		r = Rotation.yaw(r)
	end
	return r
end

local function rotateYaw()
	rot = Rotation.yaw(rot)
end

local function rotateTilt()
	local k = CameraRig.yawStep
	local yk = yawPower(k)
	local tilt = Rotation.compose(Rotation.compose(yk, Rotation.pitch(1)), Rotation.inverse(yk))
	rot = Rotation.compose(tilt, rot)
end

-- ── 판 상태 ─────────────────────────────────────────────

local function rebuildOccupied()
	occupied = {}
	if board == nil then
		return
	end
	for _, p in board.placements do
		for _, c in Solver.placementCells(p) do
			occupied[Shape.key(c.x, c.y, c.z)] = p.id
		end
	end
end

local function countOf(key: string): number
	if board == nil then
		return 0
	end
	if board.unlimited then
		return if board.allowed and board.allowed[key] then math.huge else 0
	end
	return board.inventory[key] or 0
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostSignature = ""
end

local function clearHint()
	if hintModel then
		hintModel:Destroy()
		hintModel = nil
	end
end

local function thumbnail(parent: Instance, key: string)
	local viewport = Make.new("ViewportFrame", {
		Size = UDim2.new(1, 0, 0.7, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local cells = Pieces.oriented(key, 1)
	local model = Visual.buildPiece(Vector3.zero, key, cells, skinKey(), { canQuery = false })
	model.Parent = viewport
	local camera = Instance.new("Camera")
	local center = model:GetBoundingBox().Position
	local size = model:GetExtentsSize().Magnitude
	camera.CFrame = CFrame.lookAt(center + Vector3.new(size * 0.9, size * 0.8, size * 1.1), center)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

local function renderTray()
	Make.clear(tray)
	if board == nil then
		return
	end
	local index = 0
	for _, def in Pieces.list do
		local count = countOf(def.key)
		local show = if board.unlimited then count > 0 else board.inventory[def.key] ~= nil
		if show then
			index += 1
			local isSelected = selected == def.key
			local button = Make.new("TextButton", {
				Name = def.key,
				Text = "",
				AutoButtonColor = true,
				Size = UDim2.fromOffset(86, 96),
				LayoutOrder = index,
				BackgroundColor3 = if isSelected
					then Theme.ACCENT
					elseif count > 0 then Theme.ROW
					else Theme.DISABLED,
				Parent = tray,
			}, {
				Make.corner(12),
				Make.stroke(if isSelected then Theme.TEXT else nil, if isSelected then 3 else 2),
			})
			thumbnail(button, def.key)
			local countText = if board.unlimited then def.name else ("%s ×%d"):format(def.name, count)
			Make.label(("%d %s"):format(index, countText), {
				Size = UDim2.new(1, -6, 0.28, 0),
				Position = UDim2.new(0, 3, 0.7, 0),
				Parent = button,
			})
			button.Activated:Connect(function()
				if count > 0 then
					selected = def.key
					clearGhost()
					renderTray()
				end
			end)
		end
	end
end

local function refreshInfo()
	if board == nil then
		return
	end
	local level = board.levelId and Levels.byId[board.levelId]
	local parts = {}
	if level then
		table.insert(parts, ("#%d %s"):format(level.number, level.name))
	elseif board.mode == "sandbox" then
		table.insert(parts, Strings.get("ui.sandbox"))
	end
	table.insert(parts, Strings.format("ui.moves", { moves = board.moves }))
	if board.total > 0 then
		table.insert(parts, ("%d/%d"):format(board.filled, board.total))
	end
	local t = if board.locked then 0 elseif board.finished then board.elapsed else os.clock() - timerBase
	if board.mode ~= "sandbox" then
		table.insert(parts, Strings.format("ui.time", { time = math.floor(t) }))
	end
	local state = Store.state
	if board.hintsAllowed and state then
		local hints = state.hints
		table.insert(
			parts,
			if hints.unlimited
				then Strings.get("ui.unlimited_hints")
				else Strings.format("ui.free_hints", { free = hints.free, tokens = hints.tokens })
		)
	end
	infoLabel.Text = table.concat(parts, "   ·   ")
end

local function renderVersus()
	local v = Store.versus
	if board == nil or board.mode ~= "versus" or v == nil then
		versusLabel.Visible = false
		return
	end
	versusLabel.Visible = true
	local lines = {}
	if v.state == "countdown" then
		table.insert(lines, Strings.format("ui.versus_wait", { sec = math.ceil(v.startIn) }))
	end
	for _, p in v.players do
		local mark = if p.finished then (" ✔ %.1f초"):format(p.time) else ""
		table.insert(
			lines,
			Strings.format("ui.versus_opponent", { name = p.name, filled = p.filled, total = p.total })
				.. mark
		)
	end
	if v.state == "playing" then
		table.insert(lines, Strings.format("ui.time", { time = math.floor(v.timeLeft) }))
	elseif v.state == "done" then
		local winner = nil
		for _, p in v.players do
			if p.userId == v.winner then
				winner = p.name
			end
		end
		table.insert(
			lines,
			if winner
				then Strings.format("ui.versus_win", { name = winner })
				else Strings.get("ui.versus_draw")
		)
	end
	versusLabel.Text = table.concat(lines, "\n")
end

function Builder.setBoard(payload: { [string]: any }?)
	local previous = board
	board = payload
	clearGhost()
	if payload == nil then
		root.Visible = false
		boardModel = nil
		selected = nil
		clearHint()
		CameraRig.setFocus(nil)
		return
	end
	root.Visible = true
	timerBase = os.clock() - payload.elapsed
	boardModel = workspace:WaitForChild("Boards"):WaitForChild("Board_" .. player.UserId, 5) :: Model?
	rebuildOccupied()
	if previous == nil or previous.levelId ~= payload.levelId or previous.mode ~= payload.mode then
		selected = nil
		rot = 1
		layer = 0
		clearHint()
		local b = payload.bounds
		local cell = Visual.CELL
		local center = payload.origin
			+ Vector3.new((b.minX + b.maxX + 1) * cell / 2, 2 * cell, (b.minZ + b.maxZ + 1) * cell / 2)
		CameraRig.setFocus(center, math.max(b.maxX - b.minX, b.maxZ - b.minZ, b.maxY) * cell / 2)
		local level = payload.levelId and Levels.byId[payload.levelId]
		tipLabel.Text = if level and level.tip then level.tip else ""
		tipLabel.Visible = tipLabel.Text ~= ""
	end
	-- 다 쓴 조각은 선택 해제
	if selected and countOf(selected) <= 0 then
		selected = nil
	end
	if selected == nil then
		for _, def in Pieces.list do
			if countOf(def.key) > 0 then
				selected = def.key
				break
			end
		end
	end
	if previous and #payload.placements ~= #previous.placements then
		clearHint()
	end
	hintButton.Visible = payload.hintsAllowed
	skipButton.Visible = payload.skipAllowed
	sandboxPanel.Visible = payload.mode == "sandbox"
	renderTray()
	refreshInfo()
	renderVersus()
end

function Builder.showHint(hint: { [string]: any })
	clearHint()
	if board == nil then
		return
	end
	hintUntil = os.clock() + 8
	if hint.kind == "place" and hint.placement then
		local p = hint.placement
		selected = p.piece
		rot = p.rot
		layer = 0
		local model = Visual.buildPiece(origin(), p.piece, Solver.placementCells(p), skinKey(), {
			color = Visual.rgb(Skins.HINT),
			transparency = 0.35,
			material = Enum.Material.Neon,
			canQuery = false,
		})
		model.Parent = ghostFolder
		hintModel = model
		renderTray()
	elseif hint.kind == "remove" and hint.removeId and boardModel then
		local pieces = boardModel:FindFirstChild("Pieces")
		local target = pieces and pieces:FindFirstChild("p_" .. hint.removeId)
		if target then
			local model = Instance.new("Model")
			local box = Instance.new("SelectionBox")
			box.Color3 = Visual.rgb(Skins.HINT)
			box.LineThickness = 0.2
			box.Adornee = target :: any
			box.Parent = model
			model.Parent = ghostFolder
			hintModel = model
		end
	end
end

-- ── 고스트 ──────────────────────────────────────────────

local function rayFromPointer(): Ray?
	local camera = workspace.CurrentCamera
	if pointerIsViewport or pointer == nil then
		local location = UserInputService:GetMouseLocation()
		return camera:ViewportPointToRay(location.X, location.Y)
	end
	local p = pointer :: Vector2
	return camera:ScreenPointToRay(p.X, p.Y)
end

local function computeHover()
	hover = { valid = false }
	if board == nil or boardModel == nil or board.finished or board.locked then
		return
	end
	local ray = rayFromPointer()
	if ray == nil then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { boardModel :: Model }
	local result = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if result == nil then
		return
	end
	local inst = result.Instance
	local o = origin()
	local cx, cy, cz
	local placementId = inst:GetAttribute("PlacementId")
	if inst.Name == "S" and typeof(inst:GetAttribute("Cell")) == "Vector3" then
		local c = inst:GetAttribute("Cell") :: Vector3
		cx, cy, cz = c.X, c.Y, c.Z
	else
		cx, cy, cz = Visual.toCell(o, result.Position + result.Normal * (Visual.CELL * 0.5))
	end
	if type(placementId) == "number" then
		hover.removeId = placementId
	end
	if selected == nil then
		return
	end
	cy = math.max(0, cy + layer)
	local cells = Pieces.oriented(selected :: string, rot)
	local first = cells[1]
	local ox, oy, oz = cx - first.x, cy - first.y, cz - first.z
	local b = board.bounds
	local valid = countOf(selected :: string) > 0
	for _, c in cells do
		local x, y, z = c.x + ox, c.y + oy, c.z + oz
		local outside = x < b.minX or x > b.maxX or y < b.minY or y > b.maxY or z < b.minZ or z > b.maxZ
		if outside or occupied[Shape.key(x, y, z)] ~= nil then
			valid = false
		end
	end
	hover.valid = valid
	hover.offset = { ox, oy, oz }
end

local function updateGhost()
	if selected == nil or hover.offset == nil then
		clearGhost()
		return
	end
	local off = hover.offset :: { number }
	local signature = ("%s|%d|%d,%d,%d|%s"):format(
		selected :: string,
		rot,
		off[1],
		off[2],
		off[3],
		tostring(hover.valid)
	)
	if signature == ghostSignature then
		return
	end
	clearGhost()
	ghostSignature = signature
	local cells =
		Solver.placementCells({ piece = selected :: string, rot = rot, x = off[1], y = off[2], z = off[3] })
	local model = Visual.buildPiece(origin(), selected :: string, cells, skinKey(), {
		transparency = 0.45,
		canQuery = false,
		color = if hover.valid then nil else Visual.rgb(Skins.WRONG),
	})
	model.Parent = ghostFolder
	ghost = model
end

local function place()
	if board == nil or selected == nil or not hover.valid or hover.offset == nil then
		return
	end
	local off = hover.offset :: { number }
	Net.send("Place", selected, rot, off[1], off[2], off[3])
end

local function removeHovered()
	if hover.removeId then
		Net.send("Remove", hover.removeId)
	end
end

-- ── 화면 ────────────────────────────────────────────────

local function controlButton(textKey: string, color: Color3, onClick: () -> (), order: number): TextButton
	return Make.button(Strings.get(textKey), color, onClick, {
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = order,
		Parent = controls,
	})
end

function Builder.mount(screen: ScreenGui)
	ghostFolder = Instance.new("Folder")
	ghostFolder.Name = "LocalGhost"
	ghostFolder.Parent = workspace

	root = Make.new("Frame", {
		Name = "Builder",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = screen,
	})
	infoLabel = Make.label("", {
		Size = UDim2.new(0.7, 0, 0, 40),
		Position = UDim2.new(0.15, 0, 0, 8),
		BackgroundTransparency = 0.25,
		BackgroundColor3 = Theme.PANEL,
		Parent = root,
	})
	Make.corner(12).Parent = infoLabel
	tipLabel = Make.label("", {
		Size = UDim2.new(0.6, 0, 0, 34),
		Position = UDim2.new(0.2, 0, 0, 54),
		TextColor3 = Theme.ACCENT,
		BackgroundTransparency = 0.4,
		BackgroundColor3 = Theme.BG,
		Parent = root,
	})
	Make.corner(10).Parent = tipLabel
	versusLabel = Make.label("", {
		Size = UDim2.new(0, 260, 0, 120),
		Position = UDim2.new(0, 12, 0, 100),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.PANEL,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = root,
	})
	Make.corner(12).Parent = versusLabel

	tray = Make.new("ScrollingFrame", {
		Name = "Tray",
		Size = UDim2.new(0.72, 0, 0, 112),
		Position = UDim2.new(0.02, 0, 1, -122),
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.2,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.X,
		Parent = root,
	}, { Make.corner(14), Make.padding(6), Make.list(6, true) })

	controls = Make.new("Frame", {
		Name = "Controls",
		Size = UDim2.new(0, 150, 0, 600),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 60),
		BackgroundTransparency = 1,
		Parent = root,
	}, { Make.list(5) })
	controlButton("ui.place", Theme.GOOD, place, 1)
	controlButton("ui.remove", Theme.BAD, removeHovered, 2)
	controlButton("ui.rotate", Theme.BLUE, rotateYaw, 3)
	controlButton("ui.tilt", Theme.BLUE, rotateTilt, 4)
	controlButton("ui.up", Theme.ROW, function()
		layer += 1
	end, 5)
	controlButton("ui.down", Theme.ROW, function()
		layer = math.max(-8, layer - 1)
	end, 6)
	controlButton("ui.undo", Theme.ROW, function()
		Net.send("Undo")
	end, 7)
	hintButton = controlButton("ui.hint", Theme.ACCENT, function()
		Net.send("RequestHint")
	end, 8)
	controlButton("ui.cam_left", Theme.ROW, function()
		CameraRig.turn(-1)
	end, 9)
	controlButton("ui.cam_right", Theme.ROW, function()
		CameraRig.turn(1)
	end, 10)
	controlButton("ui.top_view", Theme.ROW, CameraRig.toggleTop, 11)
	controlButton("ui.reset", Theme.ROW, function()
		Net.send("ResetBoard")
	end, 12)
	skipButton = controlButton("ui.skip", Theme.DISABLED, function()
		Net.send("UseSkip")
	end, 13)
	controlButton("ui.leave", Theme.BAD, function()
		Net.send("LeaveBoard")
	end, 14)

	sandboxPanel = Make.new("Frame", {
		Name = "SandboxPanel",
		Size = UDim2.new(0.24, 0, 0, 112),
		Position = UDim2.new(0.75, 0, 1, -122),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = root,
	}, { Make.corner(14), Make.padding(6) })
	Make.new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -4, 0, 30),
		CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = sandboxPanel,
	})
	local slotButton: TextButton
	local titleButton: TextButton
	local function refreshSandboxLabels()
		slotButton.Text = ("칸 %d"):format(sandboxSlot)
		titleButton.Text = Sandbox.TITLES[titleKeys[sandboxTitle]]
	end
	slotButton = Make.button("", Theme.ROW, function()
		sandboxSlot = sandboxSlot % #Sandbox.SLOTS + 1
		refreshSandboxLabels()
	end, { LayoutOrder = 1, Parent = sandboxPanel })
	titleButton = Make.button("", Theme.ROW, function()
		sandboxTitle = sandboxTitle % #titleKeys + 1
		refreshSandboxLabels()
	end, { LayoutOrder = 2, Parent = sandboxPanel })
	Make.button(Strings.get("ui.save"), Theme.GOOD, function()
		Net.send("SaveBuild", Sandbox.SLOTS[sandboxSlot], titleKeys[sandboxTitle])
	end, { LayoutOrder = 3, Parent = sandboxPanel })
	Make.button(Strings.get("ui.load"), Theme.BLUE, function()
		Net.send("LoadBuild", Sandbox.SLOTS[sandboxSlot])
	end, { LayoutOrder = 4, Parent = sandboxPanel })
	Make.button(Strings.get("ui.publish"), Theme.ACCENT, function()
		Net.send("PublishBuild", Sandbox.SLOTS[sandboxSlot])
	end, { LayoutOrder = 5, Parent = sandboxPanel })
	Make.button(Strings.get("ui.unpublish"), Theme.ROW, function()
		Net.send("PublishBuild", "none")
	end, { LayoutOrder = 6, Parent = sandboxPanel })
	refreshSandboxLabels()
end

local KEY_INDEX = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

local function selectByIndex(index: number)
	local buttons = {}
	for _, child in tray:GetChildren() do
		if child:IsA("TextButton") then
			table.insert(buttons, child)
		end
	end
	table.sort(buttons, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	local button = buttons[index]
	if button and countOf(button.Name) > 0 then
		selected = button.Name
		clearGhost()
		renderTray()
	end
end

function Builder.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if board == nil or processed then
			return
		end
		local key = input.KeyCode
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			pointerIsViewport = true
			computeHover()
			place()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			pointerIsViewport = true
			computeHover()
			removeHovered()
		elseif key == Enum.KeyCode.R then
			rotateYaw()
		elseif key == Enum.KeyCode.T then
			rotateTilt()
		elseif key == Enum.KeyCode.E then
			layer += 1
		elseif key == Enum.KeyCode.Q then
			layer = math.max(-8, layer - 1)
		elseif key == Enum.KeyCode.Z then
			CameraRig.turn(-1)
		elseif key == Enum.KeyCode.C then
			CameraRig.turn(1)
		elseif key == Enum.KeyCode.V then
			CameraRig.toggleTop()
		elseif key == Enum.KeyCode.Backspace then
			Net.send("Undo")
		elseif key == Enum.KeyCode.H and board.hintsAllowed then
			Net.send("RequestHint")
		elseif KEY_INDEX[key] then
			selectByIndex(KEY_INDEX[key])
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			pointerIsViewport = true
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, processedByUI)
		if processedByUI or board == nil then
			return
		end
		pointer = position
		pointerIsViewport = false
	end)

	RunService.RenderStepped:Connect(function()
		if board == nil then
			return
		end
		computeHover()
		updateGhost()
		refreshInfo()
		if hintModel and os.clock() > hintUntil then
			clearHint()
		end
	end)

	Store.subscribe("versus", function()
		renderVersus()
	end)
	Store.subscribe("state", function()
		if board then
			renderTray()
		end
	end)
end

return Builder
