--!strict
-- 한국어 + 영어 문자열 테이블. 모든 UI 문구는 여기서 가져온다.
-- 13세 미만 이용자를 고려해 순한 표현만 사용한다.
-- 사용: Strings.get("ko", "hud.wave", { n = 3 })  →  "웨이브 3"

local Strings = {}

export type Lang = "ko" | "en"
Strings.LANGS = { "ko", "en" } :: { Lang }
Strings.DEFAULT = "ko" :: Lang

Strings.tables = {
	ko = {
		["game.title"] = "네온 비트 타워디펜스",
		["game.disclaimer"] = "이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.",
		["lobby.pad"] = "{map} · {mode}",
		["lobby.waiting"] = "대기 중 {count}/{max}",
		["lobby.starting"] = "{sec}초 후 출발!",
		["lobby.teleportStub"] = "매치 서버로 이동합니다 (로컬 테스트: 같은 서버에서 시작)",
		["mode.normal"] = "일반",
		["mode.hard"] = "하드",
		["mode.endless"] = "무한",
		["map.neon_avenue"] = "네온 애비뉴",
		["map.subway_echo"] = "서브웨이 에코",
		["map.rooftop_fest"] = "루프탑 페스티벌",
		["hud.wave"] = "웨이브 {n}",
		["hud.waveOf"] = "웨이브 {n}/{total}",
		["hud.lives"] = "라이프 {n}",
		["hud.volts"] = "볼트 {n}",
		["hud.gems"] = "보석 {n}",
		["hud.nextWave"] = "다음 웨이브",
		["hud.skipBonus"] = "빨리 시작 +{n} 볼트",
		["hud.speed1"] = "1배속",
		["hud.speed2"] = "2배속",
		["hud.enemies"] = "몬스터 {n}",
		["unit.place"] = "배치",
		["unit.cancel"] = "취소",
		["unit.upgrade"] = "업그레이드 ({cost})",
		["unit.maxLevel"] = "최대 레벨",
		["unit.sell"] = "판매 (+{refund})",
		["unit.level"] = "Lv.{n}",
		["unit.invalid"] = "여기에는 놓을 수 없어요",
		["unit.valid"] = "놓을 수 있어요",
		["target.first"] = "선두",
		["target.last"] = "후미",
		["target.strongest"] = "강한 적",
		["target.weakest"] = "약한 적",
		["target.closest"] = "가까운 적",
		["shop.title"] = "상점",
		["shop.passes"] = "게임 패스 (영구)",
		["shop.products"] = "아이템",
		["shop.owned"] = "보유 중",
		["shop.buy"] = "{price} R$",
		["shop.premium"] = "Premium 가입하기",
		["shop.premiumPerk"] = "Premium 회원은 보석 +10% 보너스!",
		["shop.exampleData"] = "가격은 예시 데이터입니다",
		["summon.title"] = "비트 유닛 소환",
		["summon.one"] = "1회 소환 ({cost} 보석)",
		["summon.ten"] = "10회 소환 ({cost} 보석)",
		["summon.ticket"] = "소환권 {n}장",
		["summon.rates"] = "확률 보기",
		["summon.pity"] = "{n}회 안에 전설 등급 확정",
		["summon.result"] = "{name} 획득!",
		["rarity.common"] = "일반",
		["rarity.rare"] = "희귀",
		["rarity.epic"] = "영웅",
		["rarity.legendary"] = "전설",
		["evolve.button"] = "진화",
		["evolve.need"] = "중복 {dupes}개 + 보석 {gems}개 필요",
		["evolve.done"] = "{name}(으)로 진화했어요!",
		["quest.title"] = "일일 퀘스트",
		["quest.claim"] = "받기",
		["quest.claimed"] = "완료",
		["quest.daily"] = "출석 보상 ({day}일째)",
		["quest.kill"] = "몬스터 {n}마리 물리치기",
		["quest.waves"] = "웨이브 {n}개 클리어",
		["quest.place"] = "유닛 {n}개 배치",
		["quest.win"] = "매치 {n}번 승리",
		["quest.play"] = "{n}분 플레이",
		["quest.endless"] = "무한 모드 웨이브 {n} 도달",
		["result.victory"] = "승리! 보석 +{gems}",
		["result.defeat"] = "아쉬워요! 보석 +{gems}",
		["result.revive"] = "부활 토큰 사용 (라이프 회복)",
		["settings.language"] = "언어: 한국어",
		["settings.reducedMotion"] = "움직임 줄이기",
		["settings.textScale"] = "글자 크기",
		["notify.rateLimited"] = "조금만 천천히 해주세요!",
		["notify.notEnough"] = "재화가 부족해요",
		["notify.purchaseThanks"] = "구매해 주셔서 고마워요!",
		["notify.passRequired"] = "게임 패스가 필요해요",
		["notify.slotsFull"] = "유닛 슬롯이 가득 찼어요",
	},
	en = {
		["game.title"] = "Neon Beat Tower Defense",
		["game.disclaimer"] = "This is a fan-made original game, not affiliated with any agency or artist.",
		["lobby.pad"] = "{map} · {mode}",
		["lobby.waiting"] = "Waiting {count}/{max}",
		["lobby.starting"] = "Starting in {sec}s!",
		["lobby.teleportStub"] = "Moving to match server (local test: starting on this server)",
		["mode.normal"] = "Normal",
		["mode.hard"] = "Hard",
		["mode.endless"] = "Endless",
		["map.neon_avenue"] = "Neon Avenue",
		["map.subway_echo"] = "Subway Echo",
		["map.rooftop_fest"] = "Rooftop Festival",
		["hud.wave"] = "Wave {n}",
		["hud.waveOf"] = "Wave {n}/{total}",
		["hud.lives"] = "Lives {n}",
		["hud.volts"] = "Volts {n}",
		["hud.gems"] = "Gems {n}",
		["hud.nextWave"] = "Next Wave",
		["hud.skipBonus"] = "Early start +{n} Volts",
		["hud.speed1"] = "1x Speed",
		["hud.speed2"] = "2x Speed",
		["hud.enemies"] = "Monsters {n}",
		["unit.place"] = "Place",
		["unit.cancel"] = "Cancel",
		["unit.upgrade"] = "Upgrade ({cost})",
		["unit.maxLevel"] = "Max Level",
		["unit.sell"] = "Sell (+{refund})",
		["unit.level"] = "Lv.{n}",
		["unit.invalid"] = "Can't place here",
		["unit.valid"] = "Good spot",
		["target.first"] = "First",
		["target.last"] = "Last",
		["target.strongest"] = "Strongest",
		["target.weakest"] = "Weakest",
		["target.closest"] = "Closest",
		["shop.title"] = "Shop",
		["shop.passes"] = "Game Passes (permanent)",
		["shop.products"] = "Items",
		["shop.owned"] = "Owned",
		["shop.buy"] = "{price} R$",
		["shop.premium"] = "Get Premium",
		["shop.premiumPerk"] = "Premium members get +10% Gems!",
		["shop.exampleData"] = "Prices are example data",
		["summon.title"] = "Summon Beat Units",
		["summon.one"] = "Summon x1 ({cost} Gems)",
		["summon.ten"] = "Summon x10 ({cost} Gems)",
		["summon.ticket"] = "{n} Summon Tickets",
		["summon.rates"] = "View Rates",
		["summon.pity"] = "Legendary guaranteed within {n}",
		["summon.result"] = "You got {name}!",
		["rarity.common"] = "Common",
		["rarity.rare"] = "Rare",
		["rarity.epic"] = "Epic",
		["rarity.legendary"] = "Legendary",
		["evolve.button"] = "Evolve",
		["evolve.need"] = "Needs {dupes} duplicates + {gems} Gems",
		["evolve.done"] = "Evolved into {name}!",
		["quest.title"] = "Daily Quests",
		["quest.claim"] = "Claim",
		["quest.claimed"] = "Done",
		["quest.daily"] = "Login Reward (Day {day})",
		["quest.kill"] = "Defeat {n} monsters",
		["quest.waves"] = "Clear {n} waves",
		["quest.place"] = "Place {n} units",
		["quest.win"] = "Win {n} matches",
		["quest.play"] = "Play for {n} minutes",
		["quest.endless"] = "Reach wave {n} in Endless",
		["result.victory"] = "Victory! +{gems} Gems",
		["result.defeat"] = "So close! +{gems} Gems",
		["result.revive"] = "Use Revive Token (restore lives)",
		["settings.language"] = "Language: English",
		["settings.reducedMotion"] = "Reduce Motion",
		["settings.textScale"] = "Text Size",
		["notify.rateLimited"] = "Slow down a little!",
		["notify.notEnough"] = "Not enough currency",
		["notify.purchaseThanks"] = "Thanks for your purchase!",
		["notify.passRequired"] = "Requires a Game Pass",
		["notify.slotsFull"] = "Unit slots are full",
	},
} :: { [string]: { [string]: string } }

function Strings.isLang(v: any): boolean
	return type(v) == "string" and table.find(Strings.LANGS, v :: any) ~= nil
end

function Strings.get(lang: string, key: string, args: { [string]: any }?): string
	local tbl = Strings.tables[lang] or Strings.tables[Strings.DEFAULT]
	local text = tbl[key] or Strings.tables.en[key] or key
	if args then
		text = string.gsub(text, "{(%w+)}", function(name)
			local v = args[name]
			return if v ~= nil then tostring(v) else "{" .. name .. "}"
		end)
	end
	return text
end

-- Roblox LocaleId("ko-kr", "en-us") → 지원 언어
function Strings.fromLocale(localeId: string?): Lang
	if type(localeId) == "string" and string.sub(string.lower(localeId), 1, 2) == "ko" then
		return "ko"
	end
	return if localeId == nil then Strings.DEFAULT else "en"
end

return Strings
