--!strict
--[[
	게임 안 문구(한국어 + 영어). {name} 자리표시는 Strings.format 으로 채운다.
	언어: 클라이언트가 Roblox 로캘로 처음 고르고(한국어가 아니면 영어) 메뉴의 언어 버튼으로 바꾼다.
	서버가 만드는 표지판(모두가 같이 봄)은 Strings.bilingual 로 "한국어 / English" 를 함께 쓴다.
	두 표는 같은 키·같은 자리표시를 가져야 한다(Text.spec 이 검사).
	규칙: 다른 회사의 게임·브랜드·지명·함선 이름을 쓰지 않는다. 회사 표기는 StarRoad.
	모든 이름(성계·정거장·광석·배)은 자체 창작이다.
]]

local ko: { [string]: string } = {
	["game.title"] = "별광맥 항로",
	["game.studio"] = "StarRoad 게임개발센터",

	-- 광석
	["item.iron_ore"] = "회색 철광석",
	["item.blue_crystal"] = "푸른 결정",
	["item.sunset_copper"] = "노을 구리",
	["item.frost_ice"] = "얼음 결정",
	["item.star_amber"] = "별꿀 호박",
	["item.rainbow_opal"] = "무지개 오팔",
	["item.meteor_gold"] = "유성 금",
	["item.void_pearl"] = "심연 진주",
	-- 교역품
	["item.supply_tea"] = "우주 보리차 상자",
	["item.repair_parts"] = "정비 부품",
	["item.star_cell"] = "별빛 전지",
	-- 계약 화물
	["item.crate_letter"] = "우편 가방",
	["item.crate_medicine"] = "구급 상자",
	["item.crate_seed"] = "씨앗 꾸러미",
	["item.crate_beacon"] = "등대 부품",

	-- 노드
	["node.rock_iron"] = "철광 바위",
	["node.rock_blue"] = "푸른 결정 바위",
	["node.rock_copper"] = "구리 바위",
	["node.rock_ice"] = "얼음 바위",
	["node.rock_amber"] = "호박 바위",
	["node.rock_opal"] = "오팔 바위",
	["node.rock_gold"] = "유성 금 바위",
	["node.rock_pearl"] = "심연 진주 바위",

	-- 희귀도
	["rarity.common"] = "흔함",
	["rarity.uncommon"] = "조금 귀함",
	["rarity.rare"] = "귀함",
	["rarity.epic"] = "아주 귀함",
	["rarity.legendary"] = "전설",

	-- 배
	["ship.sparrow"] = "참새호",
	["ship.mole"] = "두더지호",
	["ship.turtle"] = "거북호",
	["ship.swallow"] = "제비호",
	["ship.whale"] = "고래호",
	["role.balanced"] = "균형형",
	["role.mining"] = "채굴형",
	["role.cargo"] = "화물형",
	["role.fast"] = "고속형",

	-- 업그레이드
	["upgrade.power"] = "채굴 레이저",
	["upgrade.capacity"] = "화물칸",
	["upgrade.radius"] = "수거 범위",

	-- 성계·장소·정거장
	["zone.anchor"] = "닻별 성계",
	["zone.sunset"] = "노을 성계",
	["zone.abyss"] = "심연 성계",
	["site.anchor_belt"] = "초록 소행성대",
	["site.anchor_moon"] = "이끼 달 궤도",
	["site.sunset_belt"] = "구리 소행성대",
	["site.sunset_planet"] = "노을 행성 궤도",
	["site.sunset_ring"] = "얼음 고리",
	["site.abyss_belt"] = "별꿀 소행성대",
	["site.abyss_crystal"] = "수정 행성 궤도",
	["site.abyss_rift"] = "심연 틈",
	["station.anchor_station"] = "닻별 정거장",
	["station.sunset_station"] = "노을 교역항",
	["station.abyss_station"] = "심연 등대 기지",
	["safety.green"] = "안전 구역 · 해적 없음",
	["safety.yellow"] = "주의 구역 · 해적 드론 출몰(정거장 근처는 안전, 빼앗긴 광석은 쫓아내면 돌려받아요)",

	-- 결제(가격은 예시 데이터)
	["pass.cargo_plus"] = "화물칸 확장",
	["pass.cargo_plus.desc"] = "모든 배의 화물칸이 1.5배. 레이저·속도·시세는 같아요.",
	["pass.auto_route"] = "자동 항로",
	["pass.auto_route.desc"] = "목적지를 고르면 배가 알아서 날아가요. 속도는 같아요.",
	["pass.vip"] = "VIP 꾸미기",
	["pass.vip.desc"] = "엔진 불꽃 색 3종과 VIP 이름표. 능력치는 같아요.",
	["product.fuel_refill"] = "연료 충전",
	["product.fuel_refill.desc"] = "지금 배의 연료를 가득 채워요. 정거장에서 크레딧으로도 채울 수 있어요.",
	["product.credits_pack"] = "크레딧 팩",
	["product.credits_pack.desc"] = "1,500 크레딧. 총 거래액 순위에는 들어가지 않아요.",
	["product.market_intel"] = "시세 정보 부스트 30분",
	["product.market_intel.desc"] = "30분 동안 모든 정거장의 실시간 시세와 오르내림을 봐요.",
	["shop.example_price"] = "R$ {price} (예시 가격)",
	["shop.not_ready"] = "준비 중",
	["shop.disabled"] = "아직 판매하지 않는 상품이에요(결정 대기).",
	["shop.not_ready_price"] = "준비 중 (예시 R$ {price})",
	["shop.kind.cosmetic"] = "외형",
	["shop.kind.convenience"] = "편의",
	["shop.kind.timesaver"] = "시간 절약",
	["shop.confirm"] = "정말 살까요? 한 번 더 누르면 결제 창이 열려요.",
	["shop.owned"] = "보유 중",

	-- 튜토리얼
	["tut.launch"] = "'출항하기'를 눌러 참새호에 타요!",
	["tut.first_break"] = "초록 소행성대로 날아가 바위에 레이저를 꾹! 게이지가 초록 칸일 때 손을 떼요.",
	["tut.scoop"] = "흩어진 광석 조각 가까이 날아가면 저절로 실려요! ({progress}/{count})",
	["tut.sell"] = "가운데 닻별 정거장으로 돌아가 '교역소'에서 팔아요!",
	["tut.upgrade"] = "업그레이드 창에서 '채굴 레이저'를 올려요. 첫 번은 무료!",
	["tut.contract"] = "정거장 '계약 게시판'에서 운송 계약을 하나 받아요!",
	["tut.starmap"] = "성계 지도를 열어 다음 성계를 확인해요!",
	["tut.done"] = "견습 광부 수료! 오늘의 의뢰도 확인해 봐요.",
	["tut.stage1"] = "첫 채굴",
	["tut.stage2"] = "첫 거래",
	["tut.stage3"] = "선장 되기",
	["tut.stage_label"] = "{stage}/{stages}단계 · {name}",
	["tut.pirate_tease"] = "멀리 노을 성계에서 붉은 해적 드론이 반짝였어요… 준비가 되면 가 봐요!",

	-- 의뢰
	["quest.mine"] = "바위 {target}개 깨기",
	["quest.collect"] = "광석 조각 {target}개 수거하기",
	["quest.collectItem"] = "{item} {target}개 모으기",
	["quest.sell"] = "교역소에서 {target}번 팔기",
	["quest.earn"] = "크레딧 {target} 벌기",
	["quest.contract"] = "운송 계약 {target}개 끝내기",
	["quest.trade"] = "교역품 {target}번 사기",
	["quest.travel"] = "성계 사이를 {target}번 워프하기",
	["quest.raidHit"] = "해적 드론 {target}만큼 쫓아내기",

	-- 계약
	["contract.deliver"] = "{item} {amount}개: {from} → {to}",
	["contract.supply"] = "{item} {amount}개를 {to}에 납품",
	["contract.fast"] = "{seconds}초 안에 끝내면 +25%",

	-- 알림
	["msg.sold"] = "{item} {count}개를 {credits} 크레딧에 팔았어요!",
	["msg.sold_all"] = "화물 {count}개를 {credits} 크레딧에 팔았어요!",
	["msg.bought"] = "{item} {count}개를 {credits} 크레딧에 샀어요.",
	["msg.discovery"] = "새 광석 발견! {item} (+{credits} 크레딧)",
	["msg.cargo_full"] = "화물칸이 가득 찼어요! 정거장 교역소로 가요.",
	["msg.crack"] = "쩍! 바위가 갈라졌어요!",
	["msg.too_weak"] = "조금 더 오래 눌러요! (초록 칸에서 떼기)",
	["msg.too_strong"] = "너무 셌어요! 레이저가 잠깐 식어요.",
	["msg.too_hard"] = "너무 단단해요! 채굴 레이저를 올려야 해요.",
	["msg.out_of_range"] = "너무 멀어요. 조금 더 가까이 가요.",
	["msg.upgraded"] = "{axis} {level}단계!",
	["msg.ship_bought"] = "{ship} 출고 완료! 연료도 가득 채웠어요.",
	["msg.ship_equipped"] = "{ship}로 바꿨어요.",
	["msg.zone_unlocked"] = "{zone} 항로가 열렸어요!",
	["msg.warp_charging"] = "{zone}로 워프 준비 중… {seconds}초",
	["msg.warped"] = "{zone} 도착!",
	["msg.refueled"] = "연료 {units} 채움 (-{credits} 크레딧)",
	["msg.rescue_fuel"] = "비상 연료를 무료로 넣어 드렸어요! 다음엔 미리 채워요.",
	["msg.daily"] = "{streak}일째 출석 보상: {credits} 크레딧",
	["msg.quest_done"] = "의뢰 완료! 보상을 받으세요.",
	["msg.quest_claimed"] = "의뢰 보상 {credits} 크레딧",
	["msg.playtime"] = "오늘의 비행 상자: {credits} 크레딧",
	["msg.contract_accepted"] = "계약을 받았어요! 목적지: {station}",
	["msg.contract_delivered"] = "계약 완료! {credits} 크레딧",
	["msg.contract_fast"] = "빠른 배달 보너스 포함!",
	["msg.contract_abandoned"] = "계약을 내려놓았어요. (벌칙 없음)",
	["msg.raid_appear"] = "꼬리별 해적 드론이 {zone} {site}에 나타났어요! 레이저로 쫓아내요!",
	["msg.raid_won"] = "해적 드론을 모두 쫓아냈어요! {station} 시세가 잠시 올라요.",
	["msg.raid_lost"] = "해적 드론이 떠났어요. 다음엔 함께 쫓아내요!",
	["msg.raid_reward"] = "해적 퇴치 보상: {credits} 크레딧",
	["msg.raid_reward_capped"] = "오늘 받을 수 있는 해적 퇴치 보상은 다 받았어요. 내일 또 만나요!",
	["msg.raid_no_reward"] = "레이저를 조금 더 오래 대야 퇴치 보상을 받아요.",
	["msg.plundered"] = "해적 드론이 {item} 1개를 슬쩍했어요! 쫓아내면 돌려받아요.",
	["msg.plunder_returned"] = "해적을 쫓아내서 빼앗긴 광석 {count}개를 되찾았어요!",
	["msg.plunder_returned_credits"] = "화물칸이 가득해서 되찾은 광석 대신 {credits} 크레딧을 받았어요.",
	["msg.plunder_lost"] = "광석 {count}개는 되찾지 못했어요. 정거장 근처는 언제나 안전해요.",
	["msg.raid_protected"] = "새 선장 보호 중이라 해적이 화물을 가져가지 않아요. (남은 시간 약 {minutes}분)",
	["msg.protection_over"] = "새 선장 보호가 끝났어요. 노랑 성계에서는 해적 드론을 조심해요!",
	["msg.purchase_thanks"] = "구매해 주셔서 고마워요!",
	["msg.trail"] = "엔진 불꽃 색을 바꿨어요.",
	["msg.autopilot_on"] = "자동 항로: {target}(으)로 출발!",
	["msg.autopilot_arrived"] = "자동 항로 도착!",

	-- 오류(사유 코드)
	["err.no_credits"] = "크레딧이 모자라요.",
	["err.max_level"] = "이미 최고 단계예요.",
	["err.ship_cap"] = "더 큰 배가 있어야 더 올릴 수 있어요.",
	["err.owned"] = "이미 가지고 있어요.",
	["err.not_owned"] = "아직 없는 배예요.",
	["err.requires_ship"] = "앞 단계 배가 먼저 필요해요.",
	["err.requires_zone"] = "앞 성계를 먼저 열어야 해요.",
	["err.locked"] = "아직 잠긴 성계예요.",
	["err.unlocked"] = "이미 열린 성계예요.",
	["err.same_zone"] = "지금 있는 성계예요.",
	["err.not_docked"] = "정거장 가까이(정박)에서 할 수 있어요.",
	["err.empty"] = "팔 화물이 없어요.",
	["err.rate_limited"] = "조금 천천히 눌러 주세요.",
	["err.not_vip"] = "VIP 꾸미기 패스가 필요해요.",
	["err.generic"] = "지금은 할 수 없어요.",
	["err.price_moved"] = "그 사이 시세가 바뀌었어요. 새 값을 확인하고 다시 눌러 주세요.",
	["err.unknown_axis"] = "알 수 없는 업그레이드예요.",
	["err.unknown_ship"] = "알 수 없는 배예요.",
	["err.unknown_zone"] = "알 수 없는 성계예요.",
	["err.unknown_item"] = "알 수 없는 물건이에요.",
	["err.contract_cargo"] = "계약 화물은 팔 수 없어요.",
	["err.not_traded"] = "이 교역소에서는 안 받는 물건이에요.",
	["err.not_sold_here"] = "이 교역소에서는 팔지 않는 물건이에요.",
	["err.no_space"] = "화물칸에 자리가 없어요.",
	["err.full"] = "연료가 이미 가득해요.",
	["err.contracts_full"] = "계약은 동시에 {max}개까지 받을 수 있어요.",
	["err.no_fuel"] = "연료가 모자라요. 정거장에서 채워요.",
	["err.busy"] = "이미 워프 준비 중이에요.",
	["err.unknown_route"] = "갈 수 없는 항로예요.",
	["err.unknown"] = "알 수 없는 계약이에요.",
	["err.active"] = "이미 진행 중인 계약이에요.",
	["err.not_active"] = "진행 중인 계약이 아니에요.",
	["err.cooldown"] = "이 계약은 조금 뒤에 다시 받을 수 있어요.",
	["err.wrong_station"] = "다른 정거장의 계약이에요.",
	["err.missing_cargo"] = "계약 화물이 모자라요.",
	["err.not_seated"] = "배에 탄 상태에서 할 수 있어요.",
	["err.warping"] = "워프 중에는 할 수 없어요.",
	["err.cooling"] = "레이저가 식는 중이에요.",
	["err.too_hard"] = "너무 단단해요! 채굴 레이저를 올려야 해요.",

	-- UI
	["ui.launch"] = "출항하기",
	["ui.board"] = "탑승",
	["ui.laser"] = "레이저",
	["ui.target"] = "목표",
	["ui.no_target"] = "가까운 바위 없음",
	["ui.upgrades"] = "업그레이드",
	["ui.shipyard"] = "조선소",
	["ui.starmap"] = "성계 지도",
	["ui.market"] = "교역소",
	["ui.contracts"] = "계약 게시판",
	["ui.daily"] = "오늘",
	["ui.book"] = "광석 도감",
	["ui.shop"] = "상점",
	["ui.invite"] = "친구 초대",
	["ui.close"] = "닫기",
	["ui.buy"] = "사기",
	["ui.buy_n"] = "{n}개 사기",
	["ui.sell"] = "팔기",
	["ui.sell_all"] = "모두 팔기",
	["ui.equip"] = "타기",
	["ui.equipped"] = "탑승 중",
	["ui.unlock"] = "항로 열기",
	["ui.warp"] = "워프",
	["ui.warping"] = "워프 중…",
	["ui.here"] = "여기",
	["ui.claim"] = "받기",
	["ui.claimed"] = "받음",
	["ui.accept"] = "받기",
	["ui.deliver"] = "배달 완료",
	["ui.abandon"] = "내려놓기",
	["ui.refuel"] = "연료 채우기",
	["ui.skip_tutorial"] = "튜토리얼 건너뛰기",
	["ui.credits"] = "크레딧",
	["ui.cargo"] = "화물칸",
	["ui.fuel"] = "연료",
	["ui.trade_volume"] = "총 거래액",
	["ui.docked"] = "정박 중",
	["ui.featured_site"] = "오늘의 광맥: {site}",
	["ui.demand"] = "오늘의 수요: {station} {item} +40%",
	["ui.friend_bonus"] = "친구 보너스 +10%",
	["ui.intel"] = "시세 정보",
	["ui.daily_login"] = "출석 보상",
	["ui.daily_quests"] = "오늘의 의뢰",
	["ui.playtime"] = "오늘의 비행 10분",
	["ui.leaderboard"] = "총 거래액 순위",
	["ui.requires_tier"] = "필요한 배 등급 {tier}",
	["ui.undiscovered"] = "???",
	["ui.trail"] = "엔진 불꽃",
	["ui.raid"] = "해적 드론",
	["ui.free"] = "무료!",
	["ui.sell_price"] = "팔 때",
	["ui.buy_price"] = "살 때",
	["ui.last_seen"] = "마지막으로 본 시세",
	["ui.live"] = "실시간",
	["ui.prices_title"] = "{station} 시세",
	["ui.my_cargo"] = "내 화물",
	["ui.goods"] = "교역품 사기",
	["ui.active_contracts"] = "진행 중인 계약 ({n}/{max})",
	["ui.board_contracts"] = "이 정거장 게시판",
	["ui.no_contracts"] = "지금 받을 수 있는 계약이 없어요.",
	["ui.go_station"] = "정거장에 정박하면 볼 수 있어요.",
	["ui.autopilot"] = "자동 항로",
	["ui.autopilot_stop"] = "자동 항로 멈춤",
	["ui.go"] = "가기",
	["ui.warp_cost"] = "연료 {fuel} · {seconds}초",
	["ui.ship_stats"] = "속도 {speed} · 레이저 {power} · 화물 {capacity} · 연료 {fuel}",
	["ui.discovered"] = "발견 {found} / {total}",
	["ui.streak"] = "{streak}일째 보상: {credits} 크레딧",
	["ui.playtime_progress"] = "{minutes} / {goal}분",
	["ui.example_note"] = "가격은 예시 데이터예요. 결제는 Roblox 결제 창에서 한 번 더 확인해요.",
	["ui.vip_only"] = "VIP 꾸미기 패스가 있으면 고를 수 있어요.",
	["ui.hardness"] = "단단함 {hardness}",
	["ui.gauge_hint"] = "초록 칸에서 떼요!",
	["trail.default"] = "기본 흰빛",
	["trail.gold"] = "황금빛",
	["trail.aurora"] = "오로라빛",
	["trail.rose"] = "장밋빛",
	["trail.comet"] = "혜성빛",
	["trail.friend"] = "우정빛",
	["trail.comet.how"] = "튜토리얼 3단계를 직접 끝내면 열려요(무료)",
	["trail.friend.how"] = "친구를 초대해 함께 들어오면 둘 다 열려요(무료)",
	["msg.stage_reward"] = "튜토리얼 {stage}단계 완료! +{credits} 크레딧",
	["msg.trail_unlocked"] = "새 엔진 불꽃 '{trail}'을(를) 얻었어요! 상점에서 바꿀 수 있어요.",
	["msg.invite_joined"] = "친구 초대로 왔어요! 엔진 불꽃 '{trail}'을(를) 얻었어요.",
	["msg.invite_thanks"] = "초대한 친구가 왔어요! 엔진 불꽃 '{trail}'을(를) 얻었어요.",
	["ui.tomorrow"] = "내일 다시 오면: {credits} 크레딧",
	["ui.invite_desc"] = "함께 들어오면 둘 다 '우정빛' 엔진 불꽃(꾸미기)",
	["ui.invite_count"] = "함께 온 친구 {n}명",
	["ui.invite_button"] = "초대하기",
	["ui.protected"] = "새 선장 보호 중: 해적이 화물을 가져가지 않아요 (약 {minutes}분 남음)",
	["ui.language"] = "한국어 / English",
}

