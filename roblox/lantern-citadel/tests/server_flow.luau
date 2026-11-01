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

local friendships = {}
local function befriend(a, b)
	friendships[a .. ":" .. b] = true
	friendships[b .. ":" .. a] = true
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
		IsFriendsWith = function(self, otherId)
			return friendships[self.UserId .. ":" .. otherId] == true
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

-- AnalyticsService 기록(분석 이벤트 검사용)
local analyticsLog = {}
local function analyticsMethod(name)
	return function(_self, player, ...)
		table.insert(analyticsLog, { name = name, userId = player and player.UserId, args = table.pack(...) })
	end
end
local analyticsStub = {
	LogOnboardingFunnelStepEvent = analyticsMethod("onboarding"),
	LogProgressionStartEvent = analyticsMethod("progression_start"),
	LogProgressionCompleteEvent = analyticsMethod("progression_complete"),
	LogProgressionFailEvent = analyticsMethod("progression_fail"),
	LogEconomyEvent = analyticsMethod("economy"),
	LogCustomEvent = analyticsMethod("custom"),
}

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
	AnalyticsService = analyticsStub,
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
	"DuelService",
	"AvatarService",
	"LeaderboardService",
	"RetentionService",
	"TelemetryService",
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
		S.DuelService.step(T, DT)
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
local D -- 협동 검사에서 들어오는 네 번째 플레이어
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

