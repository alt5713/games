-- 순수 계산 모듈 검사(Roblox API 없음): 코스·물리·꾸밈·테마·저장 로직
local process = require("@lune/process")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Physics = require("../src/shared/Physics")
local Course = require("../src/shared/Course")
local Decor = require("../src/shared/Decor")

local failures, passes = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passes += 1
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail then (" — " .. detail) else ""))
	end
end
local function info(text: string)
	print("  info " .. text)
end

local data = Course.build()

print("Physics")
do
	check("최대 점프 높이 ≈ 7.7 (점프력 55, 중력 196.2)", math.abs(Physics.maxHeight(55) - 7.709) < 0.01)
	check("같은 높이 최대 거리 ≈ 10.1 (속도 18)", math.abs(Physics.reach(18, 55, 0) - 10.09) < 0.02)
	check("너무 높으면 닿을 수 없음", Physics.airTime(55, 8) == nil and Physics.tightness(1, 8) == math.huge)
	check("아래로 뛰면 더 멀리", Physics.reach(18, 55, -5) > Physics.reach(18, 55, 0))
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local props = project.tree.StarterPlayer["$properties"]
	check(
		"프로젝트 이동 속도·점프력이 Physics 값과 같음",
		props.CharacterWalkSpeed == Physics.WALK_SPEED
			and props.CharacterJumpPower == Physics.JUMP_POWER
			and props.CharacterUseJumpPower == true
	)
end

