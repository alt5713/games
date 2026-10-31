--!strict
-- 숫자 팝업 (처치 볼트 +4, 웨이브 보너스, 레벨 업, 보석 보상 …) 문구·색 + 합치기/상한 큐 (순수).
-- 처치가 한꺼번에 몰리면 가까운 같은 종류 팝업을 하나로 합쳐 인스턴스 수를 일정하게 유지한다.

local Juice = require(script.Parent.Juice)
local Theme = require(script.Parent.Theme)

local Popups = {}

export type Kind = "volts" | "gems" | "level" | "lives" | "bonus"

Popups.STYLE = {
	volts = { glyph = "⚡", color = Theme.gold, sign = "+" },
	gems = { glyph = "💎", color = Theme.accent2, sign = "+" },
	bonus = { glyph = "⚡", color = Theme.good, sign = "+" },
	level = { glyph = "⬆", color = Theme.accent, sign = "" },
	lives = { glyph = "♥", color = Theme.bad, sign = "-" },
} :: { [Kind]: { glyph: string, color: Color3, sign: string } }

-- 팝업 문구. level 은 "Lv.3", 나머지는 "+12 ⚡"
function Popups.text(kind: Kind, amount: number): string
	local style = Popups.STYLE[kind]
	if not style then
		return tostring(amount)
	end
	if kind == "level" then
		return style.glyph .. " Lv." .. tostring(math.floor(amount))
	end
	return style.sign .. tostring(math.floor(math.abs(amount))) .. " " .. style.glyph
end

function Popups.color(kind: Kind): Color3
	local style = Popups.STYLE[kind]
	return if style then style.color else Theme.text
end

export type Entry = {
	id: number,
	kind: Kind,
	amount: number,
	x: number,
	y: number,
	z: number,
	bornAt: number,
	merged: number, -- 합쳐진 횟수 (0 = 새로 생김)
}

export type Queue = {
	max: number,
	life: number,
	mergeWindow: number,
	mergeRadius: number,
	entries: { Entry },
	nextId: number,
	dropped: number,
}

function Popups.newQueue(
	opts: { max: number?, life: number?, mergeWindow: number?, mergeRadius: number? }?
): Queue
	local o: any = opts or {}
	return {
		max = o.max or Juice.POPUP.maxActive,
		life = o.life or Juice.POPUP.life,
		mergeWindow = o.mergeWindow or Juice.POPUP.mergeWindow,
		mergeRadius = o.mergeRadius or Juice.POPUP.mergeRadius,
		entries = {},
		nextId = 1,
		dropped = 0,
	}
end

-- 만료된 팝업 제거. 반환: 제거된 항목
function Popups.prune(q: Queue, now: number): { Entry }
	local removed = {}
	for i = #q.entries, 1, -1 do
		local e = q.entries[i]
		if now - e.bornAt >= q.life then
			table.insert(removed, e)
			table.remove(q.entries, i)
		end
	end
	return removed
end

-- 팝업 추가. 같은 종류가 가까이·최근에 있으면 합친다. 상한이면 가장 오래된 것을 재사용한다.
-- 반환: 갱신된(또는 새) 항목, 새 항목인지
function Popups.push(
	q: Queue,
	kind: Kind,
	amount: number,
	x: number,
	y: number,
	z: number,
	now: number
): (Entry, boolean)
	Popups.prune(q, now)
	if kind ~= "level" then
		for _, e in q.entries do
			local dx, dz = e.x - x, e.z - z
			if
				e.kind == kind
				and now - e.bornAt <= q.mergeWindow
				and dx * dx + dz * dz <= q.mergeRadius * q.mergeRadius
			then
				e.amount += amount
				e.merged += 1
				return e, false
			end
		end
	end
	if #q.entries >= q.max then
		-- 가장 오래된 팝업 자리를 재사용 (풀 크기 고정)
		local oldest = table.remove(q.entries, 1) :: Entry
		q.dropped += 1
		oldest.kind, oldest.amount, oldest.x, oldest.y, oldest.z = kind, amount, x, y, z
		oldest.bornAt, oldest.merged = now, 0
		table.insert(q.entries, oldest)
		return oldest, false
	end
	local entry: Entry = {
		id = q.nextId,
		kind = kind,
		amount = amount,
		x = x,
		y = y,
		z = z,
		bornAt = now,
		merged = 0,
	}
	q.nextId += 1
	table.insert(q.entries, entry)
	return entry, true
end

-- 팝업이 떠오르는 정도 (0~1 진행도 → 높이 오프셋, 투명도). 움직임 줄이기면 제자리
function Popups.motion(age: number, life: number, reducedMotion: boolean): (number, number)
	local t = math.clamp(age / life, 0, 1)
	local rise = if reducedMotion then 0 else Juice.POPUP.rise * (1 - (1 - t) ^ 2)
	local fade = if t < 0.6 then 0 else (t - 0.6) / 0.4
	return rise, fade
end

return Popups
