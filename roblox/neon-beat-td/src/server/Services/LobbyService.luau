--!strict
-- 로비: 맵×모드 큐 패드 생성, 참가/이탈 처리, 카운트다운 후 TeleportStub 으로 매치 시작.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LobbyBuilder = require(ReplicatedStorage.Shared.Maps.LobbyBuilder)
local PartyQueue = require(ReplicatedStorage.Shared.Lobby.PartyQueue)
local Strings = require(ReplicatedStorage.Shared.Localization.Strings)
local MapService = require(script.Parent.MapService)
local RemoteService = require(script.Parent.RemoteService)
local TeleportStub = require(script.Parent.TeleportStub)

local LobbyService = {}

local PAD_SPACING = 14

local queue: any = nil
local padLabels: { [string]: TextLabel } = {}

local function buildPads(): { PartyQueue.PadDef }
	local defs: { any } = {}
	for mi, mapId in GameConfig.MAPS do
		for di, modeId in GameConfig.MODES do
			table.insert(
				defs,
				{ id = mapId .. ":" .. modeId, mapId = mapId, modeId = modeId, row = mi, col = di }
			)
		end
	end
	return defs
end

local function makePadPart(def: any, parent: Instance)
	local part = Instance.new("Part")
	part.Name = def.id
	part.Anchored = true
	part.Size = Vector3.new(10, 1, 10)
	part.Position = Vector3.new((def.col - 2) * PAD_SPACING, 0.5, def.row * PAD_SPACING)
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromHSV((def.row * 0.27 + def.col * 0.11) % 1, 0.7, 1)
	part.Parent = parent

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Strings.get("ko", "lobby.join") .. " · " .. Strings.get("en", "lobby.join")
	prompt.ObjectText = Strings.get("en", "map." .. def.mapId)
		.. " / "
		.. Strings.get("en", "mode." .. def.modeId)
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player: Player)
		queue:join(player.UserId, def.id)
	end)

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 60)
	bb.StudsOffset = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop = true
	bb.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = bb
	padLabels[def.id] = label
end

local function refreshLabels()
	for padId, label in padLabels do
		local pad = queue:getPad(padId)
		if pad then
			local mapName = Strings.get("ko", "map." .. pad.def.mapId)
			local modeName = Strings.get("ko", "mode." .. pad.def.modeId)
			local status = if pad.timer
				then Strings.get("ko", "lobby.starting", { sec = math.ceil(pad.timer) })
				else Strings.get(
					"ko",
					"lobby.waiting",
					{ count = #pad.members, max = GameConfig.MAX_PARTY_SIZE }
				)
			label.Text = mapName .. " · " .. modeName .. "\n" .. status
		end
	end
end

function LobbyService.init(startMatch: (players: { Player }, data: any) -> ())
	local defs = buildPads()
	queue = PartyQueue.new(defs)

	local folder = Instance.new("Folder")
	folder.Name = "Lobby"
	folder.Parent = workspace
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = LobbyBuilder.FLOOR_SIZE
	floor.Position = LobbyBuilder.FLOOR_CENTER + Vector3.new(0, -0.5, 0)
	floor.Color = Color3.fromRGB(20, 18, 38)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Parent = folder
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Position = Vector3.new(0, 0.5, 28)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = Color3.fromRGB(70, 220, 255)
	spawn.Material = Enum.Material.Neon
	spawn.Parent = folder
	for _, def in defs do
		makePadPart(def, folder)
	end
	-- 로비 무대 장식 (기본 도형만, 패드 영역 밖)
	MapService.spawn(LobbyBuilder.build(), folder)

	RemoteService.on("JoinQueue", function(player: Player, padId: any)
		if type(padId) ~= "string" or #padId > 40 then
			return
		end
		queue:join(player.UserId, padId)
	end)
	RemoteService.on("LeaveQueue", function(player: Player)
		queue:leave(player.UserId)
	end)
	Players.PlayerRemoving:Connect(function(player)
		queue:leave(player.UserId)
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		local step = acc
		acc = 0
		for _, launch in queue:update(step) do
			local party = {}
			for _, uid in launch.userIds do
				local p = Players:GetPlayerByUserId(uid)
				if p then
					table.insert(party, p)
				end
			end
			if #party > 0 then
				TeleportStub.launch(party, launch, startMatch)
			end
		end
		refreshLabels()
	end)
	refreshLabels()
end

function LobbyService.leave(player: Player)
	if queue then
		queue:leave(player.UserId)
	end
end

return LobbyService