print("Course 구조")
do
	check("3구역 × 8스테이지 = 24", Course.STAGE_COUNT == 24 and #data.stages == 24 and #Course.ZONES == 3)
	local names = {}
	local dup = false
	for _, z in Course.ZONES do
		if names[z.name] then
			dup = true
		end
		names[z.name] = true
	end
	check("구역 이름 서로 다름", not dup)
	local missing = {}
	for i = 0, 24 do
		if data.checkpoints[i] == nil then
			table.insert(missing, tostring(i))
		end
	end
	check("체크포인트 0~24 모두 존재", #missing == 0, table.concat(missing, ","))

	-- 체크포인트 순서: 길(path) 안에서 1..24 순서, 스테이지마다 마지막이 그 체크포인트, 갈수록 높아짐
	local seen = {}
	for _, p in data.path do
		if p.kind == "checkpoint" then
			table.insert(seen, p.index)
		end
	end
	local ordered = #seen == 24
	for i, index in seen do
		if index ~= i or data.checkpoints[i].stage ~= i then
			ordered = false
		end
	end
	check("체크포인트 번호 1..24 가 코스 순서대로", ordered, table.concat(seen, ","))
	check("마지막 조각이 체크포인트 24(도착)", data.path[#data.path] == data.checkpoints[24])
	local rising = true
	for i = 1, 24 do
		if data.checkpoints[i].top <= data.checkpoints[i - 1].top then
			rising = false
		end
	end
	check("체크포인트가 갈수록 높아짐", rising)
	local gatesOk = true
	for i = 1, 24 do
		if data.checkpoints[i].gate ~= (i % 8 == 0) then
			gatesOk = false
		end
	end
	check("구역 끝(8·16·24)은 큰 체크포인트", gatesOk)
	local linked = true
	for i = 2, #data.path do
		local l = data.links[i - 1]
		if l == nil or l.from ~= data.path[i - 1] or l.to ~= data.path[i] then
			linked = false
		end
	end
	check("이음(link)이 길 순서와 하나씩 맞음", linked and #data.links == #data.path - 1)
end

print("점프 물리: 모든 칸에 닿을 수 있음(여유 20% 이상)")
do
	local bad = {}
	local zoneMax = { 0, 0, 0 }
	local jumps = 0
	for _, l in data.links do
		if l.kind ~= "climb" then
			jumps += 1
			if l.tightness > Physics.LIMIT + 1e-9 then
				table.insert(
					bad,
					string.format("s%d %d→%d 간격 %.1f 높이 %.1f 빠듯함 %.2f", l.stage, l.from.id, l.to.id, l.gap, l.rise, l.tightness)
				)
			end
			local z = Course.zoneOf(l.stage)
			zoneMax[z] = math.max(zoneMax[z], l.tightness)
		end
	end
	check(string.format("점프 %d개 모두 빠듯함 ≤ %.3f", jumps, Physics.LIMIT), #bad == 0, table.concat(bad, "; "))
	info(string.format("구역별 가장 빠듯한 점프: %.2f / %.2f / %.2f", zoneMax[1], zoneMax[2], zoneMax[3]))
	check("1구역은 넉넉함(가장 빠듯해도 ≤ 0.6)", zoneMax[1] <= 0.6)
	check("2구역 ≤ 0.75", zoneMax[2] <= 0.75)
	check("구역마다 더 빠듯해짐(1 < 2 ≤ 3)", zoneMax[1] < zoneMax[2] and zoneMax[2] <= zoneMax[3])

	-- 패드·컨베이어 보정이 실제로 쓰였는지(패드 없으면 못 가는 칸이 있어야 의미가 있다)
	local padNeeded = 0
	for _, l in data.links do
		if l.from.boost and Physics.tightness(l.gap, l.rise) > Physics.LIMIT then
			padNeeded += 1
		end
	end
	check("패드가 있어야 건너는 칸이 있음(패드가 장식이 아님)", padNeeded >= 3, tostring(padNeeded))

	-- 사다리: 아래 발판에서 바로 잡고, 꼭대기가 위 발판 윗면 높이
	local trussBad = {}
	local climbs = 0
	for _, l in data.links do
		if l.kind == "climb" then
			climbs += 1
			local t = l.truss
			local bottom = t.top - t.thick
			local g1 = Course.edgeGap(l.from, l.from.x, l.from.z, t, t.x, t.z)
			local g2 = Course.edgeGap(t, t.x, t.z, l.to, l.to.x, l.to.z)
			if bottom > l.from.top or math.abs(t.top - l.to.top) > 0.01 or g1 > 0.01 or g2 > 0.01 or t.thick % 2 ~= 0 then
				table.insert(trussBad, tostring(t.id))
			end
		end
	end
	check("사다리 " .. climbs .. "개: 아래에서 잡고 위 발판에 바로 닿음(높이 짝수)", climbs >= 2 and #trussBad == 0, table.concat(trussBad, ","))
end

print("장애물")
do
	local types = {}
	for _, p in data.pieces do
		local t = Course.obstacleType(p)
		if t then
			types[t] = (types[t] or 0) + 1
		end
	end
	local list = {}
	for t, n in types do
		table.insert(list, t .. "×" .. n)
	end
	table.sort(list)
	info("장애물 종류: " .. table.concat(list, ", "))
	check("장애물 종류 8가지 이상", #list >= 8, tostring(#list))
	local required = { "moving", "fading", "spinner", "lava", "jumppad", "speedpad", "conveyor", "beam", "wedge", "truss" }
	local miss = {}
	for _, t in required do
		if types[t] == nil then
			table.insert(miss, t)
		end
	end
	check("요청한 10종 모두 있음", #miss == 0, table.concat(miss, ","))

	-- 발판 모양 섞기
	local shapes = {}
	for _, p in data.pieces do
		if p.kind == "land" then
			shapes[p.shape] = true
		end
	end
	check("발판 모양 네모·원기둥·빔·쐐기", shapes.box and shapes.cyl and shapes.beam and shapes.wedge or false)

	-- 스테이지마다 새 기능 1개, 서로 다름, 그 장애물이 실제로 있음
	local features, featureBad = {}, {}
	for i, s in data.stages do
		if features[s.feature] then
			table.insert(featureBad, i .. " 중복 " .. s.feature)
		end
		features[s.feature] = true
		local need = Course.featureType(s.feature)
		if need and not table.find(s.obstacles, need) then
			table.insert(featureBad, i .. " " .. s.feature .. " 없음")
		end
		if need == nil and #s.obstacles < 3 then
			table.insert(featureBad, i .. " 마무리 스테이지는 장애물 3종 이상")
		end
	end
	check("스테이지마다 서로 다른 새 장애물·변형", #featureBad == 0, table.concat(featureBad, "; "))

	-- 아이도 즐길 수 있는 선
	local soft = {}
	for _, p in data.pieces do
		if p.fade and (p.fade.on < 2.4 or p.fade.period - p.fade.on - p.fade.warn > p.fade.on) then
			table.insert(soft, "깜빡 " .. p.id)
		end
		if p.belt and p.belt.speed > Physics.WALK_SPEED * 0.45 then
			table.insert(soft, "컨베이어 " .. p.id)
		end
		if p.behavior == "spin" then
			local owner = data.pieces[p.owner]
			if math.abs(p.speed) > 2 or p.radius > math.min(owner.len, owner.wid) / 2 or p.top - owner.top > 2.5 then
				table.insert(soft, "막대 " .. p.id)
			end
		end
		if p.move and p.move.period < 4 then
			table.insert(soft, "왕복 " .. p.id)
		end
		if p.kind == "land" and p.wid < 2 then
			table.insert(soft, "너무 좁음 " .. p.id)
		end
	end
	check("깜빡 2.4초+ 보임·컨베이어 느림·막대 낮고 느림·빔 폭 2 이상", #soft == 0, table.concat(soft, ", "))

	-- 용암: 밟는 윗면보다 아래, 발판으로 쓰이지 않음
	local lavaBad = {}
	local lavaCount = 0
	for _, p in data.pieces do
		if p.behavior == "lava" then
			lavaCount += 1
			local lb = Course.bounds(p)
			for _, q in data.path do
				local qb = Course.bounds(q)
				if lb.x0 < qb.x1 and lb.x1 > qb.x0 and lb.z0 < qb.z1 and lb.z1 > qb.z0 and p.top > q.top - 1 then
					table.insert(lavaBad, p.id .. "↔" .. q.id)
				end
			end
		end
	end
	check("용암 " .. lavaCount .. "개는 모두 밟는 윗면보다 1 이상 아래", #lavaBad == 0, table.concat(lavaBad, ","))
end

print("난이도 곡선")
do
	local avg = { 0, 0, 0 }
	for _, s in data.stages do
		avg[s.zone] += s.difficulty / Course.STAGES_PER_ZONE
	end
	info(string.format("구역 평균 난이도: %.2f / %.2f / %.2f", avg[1], avg[2], avg[3]))
	check("구역 평균 난이도 1 < 2 < 3", avg[1] < avg[2] and avg[2] < avg[3])
	local scored = true
	for _, s in data.stages do
		if type(s.difficulty) ~= "number" or s.difficulty <= 0 then
			scored = false
		end
	end
	check("스테이지마다 난이도 점수", scored)
	-- 리듬: 체크포인트 바로 앞 칸은 쉬는 칸(넓음)
	local rest = {}
	for i = 1, 24 do
		local l = data.links[table.find(data.path, data.checkpoints[i]) - 1]
		if math.min(l.from.len, l.from.wid) < 8 then
			table.insert(rest, tostring(i))
		end
	end
	check("체크포인트 앞은 넓은 쉬는 칸(8 이상)", #rest == 0, table.concat(rest, ","))
end

print("겹침")
do
	-- 서로 이어지지 않은 밟는 조각끼리: 위에서 볼 때 겹치면 위아래로 CLEARANCE 이상
	local solid = {}
	for _, p in data.pieces do
		if p.kind == "land" or p.kind == "checkpoint" or p.kind == "plaza" or p.kind == "truss" then
			table.insert(solid, p)
		end
	end
	local order = {}
	for i, p in data.path do
		order[p] = i
	end
	local trussOf = {}
	for _, l in data.links do
		if l.truss then
			trussOf[l.truss] = { l.from, l.to }
		end
	end
	local function near(a, b): boolean
		local ia, ib = order[a], order[b]
		if ia and ib then
			return math.abs(ia - ib) <= 1
		end
		local t = trussOf[a] or trussOf[b]
		local other = if trussOf[a] then b else a
		return t ~= nil and (t[1] == other or t[2] == other)
	end
	local bad = {}
	for i = 1, #solid do
		for j = i + 1, #solid do
			local a, b = solid[i], solid[j]
			if not near(a, b) then
				local ba, bb = Course.bounds(a), Course.bounds(b)
				if ba.x0 < bb.x1 and ba.x1 > bb.x0 and ba.z0 < bb.z1 and ba.z1 > bb.z0 then
					local gap = math.max(bb.y0 - ba.y1, ba.y0 - bb.y1)
					if gap < Course.CLEARANCE then
						table.insert(bad, string.format("%d(%s)↔%d(%s) 위아래 %.1f", a.id, a.kind, b.id, b.kind, gap))
					end
				end
			end
		end
	end
	check("멀리 떨어진 조각끼리 겹치지 않음(머리 공간 9)", #bad == 0, table.concat(bad, "; "))
end

print("Decor")
do
	local decor = Decor.build(data)
	local parts = decor.parts
	info(string.format("꾸밈 파트 %d개", #parts))
	check("꾸밈 파트 수 ≤ " .. Decor.MAX_PARTS, #parts <= Decor.MAX_PARTS, tostring(#parts))
	local collide = {}
	for _, p in parts do
		if p.collide == true then
			table.insert(collide, p.name)
		end
	end
	check("꾸밈 파트는 모두 충돌 끔", #collide == 0, table.concat(collide, ", "))
	local volumes = Decor.playVolumes(data, false)
	local plazaVolumes = Decor.playVolumes(data, true)
	local bad = {}
	for _, p in parts do
		local probe = p
		if p.yaw then
			-- 돌려 놓은 파트는 돌린 뒤 상자로 본다
			local c, s = math.abs(math.cos(p.yaw)), math.abs(math.sin(p.yaw))
			probe = { cx = p.cx, cy = p.cy, cz = p.cz, sx = c * p.sx + s * p.sz, sy = p.sy, sz = s * p.sx + c * p.sz }
		end
		local list = if p.role == "plaza" or p.role == "sky" and p.name == "CloudSea" then volumes else plazaVolumes
		for _, v in list do
			if Decor.overlaps(probe, v) then
				table.insert(bad, string.format("%s(%.0f,%.0f,%.0f)↔%s", p.name, p.cx, p.cy, p.cz, v.label))
				break
			end
		end
	end
	check("꾸밈이 길(머리 위 공간·점프 통로·사다리 앞)을 막지 않음", #bad == 0, table.concat(bad, "; "))
	local lane = {}
	for _, p in parts do
		if p.role == "plaza" and Decor.overlaps(p, decor.startLane) then
			table.insert(lane, p.name)
		end
	end
	check("광장 꾸밈이 출발 길 밖", #lane == 0, table.concat(lane, ", "))
	local flags = {}
	for _, p in parts do
		if p.name == "Flag" then
			table.insert(flags, p.index)
		end
	end
	local flagsOk = #flags == 24
	for i, index in flags do
		if index ~= i then
			flagsOk = false
		end
	end
	check("체크포인트 깃발 1..24 순서", flagsOk, table.concat(flags, ","))
end

print("구운 맵")
do
	local roblox = require("@lune/roblox")
	local BakeHash = require("../scripts/BakeHash")
	local ok, model = pcall(function()
		return roblox.deserializeModel(fs.readFile("map/StarRunWorld.rbxm"))
	end)
	local world = ok and model[1] or nil
	check("map/StarRunWorld.rbxm 읽힘", world ~= nil and world.Name == "StarRunWorld")
	check(
		"구운 맵이 최신(소스가 바뀌면 lune run scripts/bake.luau)",
		world ~= nil and world:GetAttribute("SourceHash") == BakeHash.compute() and world:GetAttribute("Fingerprint") == Course.fingerprint(data),
		world and tostring(world:GetAttribute("SourceHash")) .. " ≠ " .. BakeHash.compute() or nil
	)
	local project = serde.decode("json", fs.readFile("default.project.json"))
	check("프로젝트가 구운 맵을 Workspace 에 넣음", project.tree.Workspace.StarRunWorld["$path"] == "map/StarRunWorld.rbxm")
end

local top = data.checkpoints[24]
info(string.format("조각 %d개(밟는 길 %d칸), 도착 높이 %.0f, 위치 (%.0f, %.0f)", #data.pieces, #data.path, top.top, top.x, top.z))

if failures > 0 then
	print(string.format("%d개 통과, %d개 실패", passes, failures))
	process.exit(1)
end
print(string.format("모두 통과 (%d개)", passes))
