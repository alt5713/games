--!nonstrict
--[[
	서버 통합 테스트: 진짜 서버 서비스(Main.server.luau 와 같은 순서)를 띄우고, 가짜 플레이어 3명이
	원격 요청을 보내는 것처럼 핸들러를 불러 전체 흐름을 확인한다. 시간은 Clock.set 으로 직접 흘린다.
	  접속·세션 잠금 → 등불 휴식 → 서버 판정 공격(거리·각도) → 잡몹 처치·불씨 → 잡몹 공격·구르기 무적
	  → 쓰러짐·불씨 그림자·부활·회수 → 지름길(안쪽에서만) → 보스전(텔레그래프·2페이즈·승리·타임어택 순위)
	  → 협동 소환(도우미 2명 제한, 보스 체력 증가) → 영수증 중복 방지·외형 적용 → 잘못된 요청 거부 → 퇴장 저장
	DataStore 는 MockDataStore, 원격은 tests/lib/FakeNetService(진짜 RemoteGuard 사용)로 바꾼다.
	사용: lune run tests/server_flow.luau
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local VirtualGame = require("./lib/VirtualGame")

local real = roblox.Instance.new("DataModel")
local realWorkspace = real:GetService("Workspace")

local function signal()
	local callbacks = {}
	return {
		callbacks = callbacks,
		Connect = function(_self, fn)
			table.insert(callbacks, fn)
			return { Disconnect = function() end }
		end,
		fire = function(...)
			for _, fn in callbacks do
				fn(...)
			end
		end,
	}
end

-- Lune 인스턴스에 없는 이벤트·메서드
local promptSignals = {}
roblox.implementProperty("ProximityPrompt", "Triggered", function(self)
	promptSignals[self] = promptSignals[self] or signal()
	return promptSignals[self]
end)
local diedSignals = {}
roblox.implementProperty("Humanoid", "Died", function(self)
	diedSignals[self] = diedSignals[self] or signal()
	return diedSignals[self]
end)
roblox.implementMethod("Instance", "WaitForChild", function(self, name)
	local child = self:FindFirstChild(name)
	if child == nil then
		error("no child " .. tostring(name) .. " in " .. self.Name)
	end
	return child
end)
roblox.implementMethod("Model", "PivotTo", function(self, cf)
	local primary = self.PrimaryPart or self:FindFirstChild("HumanoidRootPart")
	if primary == nil then
		return
	end
	local delta = cf * primary.CFrame:Inverse()
	for _, d in self:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = delta * d.CFrame
		end
	end
end)

local playerAdded, playerRemoving = signal(), signal()
local players = {}

local function makeCharacter(player)
	local model = roblox.Instance.new("Model")
	model.Name = player.Name
	local root = roblox.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = roblox.Vector3.new(2, 2, 1)
	root.CFrame = roblox.CFrame.new(0, 3, -8)
	root.Parent = model
	for _, name in { "RightHand", "UpperTorso", "LowerTorso" } do
		local part = roblox.Instance.new("Part")
		part.Name = name
		part.CFrame = root.CFrame
		part.Parent = model
	end
	local humanoid = roblox.Instance.new("Humanoid")
	humanoid.Parent = model
	model.PrimaryPart = root
	model.Parent = realWorkspace
	return model
end

local function makePlayer(userId, name)
	local attributes = {}
	local p
	p = {
		__fakePlayer = true,
		UserId = userId,
		Name = name,
		DisplayName = name,
		Parent = {},
		Character = nil,
		CharacterAdded = signal(),
		kicked = nil,
		loads = 0,
		Kick = function(self, reason)
			self.kicked = reason
		end,
		SetAttribute = function(_self, key, value)
			attributes[key] = value
		end,
		GetAttribute = function(_self, key)
			return attributes[key]
		end,
		LoadCharacter = function(self)
			self.loads += 1
			if self.Character then
				self.Character:Destroy()
			end
			self.Character = makeCharacter(self)
			self.CharacterAdded.fire(self.Character)
		end,
	}
	return p
end

local datastores = {}
local MockDataStore -- 아래에서 로드

local marketplace = {
	PromptGamePassPurchaseFinished = signal(),
	prompts = {},
	UserOwnsGamePassAsync = function()
		return false
	end,
	PromptProductPurchase = function(self, player, id)
		table.insert(self.prompts, { player = player, id = id })
	end,
	PromptGamePassPurchase = function(self, player, id)
		table.insert(self.prompts, { player = player, id = id })
	end,
}

local function tweenStub()
	return {
		Create = function()
			return { Play = function() end, Completed = signal() }
		end,
	}
end

local guidCounter = 0
local playersService = {
	PlayerAdded = playerAdded,
	PlayerRemoving = playerRemoving,
	CharacterAutoLoads = true,
	GetPlayers = function()
		return table.clone(players)
	end,
	GetPlayerByUserId = function(_self, id)
		for _, p in players do
			if p.UserId == id then
				return p
			end
		end
		return nil
	end,
	GetNameFromUserIdAsync = function(_self, id)
		return "user" .. id
	end,
}
local stubs = {
	Players = playersService,
	RunService = {
		Heartbeat = signal(),
		IsStudio = function()
			return true
		end,
	},
	MarketplaceService = marketplace,
	DataStoreService = {
		GetDataStore = function(_self, name)
			datastores[name] = datastores[name] or MockDataStore.new()
			return datastores[name]
		end,
		GetOrderedDataStore = function(_self, name)
			datastores[name] = datastores[name] or MockDataStore.new()
			return datastores[name]
		end,
	},
	HttpService = {
		GenerateGUID = function()
			guidCounter += 1
			return "guid-" .. guidCounter
		end,
	},
	TweenService = tweenStub(),
	Lighting = real:GetService("Lighting"),
}

local virtualGame, virtualRequire
local bindToClose = {}
local gameProxy = {
	JobId = "job-1",
	GetService = function(_self, name)
		if name == "Workspace" then
			return realWorkspace
		elseif stubs[name] then
			return stubs[name]
		end
		return virtualGame:GetService(name)
	end,
	BindToClose = function(_self, fn)
		table.insert(bindToClose, fn)
	end,
}

local realTypeof = typeof
virtualGame, virtualRequire = VirtualGame.create(process.cwd, "test.project.json", {
	game = gameProxy,
	workspace = realWorkspace,
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
	TweenInfo = roblox.TweenInfo,
	RaycastParams = roblox.RaycastParams,
	task = task,
	typeof = function(value)
		if type(value) == "table" and rawget(value, "__fakePlayer") then
			return "Instance"
		end
		return realTypeof(value)
	end,
	warn = function(...)
		print("[warn]", ...)
	end,
})

local Server = virtualGame:GetService("ServerScriptService").Server
local Shared = virtualGame:GetService("ReplicatedStorage").Shared
local Tests = virtualGame:GetService("ServerStorage").Tests
MockDataStore = virtualRequire(Tests.mocks.MockDataStore)

-- 원격 대체 + 테스트용 상품 id(예시)
rawset(Server.Services.NetService, "_filePath", process.cwd .. "/tests/lib/FakeNetService.luau")
local Monetization = virtualRequire(Shared.Game.Config.Monetization)
Monetization.productByKey.cos_cloak_dawn.id = 9101
Monetization.productByKey.cos_weapon_starlight.id = 9102

-- 시계: 전투 시계 T, 벽시계 W(os.time 대신)
local T, W = 1000, 1800000000
local Clock = virtualRequire(Server.Clock)
Clock.set(function()
	return T
end, function()
	return W
end)

local BossDefs = virtualRequire(Shared.Enemies.BossDefs)
local Layout = virtualRequire(Shared.Game.Layout)
local Tuning = virtualRequire(Shared.Game.Config.Tuning)
local Geometry = virtualRequire(Shared.Combat.Geometry)
local TimeAttack = virtualRequire(Shared.Game.TimeAttack)

local checks = 0
local function check(name, fn)
	local ok, err = pcall(fn)
	checks += 1
	if not ok then
		print("FLOW FAIL " .. name .. ": " .. tostring(err))
		process.exit(1)
	end
	print("ok  " .. name)
end

local names = {
	"NetService",
	"WorldService",
	"DataService",
	"MonetizationService",
	"CombatService",
	"EnemyService",
	"PartyService",
	"BossService",
	"LanternService",
	"AvatarService",
	"LeaderboardService",
	"StateService",
}
local S = {}
for _, name in names do
	S[name] = virtualRequire(Server.Services[name])
end
for _, name in names do
	if S[name].init then
		S[name].init()
	end
end
S.CombatService.setOccluders({ realWorkspace:FindFirstChild("Citadel") })
for _, name in names do
	if S[name].start then
		S[name].start()
	end
end

local Net = S.NetService
local Combat = S.CombatService
local Data = S.DataService

local DT = 1 / 30
local function stepFor(seconds)
	local target = T + seconds
	while T < target do
		T += DT
		Combat.step(T, DT)
		S.EnemyService.step(T, DT)
		S.BossService.step(T, DT)
		S.LanternService.step(T, DT)
	end
	task.wait()
end

local function root(player)
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

-- 플레이어를 (x, z)에 세우고 (tx, tz)를 보게 한다. MoveCheck 기준점도 같이 옮긴다.
local function place(player, x, z, tx, tz)
	local y = Layout.floorY(x, z) + 3
	local cf = roblox.CFrame.lookAt(roblox.Vector3.new(x, y, z), roblox.Vector3.new(tx, y, tz))
	Combat.teleport(player, cf)
end

local function fighter(player)
	return Combat.fighter(player)
end

local function slot(player)
	local profile = Data.get(player)
	return profile.slots[profile.activeSlot]
end

local function prompt(name)
	return promptSignals[S.WorldService.prompt(name)] or S.WorldService.prompt(name).Triggered
end

local A = makePlayer(101, "Ari")
local B = makePlayer(102, "Bom")
local C = makePlayer(103, "Cho")
for _, p in { A, B, C } do
	table.insert(players, p)
	playerAdded.fire(p)
end
task.wait()

check("profiles load with a session lock and characters spawn", function()
	stepFor(0.1)
	assert(Data.get(A) and Data.get(B) and Data.get(C), "profiles")
	local store = datastores[Data.STORE_NAME]
	assert(store.data.player_101.meta.lock ~= nil, "lock")
	assert(A.Character and root(A), "character")
	assert(playersService.CharacterAutoLoads == false, "manual respawn")
	assert(A:GetAttribute("LC_HP") == Tuning.BASE_HP, "hp attribute")
	assert(A.Character:FindFirstChild("LC_Gear"), "avatar gear")
end)

check("world: castle segment, one lantern, door, shortcut, arena", function()
	local citadel = realWorkspace:FindFirstChild("Citadel")
	assert(citadel:FindFirstChild("GateLantern"), "lantern")
	assert(citadel:FindFirstChild("Step20"), "stairs")
	assert(citadel:FindFirstChild("ClockDoor"), "door")
	assert(citadel:FindFirstChild("ShortcutGate"), "shortcut gate")
	assert(citadel:FindFirstChild("FogGate"), "fog gate")
	assert(#citadel.Enemies:GetChildren() == #Layout.mobs, "mobs")
	assert(citadel.Boss:FindFirstChild("ClockworkWarden"), "boss model")
end)

check("lantern rest refills and opens the menu", function()
	place(A, 0, -10, 0, -14)
	fighter(A).flasks = 1
	local mark = Net.mark()
	prompt("lantern").fire(A)
	stepFor(0.1)
	assert(fighter(A).flasks == Tuning.FLASK_MAX, "flasks refilled")
	assert(slot(A).lanternLit, "lantern lit")
	assert(#Net.since(mark, A, "LanternMenu") == 1, "menu opened")
end)

-- 몹 하나를 플레이어 앞으로 불러온다(위치를 직접 옮김)
local function mob(id)
	for _, entry in S.EnemyService.entries() do
		if entry.mob.id == id then
			return entry
		end
	end
	error("no mob " .. id)
end

check("server-side hit detection: in range hits, out of range or behind misses", function()
	local m1 = mob("m1").mob
	place(A, m1.x, m1.z - 5, m1.x, m1.z)
	local hp0 = m1.body.hp
	Net.call(A, "Action", "light")
	stepFor(0.4)
	assert(m1.body.hp < hp0, "light attack hit the mob")
	-- 너무 멀리서
	local hp1 = m1.body.hp
	place(A, m1.x, m1.z - 20, m1.x, m1.z)
	stepFor(0.6)
	Net.call(A, "Action", "light")
	stepFor(0.5)
	assert(m1.body.hp == hp1, "out of range should miss")
	-- 등지고
	m1.x, m1.z = m1.homeX, m1.homeZ
	place(A, m1.x, m1.z - 5, m1.x, m1.z - 30)
	stepFor(0.6)
	Net.call(A, "Action", "light")
	stepFor(0.5)
	assert(m1.body.hp == hp1, "facing away should miss")
end)

check("killing a mob bursts into embers and rewards the attacker", function()
	local entry = mob("m1")
	local m1 = entry.mob
	local before = slot(A).embers
	for _ = 1, 20 do
		if m1.state == "dead" then
			break
		end
		place(A, m1.x, m1.z - 4, m1.x, m1.z)
		fighter(A).hp = fighter(A).maxHp
		fighter(A).stamina.value = 100
		Net.call(A, "Action", "light")
		stepFor(0.6)
	end
	assert(m1.state == "dead", "mob dead")
	assert(slot(A).embers > before, "embers rewarded")
	assert(entry.model:GetAttribute("LC_Targetable") == false, "hidden")
end)

check("mob telegraphs then hits; a well-timed roll dodges (i-frames)", function()
	local m2 = mob("m2").mob
	fighter(A).hp = fighter(A).maxHp
	place(A, m2.x, m2.z - 5, m2.x, m2.z)
	-- 몹이 휘두르기를 시작할 때까지
	local guard = 0
	while m2.state ~= "windup" and guard < 200 do
		place(A, m2.x, m2.z - 5, m2.x, m2.z)
		stepFor(DT)
		guard += 1
	end
	stepFor(0.05)
	assert(m2.state == "windup", "mob windup")
	local hpBefore = fighter(A).hp
	stepFor(m2.def.attack.windup + 0.5)
	assert(fighter(A).hp < hpBefore, "mob hit the player")
	-- 다음 공격은 구른다
	fighter(A).hp = fighter(A).maxHp
	guard = 0
	while m2.state ~= "windup" and guard < 300 do
		place(A, m2.x, m2.z - 5, m2.x, m2.z)
		stepFor(DT)
		guard += 1
	end
	stepFor(m2.def.attack.windup - 0.02)
	local mark = Net.mark()
	Net.call(A, "Action", "roll")
	stepFor(0.5)
	local dodged = false
	for _, args in Net.since(mark, A, "CombatFx") do
		if args[1] == "dodge" then
			dodged = true
		end
	end
	assert(dodged, "roll dodged the swing")
	assert(fighter(A).hp == fighter(A).maxHp, "no damage while rolling")
end)

check("parrying a mob staggers it and opens a critical hit", function()
	local m3 = mob("m3").mob
	fighter(A).hp = fighter(A).maxHp
	-- 휘두르기가 "시작되는" 순간을 기다린다(이미 windup 중이면 다음 것)
	local guard = 0
	local wasWindup = m3.state == "windup"
	while guard < 400 do
		place(A, m3.x, m3.z - 7, m3.x, m3.z)
		stepFor(DT)
		guard += 1
		if m3.state == "windup" and not wasWindup then
			break
		end
		wasWindup = m3.state == "windup"
	end
	assert(m3.state == "windup", "pikeman windup")
	stepFor(m3.def.attack.windup - 0.05)
	Net.call(A, "Action", "parry")
	stepFor(0.3)
	assert(m3.state == "stagger", "pikeman staggered, got " .. m3.state)
	assert(m3.body.critReady, "critical ready")
	place(A, m3.x, m3.z - 4, m3.x, m3.z)
	local mark = Net.mark()
	Net.call(A, "Action", "light")
	stepFor(0.4)
	local crit = false
	for _, args in Net.since(mark, A, "CombatFx") do
		if args[1] == "crit" then
			crit = true
		end
	end
	assert(crit, "critical riposte")
end)

check("death drops embers as a shadow, respawn at the lantern, then recover", function()
	slot(A).embers = 77
	local m2 = mob("m2").mob
	place(A, m2.x, m2.z - 5, m2.x, m2.z)
	fighter(A).hp = 1
	local guard = 0
	while A:GetAttribute("LC_State") ~= "dead" and guard < 600 do
		if Combat.isAlive(A) then
			place(A, m2.x, m2.z - 5, m2.x, m2.z)
		end
		stepFor(DT)
		guard += 1
	end
	assert(A:GetAttribute("LC_State") == "dead", "player fell asleep")
	assert(slot(A).embers == 0, "carried embers dropped")
	assert(slot(A).shadow and slot(A).shadow.amount == 77, "shadow holds embers")
	assert(slot(A).deaths == 1, "death counted")
	local loads = A.loads
	stepFor(Tuning.RESPAWN_DELAY + 0.2)
	assert(A.loads == loads + 1, "respawned")
	assert(fighter(A).hp == fighter(A).maxHp and fighter(A).flasks == Tuning.FLASK_MAX, "restored")
	local shadow = slot(A).shadow
	-- 몹을 쉬게 해서 회수 길이 안전하게
	S.EnemyService.resetAll(true)
	place(A, shadow.x + 1, shadow.z, shadow.x, shadow.z + 5)
	stepFor(0.5)
	assert(slot(A).shadow == nil, "shadow recovered")
	assert(slot(A).embers == 77, "embers back")
end)

check("the shortcut gate opens only from the inside, the clock door opens", function()
	local gate = Layout.shortcutGate
	place(A, gate.x, gate.z - 4, gate.x, gate.z)
	local mark = Net.mark()
	prompt("shortcut").fire(A)
	assert(Net.since(mark, A, "Notify")[1][1] == "err.shortcut_wrong_side", "wrong side refused")
	assert(not S.WorldService.isShortcutOpen())
	place(A, gate.x, gate.z + 4, gate.x, gate.z)
	prompt("shortcut").fire(A)
	assert(S.WorldService.isShortcutOpen(), "opened from inside")
	assert(slot(A).shortcutOpened, "recorded on the slot")
	prompt("door").fire(A)
	assert(S.WorldService.isDoorOpen(), "door open")
end)

check("invalid or spammed requests are rejected before any game logic", function()
	local before = #Net.violations
	assert(Net.call(A, "Action", "teleport") == false)
	assert(Net.call(A, "Action", "light", { damage = 9999 }) == false)
	assert(Net.call(A, "Guard", "yes") == false)
	assert(Net.call(A, "Summon", -5) == false)
	assert(#Net.violations == before + 4, "violations recorded")
	local accepted = 0
	for _ = 1, 40 do
		if Net.burst(B, "Action", "parry") then
			accepted += 1
		end
	end
	assert(accepted <= 10, "rate limited, accepted " .. accepted)
end)

check("movement check rewinds a teleport hack", function()
	place(B, 0, -6, 0, 0)
	stepFor(0.2)
	local start = root(B).CFrame.Position
	for i = 1, Tuning.MOVE_STRIKES do
		root(B).CFrame = roblox.CFrame.new(0, 3, 40 + i * 30)
		T += DT
		Combat.step(T, DT)
	end
	local now = root(B).CFrame.Position
	assert((now - start).Magnitude < 5, "rewound to the last good position, at " .. tostring(now))
end)

local function fightBoss(players, budget)
	local brain = S.BossService.brain()
	local elapsed = 0
	local lightAt = 0
	while S.BossService.fight() ~= nil and elapsed < budget do
		for i, p in players do
			if Combat.isAlive(p) and S.BossService.inFight(p) then
				local f = fighter(p)
				f.hp = f.maxHp -- 시험용: 보스 공격을 맞아도 쓰러지지 않게
				f.stamina.value = f.stamina.max
				local angle = i * 2.1
				local x = brain.x + math.sin(angle) * 5
				local z = brain.z + math.cos(angle) * 5
				place(p, x, z, brain.x, brain.z)
				if T - lightAt >= 0.36 then
					Net.call(
						p,
						"Action",
						if i == 1 and (math.floor(elapsed) % 5 == 0) then "heavy" else "light"
					)
				end
			end
		end
		if T - lightAt >= 0.36 then
			lightAt = T
		end
		stepFor(DT * 3)
		elapsed += DT * 3
	end
	return elapsed
end

check("boss fight: fog gate, telegraphs, phase 2 transition, victory, daily time attack", function()
	-- 순위 최소 시간보다 늦게 끝나도록 처음 몇 초는 지켜본다
	fighter(A).hp = fighter(A).maxHp
	slot(A).embers = 0
	local f = Layout.fogGate
	place(A, f.x, f.z - 4, f.x, f.z)
	local mark = Net.mark()
	prompt("fog").fire(A)
	assert(S.BossService.inFight(A), "entered the boss fight")
	assert(Layout.inArena(root(A).CFrame.Position.X, root(A).CFrame.Position.Z), "teleported inside")
	-- 싸우는 동안 다른 사람은 못 들어온다
	place(B, f.x, f.z - 4, f.x, f.z)
	prompt("fog").fire(B)
	assert(not S.BossService.inFight(B), "B blocked")
	-- 등불 휴식·상점은 보스전 중에 막힌다
	Net.call(A, "PromptPurchase", "cos_cloak_dawn")
	assert(Net.last(A, "Notify") == "shop.busy", "no shop in boss fight")
	-- 처음 몇 초는 보스가 패턴을 보여 주게 둔다
	local watch = 0
	while watch < 8 do
		fighter(A).hp = fighter(A).maxHp
		place(
			A,
			S.BossService.brain().x,
			S.BossService.brain().z - 6,
			S.BossService.brain().x,
			S.BossService.brain().z
		)
		stepFor(DT * 3)
		watch += DT * 3
	end
	assert(Net.countKind(A, "BossCue", "telegraph") >= 2, "boss telegraphed attacks")
	local hitFx = 0
	for _, args in Net.since(mark, A, "CombatFx") do
		if args[1] == "hit" or args[1] == "guard" or args[1] == "dodge" then
			hitFx += 1
		end
	end
	assert(hitFx >= 1, "boss attacks resolved on the player")
	fightBoss({ A }, 400)
	assert(S.BossService.fight() == nil, "fight finished")
	assert(Net.countKind(A, "BossCue", "transition") == 1, "phase 2 transition cue")
	assert(Net.countKind(A, "BossCue", "phase2") == 1, "phase 2 cue")
	assert(Net.countKind(A, "BossCue", "victory") == 1, "victory cue")
	assert(slot(A).bossCleared and slot(A).bossKills == 1, "boss cleared recorded")
	assert(slot(A).embers >= S.BossService.REWARD_EMBERS, "boss embers")
	assert(Data.get(A).cosmetics.owned["cloak:warden_cloak"], "reward cloak")
	local records = Data.get(A).records
	assert(records.bestTenths > 0, "solo time recorded")
	assert(records.bestTenths / 10 >= TimeAttack.minPlausibleSeconds(BossDefs.MAX_HP), "plausible time")
	task.wait(1.2)
	local day = TimeAttack.dayIndex(W)
	local board = datastores["LanternDaily_v1_" .. day]
	assert(board and board.data[tostring(A.UserId)] == records.bestTenths, "daily leaderboard entry")
end)

check("co-op: signs, summon up to two helpers, boss hp scales, helper death leaves the party", function()
	stepFor(S.BossService.RESET_AFTER_WIN + 0.5)
	for _, p in { A, B, C } do
		place(p, 0, -10, 0, -14)
		fighter(p).hp = fighter(p).maxHp
	end
	Net.call(B, "PlaceSign")
	Net.call(A, "PlaceSign")
	assert(#Net.last(nil, "Signs") == 2, "two signs listed")
	Net.call(C, "Summon", B.UserId)
	Net.call(C, "Summon", A.UserId)
	local members = S.PartyService.members(C)
	assert(#members == 3 and members[1] == C, "party of three")
	-- 세 번째 도우미는 안 된다
	local D = makePlayer(104, "Dan")
	table.insert(players, D)
	playerAdded.fire(D)
	task.wait()
	stepFor(0.1)
	place(D, 0, -10, 0, -14)
	Net.call(D, "PlaceSign")
	Net.call(C, "Summon", D.UserId)
	assert(Net.last(C, "Notify") == "err.party_full", "max two helpers")
	-- 다 같이 보스 방으로
	local f = Layout.fogGate
	place(B, f.x, f.z - 4, f.x, f.z)
	prompt("fog").fire(B)
	assert(
		S.BossService.inFight(A) and S.BossService.inFight(B) and S.BossService.inFight(C),
		"whole party inside"
	)
	assert(not S.BossService.inFight(D), "outsider stays out")
	local brain = S.BossService.brain()
	assert(
		brain.body.maxHp == math.floor(BossDefs.MAX_HP * (1 + 2 * Tuning.BOSS_HP_PER_HELPER) + 0.5),
		"boss hp scaled"
	)
	-- 도우미 B 가 쓰러지면 파티·보스전에서 빠진다
	fighter(B).hp = 1
	Combat.queueHit(B, { damage = 50, poise = 50, parryable = false, guardable = false }, brain.x, brain.z, T)
	stepFor(0.3)
	assert(not S.BossService.inFight(B), "B left the fight")
	assert(#S.PartyService.members(C) == 2, "B left the party")
	fightBoss({ C, A }, 500)
	assert(S.BossService.fight() == nil, "co-op fight finished")
	assert(Net.countKind(C, "BossCue", "victory") == 1, "co-op victory")
	assert(Net.last(C, "Notify") ~= "msg.daily_best", "co-op time is not ranked")
	assert(Data.get(C).records.bestTenths == 0, "no ranked record for co-op host")
end)

check(
	"purchases: single ProcessReceipt, PurchaseId dedupe, chosen cosmetic only, equip shows on the avatar",
	function()
		stepFor(S.BossService.RESET_AFTER_WIN + 0.5)
		local receipt = { PurchaseId = "R-1", PlayerId = A.UserId, ProductId = 9101 }
		local first = marketplace.ProcessReceipt(receipt)
		local again = marketplace.ProcessReceipt(receipt)
		assert(first == roblox.Enum.ProductPurchaseDecision.PurchaseGranted, "granted")
		assert(again == roblox.Enum.ProductPurchaseDecision.PurchaseGranted, "dedupe still granted")
		local count = 0
		for _, id in Data.get(A).receipts do
			if id == "R-1" then
				count += 1
			end
		end
		assert(count == 1, "PurchaseId stored once")
		assert(Data.get(A).cosmetics.owned["cloak:dawn_cloak"], "chosen cloak owned")
		-- 이미 가진 것은 결제 창을 다시 띄우지 않는다
		local prompts = #marketplace.prompts
		place(A, 0, -10, 0, -14)
		Net.call(A, "PromptPurchase", "cos_cloak_dawn")
		assert(
			#marketplace.prompts == prompts and Net.last(A, "Notify") == "shop.owned",
			"owned not re-prompted"
		)
		Net.call(A, "PromptPurchase", "cos_weapon_starlight")
		assert(#marketplace.prompts == prompts + 1, "prompt opened for a new item")
		-- 장착 → 캐릭터 망토 색
		Net.call(A, "Equip", "cloak", "dawn_cloak")
		task.wait()
		local cloak = A.Character.LC_Gear:FindFirstChild("Cloak")
		assert(cloak and cloak.Color == roblox.Color3.fromRGB(90, 140, 230), "cloak color applied")
		-- 없는 외형은 장착 안 됨
		Net.call(A, "Equip", "weapon", "moon_blade")
		assert(Net.last(A, "Notify") == "err.cosmetic_not_owned", "skin pack needed")
	end
)

check("lantern menu actions: level up, bank, slots need the pass", function()
	place(A, 0, -10, 0, -14)
	local level = slot(A).level
	Net.call(A, "LevelUp")
	assert(slot(A).level == level + 1, "level up")
	assert(fighter(A).maxHp == Tuning.BASE_HP + level * Tuning.HP_PER_LEVEL, "hp grew")
	Net.call(A, "BankEmbers")
	assert(slot(A).embers == 0 and slot(A).banked > 0, "banked")
	Net.call(A, "SelectSlot", 2)
	assert(Net.last(A, "Notify") == "err.slot_party", "no slot change while helping in co-op")
	Net.call(A, "LeaveParty")
	Net.call(A, "SelectSlot", 2)
	assert(Net.last(A, "Notify") == "err.slot_locked", "slot locked without pass")
	-- Studio 디버그 패스로 추가 슬롯을 켜면 새 등불지기(레벨 1)로 바뀐다
	realWorkspace:SetAttribute("DebugPasses", "extra_save_slots")
	Net.call(A, "SelectSlot", 2)
	assert(Data.get(A).activeSlot == 2 and slot(A).level == 1, "fresh second slot")
	assert(fighter(A).maxHp == Tuning.BASE_HP, "stats follow the slot")
	Net.call(A, "SelectSlot", 1)
	realWorkspace:SetAttribute("DebugPasses", nil)
	-- 등불에서 멀면 안 된다
	place(A, 0, 60, 0, 70)
	Net.call(A, "LevelUp")
	assert(Net.last(A, "Notify") == "err.need_lantern", "must be near the lantern")
	local snap = S.StateService.snapshot(A)
	assert(
		snap and snap.level == level + 1 and #snap.shop == #Monetization.passes + #Monetization.products,
		"snapshot"
	)
end)

check("leaving saves and releases the session lock", function()
	local store = datastores[Data.STORE_NAME]
	for _, p in table.clone(players) do
		table.remove(players, table.find(players, p))
		p.Parent = nil
		playerRemoving.fire(p)
	end
	task.wait()
	assert(store.data.player_101.meta.lock == nil, "lock released")
	assert(store.data.player_101.data.slots[1].bossCleared == true, "boss clear saved")
	assert(store.data.player_101.data.cosmetics.owned["cloak:dawn_cloak"], "purchase saved")
end)

print(("\nserver flow OK: %d checks"):format(checks))
process.exit(0)