check("world: castle segment, three lanterns, cloister, door, shortcut, duel ring, arena", function()
	local citadel = realWorkspace:FindFirstChild("Citadel")
	assert(citadel:FindFirstChild("GateLantern"), "lantern")
	assert(
		citadel:FindFirstChild("CloisterLantern") and citadel:FindFirstChild("AnteLantern"),
		"new lanterns"
	)
	assert(citadel:FindFirstChild("CloisterFloor") and citadel:FindFirstChild("GardenDais"), "cloister zone")
	assert(citadel:FindFirstChild("DuelRing"), "duel ring")
	assert(citadel:FindFirstChild("Step20"), "stairs")
	assert(citadel:FindFirstChild("ClockDoor"), "door")
	assert(citadel:FindFirstChild("ShortcutGate"), "shortcut gate")
	assert(citadel:FindFirstChild("FogGate"), "fog gate")
	assert(#citadel.Enemies:GetChildren() == #Layout.mobs, "mobs")
	assert(citadel.Boss:FindFirstChild("ClockworkWarden"), "boss model")
end)

check("world decor and lighting: primitive parts only, no collisions, atmosphere set (phase 9)", function()
	local Decor = virtualRequire(Shared.Game.Decor)
	local decor = realWorkspace.Citadel:FindFirstChild("Decor")
	assert(decor, "decor folder")
	local parts = decor:GetChildren()
	assert(#parts == #Decor.list(), "every decor piece built")
	for _, part in parts do
		assert(part.ClassName == "Part" or part.ClassName == "WedgePart", "primitive: " .. part.ClassName)
		assert(not part.CanCollide and not part.CanQuery and not part.CanTouch, "decor never blocks or hits")
		local material = tostring(part.Material)
		assert(material:find("SmoothPlastic") or material:find("Neon"), "material " .. material)
	end
	for _, d in realWorkspace.Citadel:GetDescendants() do
		if d:IsA("BasePart") then
			assert(tostring(d.TopSurface):find("Smooth"), "smooth surfaces only: " .. d:GetFullName())
		end
	end
end)

check("lantern rest refills and opens the menu", function()
	place(A, 0, -10, 0, -14)
	fighter(A).flasks = 1
	local mark = Net.mark()
	prompt("lantern").fire(A)
	stepFor(0.1)
	assert(fighter(A).flasks == Tuning.FLASK_MAX, "flasks refilled")
	assert(slot(A).litLanterns.gate_lantern, "lantern lit")
	assert(slot(A).lastLantern == "gate_lantern", "last lantern saved")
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
	-- 앞 검사에서 같이 맞아 쓰러졌을 수 있으니 m2 만 되살린다(m1 은 쓰러진 채로)
	local m2 = mob("m2").mob
	virtualRequire(Shared.Enemies.MobBrain).reset(m2, T, true)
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
	assert(m2.state == "windup", "mob windup, got " .. m2.state .. " guard " .. guard .. " hp " .. m2.body.hp)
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
	-- 앞 검사에서 쫓아오던 m2 는 제자리로(감지 거리 밖에서 m3 와만 싸운다)
	virtualRequire(Shared.Enemies.MobBrain).reset(mob("m2").mob, T, true)
	local m3 = mob("m3").mob
	fighter(A).hp = fighter(A).maxHp
	-- 휘두르기가 "시작되는" 순간을 기다린다(이미 windup 중이면 다음 것)
	local guard = 0
	local wasWindup = m3.state == "windup"
	-- m3 의 북쪽에서 싸운다(m2 의 감지 거리 밖)
	while guard < 400 do
		place(A, m3.x, m3.z + 7, m3.x, m3.z)
		stepFor(DT)
		guard += 1
		if m3.state == "windup" and not wasWindup then
			break
		end
		wasWindup = m3.state == "windup"
	end
	assert(m3.state == "windup", "pikeman windup")
	stepFor(m3.def.attack.windup - 0.05)
	local parryMark = Net.mark()
	local before = fighter(A).state
		.. "/"
		.. math.floor(fighter(A).stamina.value)
		.. "/"
		.. math.floor(fighter(A).hp)
	Net.call(A, "Action", "parry")
	before ..= " -> " .. fighter(A).state
	stepFor(0.3)
	local seen = {}
	for _, args in Net.since(parryMark, A, "CombatFx") do
		table.insert(seen, tostring(args[1]))
	end
	assert(
		m3.state == "stagger",
		"pikeman staggered, got " .. m3.state .. " fx " .. table.concat(seen, ",") .. " A " .. before
	)
	assert(m3.body.critReady, "critical ready")
	place(A, m3.x, m3.z + 4, m3.x, m3.z)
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
	Combat.restore(A) -- 잠든 동안 다른 곳(결투 끝 등)에서 되살리려 해도 안 된다
	assert(not Combat.isAlive(A), "no revive while waiting to respawn")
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

check(
	"lantern cheer: naps in the same place add potions and a bit of HP, a new lantern ends it (phase 4)",
	function()
		local Curves = virtualRequire(Shared.Game.Config.Curves)
		local m2 = mob("m2").mob
		local base = fighter(A).maxHp
		local mark = Net.mark()
		-- 위 검사에서 이미 이 구역에서 한 번 잠들었다 → 응원 시작까지 더 잠든다
		for _ = 1, Curves.CHEER.start - 1 do
			place(A, m2.x, m2.z - 5, m2.x, m2.z)
			Combat.onDeath(A)
			stepFor(Tuning.RESPAWN_DELAY + 0.2)
		end
		assert(Combat.cheerLevel(A) == 1, "cheer level 1, got " .. Combat.cheerLevel(A))
		assert(fighter(A).maxFlasks == Tuning.FLASK_MAX + Curves.CHEER.flasksPerLevel, "one more potion")
		assert(fighter(A).maxHp > base, "a bit more HP")
		local cheered = false
		for _, args in Net.since(mark, A, "Notify") do
			if args[1] == "msg.cheer" then
				cheered = true
			end
		end
		assert(cheered, "the player is told about the cheer")
		-- 결투 능력치는 응원과 상관없다(공정성)
		Combat.cheerProgress(A)
		assert(Combat.cheerLevel(A) == 0, "progress ends the cheer")
		S.EnemyService.resetAll(true)
		place(A, Layout.respawn.x, Layout.respawn.z, 0, 0)
		stepFor(0.2)
	end
)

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
	D = makePlayer(104, "Dan")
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

local function leaveGame(p)
	table.remove(players, table.find(players, p))
	p.Parent = nil
	playerRemoving.fire(p)
	task.wait()
end

local function joinGame(userId, name)
	local p = makePlayer(userId, name)
	table.insert(players, p)
	playerAdded.fire(p)
	task.wait()
	stepFor(0.1)
	return p
end

local function cuesSince(mark, player, kind)
	local list = {}
	for _, args in Net.since(mark, player, "BossCue") do
		if args[1].kind == kind then
			table.insert(list, args[1])
		end
	end
	return list
end

check("boss state sync: a wiped party gets an end signal and the fight HUD clears", function()
	stepFor(S.BossService.RESET_AFTER_WIN + 0.5)
	fighter(B).hp = fighter(B).maxHp
	local f = Layout.fogGate
	place(B, f.x, f.z - 4, f.x, f.z)
	local mark = Net.mark()
	prompt("fog").fire(B)
	assert(S.BossService.inFight(B), "B entered")
	local start = cuesSince(mark, B, "start")[1]
	assert(start and start.fightId, "start cue carries a fight id")
	local brain = S.BossService.brain()
	fighter(B).hp = 1
	Combat.queueHit(B, { damage = 50, poise = 50, parryable = false, guardable = false }, brain.x, brain.z, T)
	stepFor(0.5)
	assert(S.BossService.fight() == nil, "boss reset after the wipe")
	local ended = cuesSince(mark, B, "end")
	assert(
		#ended == 1 and ended[1].fightId == start.fightId and ended[1].won == false,
		"end cue for this fight"
	)
	local sync = cuesSince(mark, B, "sync")
	assert(#sync >= 1 and sync[#sync].inFight == false, "sync says not in the fight")
	assert(S.StateService.snapshot(B).inFight == false, "snapshot not in fight")
	assert(
		S.WorldService.folder("Boss").ClockworkWarden:GetAttribute("LC_FightId") == "",
		"model fight id cleared"
	)
	stepFor(Tuning.RESPAWN_DELAY + 0.3)
	assert(Combat.isAlive(B), "B woke up again")
end)

check("reconnect: wake at the last lantern; a failed leave save does not lock a quick rejoin", function()
	local store = datastores[Data.STORE_NAME]
	local spot = Layout.lanterns[#Layout.lanterns]
	slot(A).litLanterns[spot.id] = true
	slot(A).lastLantern = spot.id
	assert(Data.save(A), "saved before leaving")
	place(A, 0, 60, 0, 70)
	store:failNext(5) -- 퇴장 저장 5번 모두 실패 → 락이 남는다
	leaveGame(A)
	assert(store.data.player_101.meta.lock ~= nil, "orphan lock left behind")
	A = joinGame(101, "Ari")
	assert(Data.get(A), "same-server rejoin loaded without waiting for the lock timeout")
	assert(A.kicked == nil, "not kicked")
	local pos = root(A).CFrame.Position
	local point = Layout.respawnFor(spot.id)
	assert(math.abs(pos.X - point.x) < 0.5 and math.abs(pos.Z - point.z) < 0.5, "woke at the last lantern")
	assert(slot(A).bossCleared, "progress kept")
	-- 쓰러져도 같은 등불에서 깨어난다
	fighter(A).hp = 1
	Combat.queueHit(A, { damage = 50, poise = 50, parryable = false, guardable = false }, pos.X, pos.Z + 2, T)
	stepFor(0.3)
	stepFor(Tuning.RESPAWN_DELAY + 0.3)
	local again = root(A).CFrame.Position
	assert(
		math.abs(again.X - point.x) < 0.5 and math.abs(again.Z - point.z) < 0.5,
		"respawned at the last lantern"
	)
	S.EnemyService.resetAll(true)
	slot(A).shadow = nil
end)

check("duel: off by default, new players protected, consent + ring only, nobody loses embers", function()
	local ring = Layout.duelRing
	local function stand()
		place(A, ring.x - 2, ring.z, ring.x + 2, ring.z)
		place(C, ring.x + 2, ring.z, ring.x - 2, ring.z)
	end
	for _, p in { A, C } do
		fighter(p).hp = fighter(p).maxHp
		fighter(p).stamina.value = fighter(p).stamina.max
	end
	stand()
	stepFor(0.3)
	-- 동의 없이는 맞지 않는다
	local hp0 = fighter(C).hp
	Net.call(A, "Action", "light")
	stepFor(0.6)
	assert(fighter(C).hp == hp0, "no damage without a duel")
	-- 신규 유저 보호: 플레이 시간이 모자라면 켤 수 없다
	Net.call(A, "SetPvp", true)
	assert(Net.last(A, "Notify") == "err.pvp_new_player", "new player cannot enable pvp")
	assert(Data.get(A).pvp.enabled == false, "still off")
	W += Tuning.PVP_MIN_PLAY_SECONDS + 60
	Net.call(D, "SetPvp", true)
	assert(Net.last(D, "Notify") == "err.pvp_need_boss", "needs a boss clear first")
	Net.call(A, "SetPvp", true)
	Net.call(C, "SetPvp", true)
	assert(Data.get(A).pvp.enabled and Data.get(C).pvp.enabled, "both opted in")
	-- 결투장 밖의 상대에게는 신청할 수 없다
	place(C, 0, -8, 0, 0)
	Net.call(A, "DuelRequest", C.UserId)
	assert(Net.last(A, "Notify") == "err.duel_target_unavailable", "target outside the ring")
	stand()
	Net.call(A, "DuelRequest", C.UserId)
	local request = Net.last(C, "Duel")
	assert(request and request.kind == "request" and request.from == A.UserId, "request card")
	Net.call(C, "DuelRespond", A.UserId, true)
	assert(Net.last(A, "Duel").kind == "countdown", "countdown")
	local Fighter = virtualRequire(Shared.Combat.Fighter)
	local duelHp = Fighter.statsForLevel(Tuning.PVP_DUEL_LEVEL).maxHp
	assert(fighter(A).maxHp == duelHp and fighter(C).maxHp == duelHp, "duel stats are equal")
	-- 카운트다운 중에는 아직 안 맞는다
	Net.call(A, "Action", "light")
	stepFor(0.6)
	assert(fighter(C).hp == duelHp, "no hits during the countdown")
	stand()
	stepFor(Tuning.PVP_COUNTDOWN)
	assert(Net.last(C, "Duel").kind == "fight", "fight started")
	stand()
	fighter(A).stamina.value = fighter(A).stamina.max
	Net.call(A, "Action", "light")
	stepFor(0.6)
	local expected = duelHp - math.floor(12 * Tuning.PVP_DAMAGE_SCALE + 0.5)
	assert(fighter(C).hp == expected, "scaled duel damage, got " .. tostring(fighter(C).hp))
	-- 진 쪽은 쓰러지지 않고 아무것도 잃지 않는다
	slot(C).embers = 50
	fighter(C).hp = 1
	stand()
	fighter(A).stamina.value = fighter(A).stamina.max
	Net.call(A, "Action", "light")
	stepFor(0.6)
	assert(C:GetAttribute("LC_State") ~= "dead", "loser did not fall asleep")
	assert(slot(C).embers == 50 and slot(C).shadow == nil, "no embers dropped")
	assert(Data.get(C).pvp.losses == 1 and Data.get(A).pvp.wins == 1, "result recorded")
	assert(fighter(C).hp == fighter(C).maxHp and fighter(C).maxHp ~= duelHp, "back to own stats, full hp")
	local ending = Net.last(C, "Duel")
	assert(ending.kind == "end" and ending.result == "lose", "end card")
	-- 결투가 끝나면 다시 서로 맞지 않는다
	stand()
	stepFor(0.3)
	local hp1 = fighter(C).hp
	Net.call(A, "Action", "light")
	stepFor(0.6)
	assert(fighter(C).hp == hp1, "no damage after the duel")
	-- 결투 중에는 보스전에 끌려가지 않는다(카운트다운 중 신청 → 장막)
	stand()
	Net.call(C, "DuelRequest", A.UserId)
	Net.call(A, "DuelRespond", C.UserId, true)
	assert(S.DuelService.inDuel(A), "second duel started")
	local fog = Layout.fogGate
	place(A, fog.x, fog.z - 4, fog.x, fog.z)
	prompt("fog").fire(A)
	assert(
		not S.BossService.inFight(A) and Net.last(A, "Notify") == "err.boss_duel",
		"no boss fight while dueling"
	)
	stepFor(Tuning.PVP_OUTSIDE_FORFEIT + 0.2) -- 결투장 밖 → 기권
	assert(not S.DuelService.inDuel(A), "forfeited by leaving the ring")
	assert(Data.get(A).pvp.losses == 1 and Data.get(C).pvp.wins == 1, "forfeit recorded")
	stand()
	stepFor(0.3)
	hp1 = fighter(C).hp
	-- 결투가 끝나기 직전에 예약된 결투 피해가 늦게 도착해도 버린다(쓰러져 불씨를 잃지 않음)
	slot(C).embers = 40
	Combat.queueHit(
		C,
		{ damage = 9999, poise = 0, parryable = false, guardable = false },
		ring.x,
		ring.z,
		T,
		nil,
		"duel"
	)
	stepFor(0.3)
	assert(Combat.isAlive(C) and fighter(C).hp == hp1, "late duel hit ignored")
	assert(slot(C).embers == 40 and slot(C).shadow == nil, "no ember drop from a late duel hit")
end)

check("cloister: new lantern, repeating mid-boss with HUD cues, first-clear bonus only once", function()
	local spot = Layout.lanternById.cloister_lantern
	Data.get(A).tutorial.done = true -- 튜토리얼 보상이 섞이지 않게(튜토리얼은 아래 검사에서 따로 본다)
	assert(realWorkspace.Citadel:FindFirstChild("CloisterLantern"), "cloister lantern model")
	assert(realWorkspace.Citadel:FindFirstChild("AnteLantern"), "antechamber lantern model")
	place(A, spot.x, spot.z + 4, spot.x, spot.z)
	fighter(A).lastHurtAt = -math.huge
	prompt("lantern:cloister_lantern").fire(A)
	assert(slot(A).lastLantern == "cloister_lantern" and slot(A).litLanterns.cloister_lantern, "rested here")
	local entry = mob("mb1")
	local knight = entry.mob
	assert(entry.model:GetAttribute("LC_MiniBoss") == true, "mini boss attribute")
	local function kill()
		local mark = Net.mark()
		local budget = 0
		while knight.state ~= "dead" and budget < 90 do
			local f = fighter(A)
			f.hp = f.maxHp
			f.stamina.value = f.stamina.max
			place(A, knight.x, knight.z + 4, knight.x, knight.z)
			Net.call(A, "Action", "light")
			stepFor(0.4)
			budget += 0.4
		end
		assert(knight.state == "dead", "knight defeated")
		return mark
	end
	local before = slot(A).embers + slot(A).banked
	local mark = kill()
	local telegraphs = 0
	for _, args in Net.since(mark, A, "BossCue") do
		if args[1].kind == "telegraph" and args[1].mini then
			telegraphs += 1
		end
	end
	assert(telegraphs >= 1, "mid-boss telegraph shown on the HUD")
	assert(slot(A).midbossCleared and slot(A).midbossKills == 1, "first clear recorded")
	assert(Data.get(A).cosmetics.owned["lantern:wind_flame"], "reward flame")
	local MobDefs = virtualRequire(Shared.Enemies.MobDefs)
	local def = MobDefs.byKey.weathervane_knight
	assert(slot(A).embers + slot(A).banked - before == def.embers + def.firstClearEmbers, "first clear bonus")
	-- 쉬면 다시 나타나고, 두 번째부터는 보너스가 없다
	place(A, spot.x, spot.z + 4, spot.x, spot.z)
	fighter(A).lastHurtAt = -math.huge
	stepFor(0.2)
	prompt("lantern:cloister_lantern").fire(A)
	stepFor(0.1)
	assert(knight.state ~= "dead" and knight.body.hp == def.hp, "knight is back after a rest")
	local before2 = slot(A).embers + slot(A).banked
	kill()
	assert(slot(A).midbossKills == 2, "second kill counted")
	assert(slot(A).embers + slot(A).banked - before2 == def.embers, "no bonus the second time")
	assert(Net.last(A, "Notify") == "msg.midboss_clear", "repeat clear message")
end)

local function onboardingSteps(userId)
	local steps = {}
	for _, entry in analyticsLog do
		if entry.name == "onboarding" and entry.userId == userId then
			table.insert(steps, entry.args[1])
		end
	end
	return steps
end

local function economy(userId, sku)
	local n = 0
	for _, entry in analyticsLog do
		if entry.name == "economy" and entry.userId == userId and entry.args[6] == sku then
			n += 1
		end
	end
	return n
end

check(
	"first session: daily stamp once a day, tutorial in 3 steps, next goal, analytics funnel in order",
	function()
		local E = joinGame(105, "Eun")
		assert(Net.last(E, "Notify") == "msg.daily_claimed", "daily stamp on first join")
		assert(Data.get(E).daily.stamps == 1 and slot(E).embers == 30, "first stamp: 30 embers")
		assert(economy(105, "DailyReward") == 1, "daily reward logged as an economy source")
		-- 같은 날 다시 들어와도 한 번만
		leaveGame(E)
		E = joinGame(105, "Eun")
		assert(Data.get(E).daily.stamps == 1, "no second stamp on the same day")
		-- 다음 날
		W += 86400
		leaveGame(E)
		E = joinGame(105, "Eun")
		assert(Data.get(E).daily.stamps == 2 and slot(E).embers == 70, "second day stamp: +40")
		-- 튜토리얼 1: 등불
		local snap = S.StateService.snapshot(E)
		assert(snap.tutorial.key == "tutorial.light", "step 1 shown")
		local gate = Layout.lanternById.gate_lantern
		place(E, gate.x, gate.z + 4, gate.x, gate.z)
		prompt("lantern").fire(E)
		assert(Data.get(E).tutorial.step == 2, "step 1 done by resting")
		-- 튜토리얼 2: 약공격 3 + 구르기 1 (서버가 받아 준 행동만 센다)
		for _ = 1, Tuning.TUTORIAL_LIGHTS do
			fighter(E).stamina.value = fighter(E).stamina.max
			Net.call(E, "Action", "light")
			stepFor(0.9)
		end
		assert(Data.get(E).tutorial.step == 2, "still needs a roll")
		Net.call(E, "Action", "roll")
		stepFor(0.7)
		assert(Data.get(E).tutorial.step == 3, "step 2 done")
		-- 튜토리얼 3: 적 하나
		S.EnemyService.resetAll(true)
		local m1 = mob("m1").mob
		local before = slot(E).embers
		for _ = 1, 40 do
			if m1.state == "dead" then
				break
			end
			place(E, m1.x, m1.z - 4, m1.x, m1.z)
			fighter(E).hp = fighter(E).maxHp
			fighter(E).stamina.value = fighter(E).stamina.max
			Net.call(E, "Action", "light")
			stepFor(0.6)
		end
		assert(m1.state == "dead", "tutorial mob down")
		local t = Data.get(E).tutorial
		assert(t.done and t.step == 4, "tutorial done")
		local MobDefs = virtualRequire(Shared.Enemies.MobDefs)
		assert(
			slot(E).embers - before == MobDefs.byKey.straw_soldier.embers + Tuning.TUTORIAL_REWARD,
			"tutorial reward"
		)
		snap = S.StateService.snapshot(E)
		assert(snap.tutorial.done and snap.goal == "goal.cloister", "next goal: the cloister")
		-- 온보딩 퍼널: 1 접속 → 2 첫 등불 → 3 공격·구르기 → 4 튜토리얼 끝, 한 번씩 순서대로(재접속해도 1번은 한 번)
		local steps = onboardingSteps(105)
		assert(#steps == 4, "four funnel steps, got " .. #steps)
		for i = 1, 4 do
			assert(steps[i] == i, "funnel order")
		end
		assert(economy(105, "TutorialReward") == 1, "tutorial reward logged")
		leaveGame(E)
	end
)

check(
	"daily quests: server-counted progress, claim once via a validated remote; welcome back after days away (phase 5)",
	function()
		local Bus = virtualRequire(Server.Bus)
		local F = joinGame(107, "Fa")
		Data.get(F).tutorial = { step = 4, done = true, lights = 0, rolls = 0 }
		S.RetentionService.ensureQuests(F)
		local quests = Data.get(F).quests
		assert(#quests.list == 3, "three quests today")
		quests.list = {
			{ key = "kill_5", progress = 0, claimed = false },
			{ key = "parry_5", progress = 0, claimed = false },
			{ key = "boss_try", progress = 0, claimed = false },
		}
		Net.call(F, "ClaimQuest", 1)
		assert(Net.last(F, "Notify") == "err.quest_not_done", "not done yet")
		for _ = 1, 5 do
			Bus.mobKilled:fire(F, "straw_soldier")
		end
		task.wait()
		assert(quests.list[1].progress == 5, "kills counted by the server")
		local before = slot(F).embers
		Net.call(F, "ClaimQuest", 1)
		assert(slot(F).embers - before == 40, "quest reward")
		stepFor(1)
		Net.call(F, "ClaimQuest", 1)
		assert(Net.last(F, "Notify") == "err.quest_claimed", "only once")
		local violations = #Net.violations
		Net.call(F, "ClaimQuest", 7)
		Net.call(F, "ClaimQuest", "1")
		assert(#Net.violations == violations + 2, "bad indexes are rejected by the remote guard")
		local snap = S.StateService.snapshot(F)
		assert(#snap.quests == 3 and snap.quests[1].claimed, "snapshot shows the board")
		assert(snap.welcome == nil, "no welcome for someone who played today")
		-- 4일 뒤 다시 오면 복귀 안내 + 선물(한 번)
		leaveGame(F)
		W += 86400 * 4
		F = joinGame(107, "Fa")
		task.wait()
		local first = nil
		for _, args in Net.since(0, F, "StateSync") do
			if args[1].welcome then
				first = args[1]
			end
		end
		assert(first and first.welcome.daysAway == 4 and first.welcome.gift == 50, "welcome back window")
		assert(S.StateService.snapshot(F).welcome == nil, "shown once")
		assert(Data.get(F).quests.day > quests.day, "a new day brings new quests")
		leaveGame(F)
	end
)

check(
	"premium look for Premium members, switched-off candidates and the ember wish are refused (phase 6)",
	function()
		local G = makePlayer(108, "Gu")
		G.MembershipType = { Name = "Premium" }
		table.insert(players, G)
		playerAdded.fire(G)
		task.wait()
		assert(S.MonetizationService.passesFor(G).premium == true, "premium recognised")
		local snap = S.StateService.snapshot(G)
		local premiumLook = nil
		for _, item in snap.cosmetics do
			if item.key == "premium_aurora_cloak" then
				premiumLook = item
			end
		end
		assert(premiumLook and premiumLook.owned, "member-only cloak unlocked")
		Net.call(G, "Equip", "cloak", "premium_aurora_cloak")
		assert(
			Data.get(G).cosmetics.cloak == "premium_aurora_cloak"
				or Net.last(G, "Notify") == "err.need_lantern",
			"equip goes through the normal checks"
		)
		assert(S.MonetizationService.passesFor(A).premium ~= true, "others do not get it")
		local violations = #Net.violations
		Net.call(G, "PromptPurchase", "outfit_presets")
		assert(#Net.violations == violations + 1, "a switched-off candidate is not even a valid purchase key")
		stepFor(1)
		Net.call(G, "EmberWish")
		assert(Net.last(G, "Notify") == "err.wish_off", "the wish is off by default")
		leaveGame(G)
	end
)

check("friend bonus: friends in the same server both get a cosmetic once, nothing else", function()
	befriend(106, 107)
	local F = joinGame(106, "Fia")
	local embersF = slot(F).embers
	local G = joinGame(107, "Gyu")
	for _, p in { F, G } do
		assert(Data.get(p).friendBonus, "bonus flag")
		assert(Data.get(p).cosmetics.owned["cloak:friendship_cloak"], "friendship cloak")
	end
	assert(slot(F).embers == embersF, "no embers from the friend bonus")
	local notices = Net.count(F, "Notify", "msg.friend_bonus")
	leaveGame(G)
	G = joinGame(107, "Gyu")
	assert(Net.count(F, "Notify", "msg.friend_bonus") == notices, "only once")
	-- 친구가 아니면 없음
	local H = joinGame(108, "Han")
	assert(not Data.get(H).friendBonus, "strangers get nothing")
	for _, p in { F, G, H } do
		leaveGame(p)
	end
end)

check("analytics: boss attempts and level-ups are logged, failures never break the game", function()
	local starts, levels = 0, 0
	for _, entry in analyticsLog do
		if entry.name == "progression_start" then
			starts += 1
		elseif
			entry.name == "economy"
			and type(entry.args[6]) == "string"
			and entry.args[6]:match("^LevelUp")
		then
			levels += 1
		end
	end
	assert(starts >= 3, "boss fight starts logged")
	assert(levels >= 1, "level-up sink logged")
	local Analytics = virtualRequire(Server.Engine.Analytics)
	local broken = Analytics.new({
		service = setmetatable({}, {
			__index = function()
				return function()
					error("analytics down")
				end
			end,
		}),
		now = function()
			return T
		end,
	})
	assert(Analytics.custom(broken, A, "X", 1) == false, "failure swallowed")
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