local en: { [string]: string } = {
	["game.title"] = "Star Vein Route",
	["game.studio"] = "StarRoad Game Dev Center",

	-- Ores
	["item.iron_ore"] = "Gray Iron Ore",
	["item.blue_crystal"] = "Blue Crystal",
	["item.sunset_copper"] = "Sunset Copper",
	["item.frost_ice"] = "Frost Crystal",
	["item.star_amber"] = "Star Honey Amber",
	["item.rainbow_opal"] = "Rainbow Opal",
	["item.meteor_gold"] = "Meteor Gold",
	["item.void_pearl"] = "Abyss Pearl",
	-- Goods
	["item.supply_tea"] = "Space Barley Tea Crate",
	["item.repair_parts"] = "Repair Parts",
	["item.star_cell"] = "Starlight Cell",
	-- Contract cargo
	["item.crate_letter"] = "Mail Bag",
	["item.crate_medicine"] = "First Aid Kit",
	["item.crate_seed"] = "Seed Bundle",
	["item.crate_beacon"] = "Beacon Parts",

	-- Nodes
	["node.rock_iron"] = "Iron Rock",
	["node.rock_blue"] = "Blue Crystal Rock",
	["node.rock_copper"] = "Copper Rock",
	["node.rock_ice"] = "Ice Rock",
	["node.rock_amber"] = "Amber Rock",
	["node.rock_opal"] = "Opal Rock",
	["node.rock_gold"] = "Meteor Gold Rock",
	["node.rock_pearl"] = "Abyss Pearl Rock",

	-- Rarity
	["rarity.common"] = "Common",
	["rarity.uncommon"] = "Uncommon",
	["rarity.rare"] = "Rare",
	["rarity.epic"] = "Epic",
	["rarity.legendary"] = "Legendary",

	-- Ships
	["ship.sparrow"] = "Sparrow",
	["ship.mole"] = "Mole",
	["ship.turtle"] = "Turtle",
	["ship.swallow"] = "Swallow",
	["ship.whale"] = "Whale",
	["role.balanced"] = "Balanced",
	["role.mining"] = "Miner",
	["role.cargo"] = "Hauler",
	["role.fast"] = "Fast",

	-- Upgrades
	["upgrade.power"] = "Mining Laser",
	["upgrade.capacity"] = "Cargo Hold",
	["upgrade.radius"] = "Scoop Range",

	-- Systems, sites, stations
	["zone.anchor"] = "Anchor Star System",
	["zone.sunset"] = "Sunset System",
	["zone.abyss"] = "Abyss System",
	["site.anchor_belt"] = "Green Asteroid Belt",
	["site.anchor_moon"] = "Moss Moon Orbit",
	["site.sunset_belt"] = "Copper Asteroid Belt",
	["site.sunset_planet"] = "Sunset Planet Orbit",
	["site.sunset_ring"] = "Ice Ring",
	["site.abyss_belt"] = "Honey Asteroid Belt",
	["site.abyss_crystal"] = "Crystal Planet Orbit",
	["site.abyss_rift"] = "Abyss Rift",
	["station.anchor_station"] = "Anchor Station",
	["station.sunset_station"] = "Sunset Trade Port",
	["station.abyss_station"] = "Abyss Lighthouse Base",
	["safety.green"] = "Safe zone · no pirates",
	["safety.yellow"] = "Caution zone · pirate drones (safe near the station, chase them off to get stolen ore back)",

	-- Purchases (prices are example data)
	["pass.cargo_plus"] = "Bigger Cargo Hold",
	["pass.cargo_plus.desc"] = "Every ship's cargo hold is 1.5x. Laser, speed and prices stay the same.",
	["pass.auto_route"] = "Auto Route",
	["pass.auto_route.desc"] = "Pick a destination and your ship flies there itself. Same speed.",
	["pass.vip"] = "VIP Style",
	["pass.vip.desc"] = "3 engine flame colors and a VIP name tag. Same stats.",
	["product.fuel_refill"] = "Fuel Refill",
	["product.fuel_refill.desc"] = "Fills your current ship's tank. You can also refuel with credits at any station.",
	["product.credits_pack"] = "Credit Pack",
	["product.credits_pack.desc"] = "1,500 credits. Does not count toward the trade volume ranking.",
	["product.market_intel"] = "Market Intel Boost 30 min",
	["product.market_intel.desc"] = "See live prices and trends at every station for 30 minutes.",
	["shop.example_price"] = "R$ {price} (example price)",
	["shop.not_ready"] = "Coming soon",
	["shop.disabled"] = "This item is not on sale yet (decision pending).",
	["shop.not_ready_price"] = "Coming soon (example R$ {price})",
	["shop.kind.cosmetic"] = "Cosmetic",
	["shop.kind.convenience"] = "Convenience",
	["shop.kind.timesaver"] = "Time saver",
	["shop.confirm"] = "Buy this? Tap again to open the payment window.",
	["shop.owned"] = "Owned",

	-- Tutorial
	["tut.launch"] = "Tap 'Launch' to board the Sparrow!",
	["tut.first_break"] = "Fly to the Green Asteroid Belt and hold the laser on a rock! Let go when the gauge is in the green.",
	["tut.scoop"] = "Fly close to the ore pieces and they load by themselves! ({progress}/{count})",
	["tut.sell"] = "Go back to Anchor Station in the middle and sell at the 'Market'!",
	["tut.upgrade"] = "Upgrade the 'Mining Laser' in the upgrade window. The first one is free!",
	["tut.contract"] = "Take a delivery contract from the station's 'Contract Board'!",
	["tut.starmap"] = "Open the star map to see the next system!",
	["tut.done"] = "Apprentice miner graduated! Check today's requests too.",
	["tut.stage1"] = "First Mining",
	["tut.stage2"] = "First Trade",
	["tut.stage3"] = "Become a Captain",
	["tut.stage_label"] = "Stage {stage}/{stages} · {name}",
	["tut.pirate_tease"] = "Red pirate drones flickered far away in the Sunset System… go when you're ready!",

	-- Requests
	["quest.mine"] = "Break {target} rocks",
	["quest.collect"] = "Scoop {target} ore pieces",
	["quest.collectItem"] = "Collect {target} {item}",
	["quest.sell"] = "Sell at a market {target} times",
	["quest.earn"] = "Earn {target} credits",
	["quest.contract"] = "Finish {target} delivery contracts",
	["quest.trade"] = "Buy goods {target} times",
	["quest.travel"] = "Warp between systems {target} times",
	["quest.raidHit"] = "Chase off pirate drones by {target}",

	-- Contracts
	["contract.deliver"] = "{amount} {item}: {from} → {to}",
	["contract.supply"] = "Supply {amount} {item} to {to}",
	["contract.fast"] = "+25% if done within {seconds}s",

	-- Notifications
	["msg.sold"] = "Sold {count} {item} for {credits} credits!",
	["msg.sold_all"] = "Sold {count} cargo for {credits} credits!",
	["msg.bought"] = "Bought {count} {item} for {credits} credits.",
	["msg.discovery"] = "New ore found! {item} (+{credits} credits)",
	["msg.cargo_full"] = "Cargo hold is full! Head to a station market.",
	["msg.crack"] = "Crack! The rock split open!",
	["msg.too_weak"] = "Hold a bit longer! (let go in the green)",
	["msg.too_strong"] = "Too strong! The laser cools down for a moment.",
	["msg.too_hard"] = "Too hard! Upgrade your mining laser.",
	["msg.out_of_range"] = "Too far. Get a little closer.",
	["msg.upgraded"] = "{axis} level {level}!",
	["msg.ship_bought"] = "{ship} is ready! The tank is full too.",
	["msg.ship_equipped"] = "Switched to {ship}.",
	["msg.zone_unlocked"] = "The route to {zone} is open!",
	["msg.warp_charging"] = "Charging warp to {zone}… {seconds}s",
	["msg.warped"] = "Arrived at {zone}!",
	["msg.refueled"] = "Refueled {units} (-{credits} credits)",
	["msg.rescue_fuel"] = "Here's free emergency fuel! Refuel early next time.",
	["msg.daily"] = "Day {streak} login reward: {credits} credits",
	["msg.quest_done"] = "Request complete! Claim your reward.",
	["msg.quest_claimed"] = "Request reward {credits} credits",
	["msg.playtime"] = "Today's flight box: {credits} credits",
	["msg.contract_accepted"] = "Contract accepted! Destination: {station}",
	["msg.contract_delivered"] = "Contract done! {credits} credits",
	["msg.contract_fast"] = "Fast delivery bonus included!",
	["msg.contract_abandoned"] = "Contract dropped. (no penalty)",
	["msg.raid_appear"] = "Comet-tail pirate drones appeared at {zone} {site}! Chase them off with your laser!",
	["msg.raid_won"] = "All pirate drones chased off! Prices at {station} go up for a while.",
	["msg.raid_lost"] = "The pirate drones left. Let's chase them off together next time!",
	["msg.raid_reward"] = "Pirate chase reward: {credits} credits",
	["msg.raid_reward_capped"] = "You've collected all of today's pirate chase rewards. See you tomorrow!",
	["msg.raid_no_reward"] = "Keep your laser on the drones a bit longer to earn the reward.",
	["msg.plundered"] = "A pirate drone snatched 1 {item}! Chase them off to get it back.",
	["msg.plunder_returned"] = "You chased off the pirates and got back {count} ore!",
	["msg.plunder_returned_credits"] = "Your hold was full, so you got {credits} credits instead of the recovered ore.",
	["msg.plunder_lost"] = "{count} ore could not be recovered. Near the station is always safe.",
	["msg.raid_protected"] = "New captain protection: pirates won't take your cargo. (about {minutes} min left)",
	["msg.protection_over"] = "New captain protection is over. Watch out for pirate drones in yellow systems!",
	["msg.purchase_thanks"] = "Thank you for your purchase!",
	["msg.trail"] = "Engine flame color changed.",
	["msg.autopilot_on"] = "Auto route: heading to {target}!",
	["msg.autopilot_arrived"] = "Auto route arrived!",

	-- Errors (reason codes)
	["err.no_credits"] = "Not enough credits.",
	["err.max_level"] = "Already at the top level.",
	["err.ship_cap"] = "You need a bigger ship to go higher.",
	["err.owned"] = "You already have it.",
	["err.not_owned"] = "You don't have that ship yet.",
	["err.requires_ship"] = "You need the previous ship first.",
	["err.requires_zone"] = "Open the previous system first.",
	["err.locked"] = "This system is still locked.",
	["err.unlocked"] = "This system is already open.",
	["err.same_zone"] = "You're already in this system.",
	["err.not_docked"] = "You can do this when docked at a station.",
	["err.empty"] = "No cargo to sell.",
	["err.rate_limited"] = "Please tap a little slower.",
	["err.not_vip"] = "Needs the VIP Style pass.",
	["err.generic"] = "You can't do that right now.",
	["err.price_moved"] = "The price changed in the meantime. Check the new price and tap again.",
	["err.unknown_axis"] = "Unknown upgrade.",
	["err.unknown_ship"] = "Unknown ship.",
	["err.unknown_zone"] = "Unknown system.",
	["err.unknown_item"] = "Unknown item.",
	["err.contract_cargo"] = "Contract cargo can't be sold.",
	["err.not_traded"] = "This market doesn't take that item.",
	["err.not_sold_here"] = "This market doesn't sell that item.",
	["err.no_space"] = "No room in the cargo hold.",
	["err.full"] = "The tank is already full.",
	["err.contracts_full"] = "You can hold up to {max} contracts at once.",
	["err.no_fuel"] = "Not enough fuel. Refuel at a station.",
	["err.busy"] = "Already charging a warp.",
	["err.unknown_route"] = "There's no route there.",
	["err.unknown"] = "Unknown contract.",
	["err.active"] = "That contract is already in progress.",
	["err.not_active"] = "That contract isn't in progress.",
	["err.cooldown"] = "This contract comes back a little later.",
	["err.wrong_station"] = "That contract belongs to another station.",
	["err.missing_cargo"] = "Not enough contract cargo.",
	["err.not_seated"] = "You need to be in your ship.",
	["err.warping"] = "Not while warping.",
	["err.cooling"] = "The laser is cooling down.",
	["err.too_hard"] = "Too hard! Upgrade your mining laser.",

	-- UI
	["ui.launch"] = "Launch",
	["ui.board"] = "Board",
	["ui.laser"] = "Laser",
	["ui.target"] = "Target",
	["ui.no_target"] = "No rock nearby",
	["ui.upgrades"] = "Upgrades",
	["ui.shipyard"] = "Shipyard",
	["ui.starmap"] = "Star Map",
	["ui.market"] = "Market",
	["ui.contracts"] = "Contract Board",
	["ui.daily"] = "Today",
	["ui.book"] = "Ore Book",
	["ui.shop"] = "Shop",
	["ui.invite"] = "Invite Friends",
	["ui.close"] = "Close",
	["ui.buy"] = "Buy",
	["ui.buy_n"] = "Buy {n}",
	["ui.sell"] = "Sell",
	["ui.sell_all"] = "Sell all",
	["ui.equip"] = "Fly",
	["ui.equipped"] = "Flying",
	["ui.unlock"] = "Open route",
	["ui.warp"] = "Warp",
	["ui.warping"] = "Warping…",
	["ui.here"] = "Here",
	["ui.claim"] = "Claim",
	["ui.claimed"] = "Claimed",
	["ui.accept"] = "Accept",
	["ui.deliver"] = "Deliver",
	["ui.abandon"] = "Drop",
	["ui.refuel"] = "Refuel",
	["ui.skip_tutorial"] = "Skip tutorial",
	["ui.credits"] = "Credits",
	["ui.cargo"] = "Cargo",
	["ui.fuel"] = "Fuel",
	["ui.trade_volume"] = "Trade volume",
	["ui.docked"] = "Docked",
	["ui.featured_site"] = "Today's vein: {site}",
	["ui.demand"] = "Today's demand: {station} {item} +40%",
	["ui.friend_bonus"] = "Friend bonus +10%",
	["ui.intel"] = "Market intel",
	["ui.daily_login"] = "Login reward",
	["ui.daily_quests"] = "Today's requests",
	["ui.playtime"] = "Today's 10-minute flight",
	["ui.leaderboard"] = "Trade volume ranking",
	["ui.requires_tier"] = "Needs ship tier {tier}",
	["ui.undiscovered"] = "???",
	["ui.trail"] = "Engine flame",
	["ui.raid"] = "Pirate drones",
	["ui.free"] = "Free!",
	["ui.sell_price"] = "Sell",
	["ui.buy_price"] = "Buy",
	["ui.last_seen"] = "Last seen prices",
	["ui.live"] = "Live",
	["ui.prices_title"] = "{station} prices",
	["ui.my_cargo"] = "My cargo",
	["ui.goods"] = "Buy goods",
	["ui.active_contracts"] = "Active contracts ({n}/{max})",
	["ui.board_contracts"] = "This station's board",
	["ui.no_contracts"] = "No contracts to take right now.",
	["ui.go_station"] = "Dock at a station to see this.",
	["ui.autopilot"] = "Auto route",
	["ui.autopilot_stop"] = "Stop auto route",
	["ui.go"] = "Go",
	["ui.warp_cost"] = "Fuel {fuel} · {seconds}s",
	["ui.ship_stats"] = "Speed {speed} · Laser {power} · Cargo {capacity} · Fuel {fuel}",
	["ui.discovered"] = "Found {found} / {total}",
	["ui.streak"] = "Day {streak} reward: {credits} credits",
	["ui.playtime_progress"] = "{minutes} / {goal} min",
	["ui.example_note"] = "Prices are example data. Payment is confirmed again in the Roblox payment window.",
	["ui.vip_only"] = "Available with the VIP Style pass.",
	["ui.hardness"] = "Hardness {hardness}",
	["ui.gauge_hint"] = "Let go in the green!",
	["trail.default"] = "Plain White",
	["trail.gold"] = "Golden",
	["trail.aurora"] = "Aurora",
	["trail.rose"] = "Rose",
	["trail.comet"] = "Comet",
	["trail.friend"] = "Friendship",
	["trail.comet.how"] = "Unlocks when you finish tutorial stage 3 yourself (free)",
	["trail.friend.how"] = "Invite a friend and join together to unlock it for both (free)",
	["msg.stage_reward"] = "Tutorial stage {stage} done! +{credits} credits",
	["msg.trail_unlocked"] = "New engine flame '{trail}'! Change it in the shop.",
	["msg.invite_joined"] = "You came from a friend's invite! Got the '{trail}' engine flame.",
	["msg.invite_thanks"] = "The friend you invited is here! Got the '{trail}' engine flame.",
	["ui.tomorrow"] = "Come back tomorrow for: {credits} credits",
	["ui.invite_desc"] = "Join together and both get the 'Friendship' engine flame (cosmetic)",
	["ui.invite_count"] = "Friends who joined: {n}",
	["ui.invite_button"] = "Invite",
	["ui.protected"] = "New captain protection: pirates won't take your cargo (about {minutes} min left)",
	["ui.language"] = "한국어 / English",
}

local tables: { [string]: { [string]: string } } = { ko = ko, en = en }

local Strings = {}

Strings.LANGUAGES = table.freeze({ "ko", "en" })
Strings.DEFAULT = "ko"

local current = Strings.DEFAULT

-- Roblox 로캘 id(예: "ko-kr", "en-us")를 지원 언어로. 한국어가 아니면 영어
function Strings.languageFor(localeId: string?): string
	if type(localeId) == "string" and string.lower(localeId):sub(1, 2) == "ko" then
		return "ko"
	end
	return "en"
end

function Strings.setLanguage(language: string)
	if tables[language] then
		current = language
	end
end

function Strings.language(): string
	return current
end

-- 지금 언어 → 한국어 → 키 순서로 찾는다(번역이 빠져도 빈칸이 되지 않게)
function Strings.get(key: string): string
	return tables[current][key] or ko[key] or key
end

function Strings.getIn(language: string, key: string): string
	local t = tables[language] or ko
	return t[key] or ko[key] or key
end

-- 서버가 만드는 월드 표지판처럼 모두가 같이 보는 글: "한국어 / English"
function Strings.bilingual(key: string): string
	local a, b = Strings.getIn("ko", key), Strings.getIn("en", key)
	return if a == b then a else a .. " / " .. b
end

function Strings.has(key: string): boolean
	return ko[key] ~= nil
end

function Strings.format(key: string, args: { [string]: any }?): string
	local text = Strings.get(key)
	if args == nil then
		return text
	end
	return (
		text:gsub("{(%w+)}", function(name)
			local value = args[name]
			if value == nil then
				return "{" .. name .. "}"
			end
			return tostring(value)
		end)
	)
end

-- 한 언어의 전체 표(기본 한국어)
function Strings.all(language: string?): { [string]: string }
	return table.clone(tables[language or "ko"] or ko)
end

return Strings
