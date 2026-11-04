--!strict
--[[
	게임 안 문구 표: 한국어(ko, 기준) + 영어(en). {name} 자리표시는 Strings.format 으로 채운다.
	클라이언트가 접속할 때 LocalizationService 로캘을 보고 Strings.setLanguage 를 부른다(설정 버튼으로 바꿀 수 있음).
	서버 알림은 키만 보내고 글은 각 클라이언트가 자기 언어로 만든다. 월드 표지판은 Strings.bilingual.
	규칙: 다른 회사의 게임·브랜드 이름을 쓰지 않는다. 회사 표기는 StarRoad.
]]

local ko: { [string]: string } = {
	["game.title"] = "별가루 청소단",
	["game.studio"] = "StarRoad 게임개발센터",

	-- 아이템
	["item.stardust"] = "별가루",
	["item.shiny_dust"] = "반짝 별가루",
	["item.scrap_can"] = "깡통 잔해",
	["item.bolt_bundle"] = "볼트 뭉치",
	["item.lost_robot"] = "길 잃은 꼬마 로봇",
	["item.frost_shard"] = "서리 결정",
	["item.snow_pebble"] = "눈송이 조약돌",
	["item.antenna"] = "부서진 안테나",
	["item.comet_seed"] = "혜성 씨앗",
	["item.ember_crystal"] = "노을 수정",
	["item.lava_marble"] = "용암 구슬",
	["item.solar_panel"] = "고장 난 태양판",
	["item.star_whale_scale"] = "별고래 비늘",
	["item.giant_fragment"] = "거대 잔해 조각",

	-- 배
	["ship.sparrow"] = "참새호",
	["ship.bunny"] = "토끼호",
	["ship.bear"] = "곰돌이호",
	["ship.whale"] = "고래호",
	["ship.comet"] = "혜성호",

	-- 업그레이드
	["upgrade.radius"] = "흡입 반경",
	["upgrade.capacity"] = "탱크 용량",
	["upgrade.power"] = "흡입 힘",

	-- 행성
	["zone.meadow"] = "풀빛 행성",
	["zone.frost"] = "서리 행성",
	["zone.ember"] = "노을 행성",

	-- 결제(가격은 예시 데이터)
	["pass.auto_sell"] = "자동 판매",
	["pass.auto_sell.desc"] = "탱크가 가득 차면 어디서든 자동으로 팔아요.",
	["pass.double_tank"] = "탱크 2배",
	["pass.double_tank.desc"] = "모든 배의 탱크 용량이 2배가 돼요.",
	["pass.vip"] = "VIP 꾸미기",
	["pass.vip.desc"] = "배 꼬리 빛 색 3종과 VIP 이름표. 능력치는 같아요.",
	["product.boost"] = "흡입 부스트 30분",
	["product.boost.desc"] = "30분 동안 흡입 속도 2배.",
	["product.credits_small"] = "크레딧 팩 (소)",
	["product.credits_small.desc"] = "1,000 크레딧. 순위표에는 들어가지 않아요.",
	["product.credits_large"] = "크레딧 팩 (대)",
	["product.credits_large.desc"] = "5,000 크레딧. 순위표에는 들어가지 않아요.",
	["shop.example_price"] = "R$ {price} (예시 가격)",
	["shop.not_ready"] = "준비 중",
	["shop.confirm"] = "정말 살까요? 한 번 더 누르면 결제 창이 열려요.",
	["shop.owned"] = "보유 중",
	["shop.disabled"] = "결정 대기",
	["pass.comfort"] = "편의 패스",
	["pass.comfort.desc"] = "다 채운 의뢰와 10분 상자를 저절로 받아요. 받는 양은 같아요.",
	["msg.auto_claimed"] = "편의 패스: {credits} 크레딧을 저절로 받았어요",
	["msg.premium_daily"] = "Premium 회원 출석 자동 받기: {streak}일째 {credits} 크레딧",
	["trail.premium"] = "Premium 별빛",
	["ui.trail_locked.premium"] = "Roblox Premium 회원 전용(외형만)",

	-- 튜토리얼
	["tut.launch"] = "'출발' 버튼을 눌러 우주선에 타요!",
	["tut.first_suck"] = "반짝이는 별가루 가까이 날아가서 흡입 버튼을 꾹 눌러요! ({progress}/{count})",
	["tut.fill_tank"] = "탱크를 가득 채워 봐요!",
	["tut.sell"] = "가운데 정거장 패드로 돌아가서 '판매'를 눌러요!",
	["tut.upgrade"] = "업그레이드 창에서 '흡입 힘'을 올려요. 첫 번은 무료!",
	["tut.big_item"] = "이제 깡통 잔해처럼 큰 물체도 빨아들일 수 있어요!",
	["tut.starmap"] = "성계 지도를 열어 다음 행성을 확인해요!",
	["tut.done"] = "청소단 견습 수료! 오늘의 의뢰도 확인해 봐요.",
	["tut.stage1"] = "빨아들이기",
	["tut.stage2"] = "팔고 강화하기",
	["tut.stage3"] = "탐험하기",
	["tut.stage_label"] = "{stage}/{stages}단계 · {name}",

	-- 의뢰
	["quest.collect"] = "아무거나 {target}개 빨아들이기",
	["quest.collectItem"] = "{item} {target}개 모으기",
	["quest.sell"] = "판매소에서 {target}번 팔기",
	["quest.earn"] = "크레딧 {target} 벌기",
	["quest.bossHit"] = "거대 잔해 {target}만큼 깎기",
	["quest.travel"] = "행성 사이를 {target}번 워프하기",

	-- 알림
	["msg.sold"] = "{count}개 팔아서 {credits} 크레딧!",
	["msg.autosold"] = "자동 판매: {count}개, {credits} 크레딧",
	["msg.discovery"] = "새 발견! {item} (+{credits} 크레딧)",
	["msg.tank_full"] = "탱크가 가득 찼어요! 정거장 패드에서 팔아요.",
	["msg.too_big"] = "너무 커요! 흡입 힘을 올려야 해요.",
	["msg.upgraded"] = "{axis} {level}단계!",
	["msg.ship_bought"] = "{ship} 출고 완료!",
	["msg.ship_equipped"] = "{ship}로 바꿨어요.",
	["msg.zone_unlocked"] = "{zone} 항로가 열렸어요!",
	["msg.warped"] = "{zone} 도착!",
	["msg.daily"] = "{streak}일째 출석 보상: {credits} 크레딧",
	["msg.stage_reward"] = "튜토리얼 {stage}단계 완료! +{credits} 크레딧",
	["msg.trail_unlocked"] = "새 꼬리 빛 '{trail}'을(를) 얻었어요! 상점에서 바꿀 수 있어요.",
	["msg.invite_joined"] = "친구 초대로 왔어요! 꼬리 빛 '{trail}'을(를) 얻었어요.",
	["msg.invite_thanks"] = "초대한 친구가 왔어요! 꼬리 빛 '{trail}'을(를) 얻었어요.",
	["msg.quest_done"] = "의뢰 완료! 보상을 받으세요.",
	["msg.quest_claimed"] = "의뢰 보상 {credits} 크레딧",
	["msg.playtime"] = "오늘의 비행 상자: {credits} 크레딧",
	["msg.boss_appear"] = "떠돌이 거대 잔해가 {zone}에 나타났어요! 다 같이 빨아들여요!",
	["msg.boss_defeated"] = "거대 잔해 청소 성공! 조각이 쏟아져요!",
	["msg.boss_expired"] = "거대 잔해가 멀리 떠내려갔어요. 참가 보상을 받았어요.",
	["msg.boss_reward"] = "거대 잔해 보상: {credits} 크레딧",
	["msg.purchase_thanks"] = "구매해 주셔서 고마워요!",
	["msg.boost_on"] = "흡입 부스트 켜짐!",
	["msg.trail"] = "꼬리 빛을 바꿨어요.",
	["msg.data_error"] = "데이터를 불러오지 못했어요. 잠시 후 다시 들어와 주세요.",

	-- 오류(사유 코드)
	["err.no_credits"] = "크레딧이 모자라요.",
	["err.max_level"] = "이미 최고 단계예요.",
	["err.ship_cap"] = "더 큰 배가 있어야 더 올릴 수 있어요.",
	["err.owned"] = "이미 가지고 있어요.",
	["err.not_owned"] = "아직 없는 배예요.",
	["err.requires_ship"] = "앞 단계 배가 먼저 필요해요.",
	["err.requires_zone"] = "앞 행성을 먼저 열어야 해요.",
	["err.locked"] = "아직 잠긴 행성이에요.",
	["err.unlocked"] = "이미 열린 행성이에요.",
	["err.same_zone"] = "지금 있는 행성이에요.",
	["err.not_at_pad"] = "정거장 패드 가까이에서 팔 수 있어요.",
	["err.empty"] = "탱크가 비어 있어요.",
	["err.rate_limited"] = "조금 천천히 눌러 주세요.",
	["err.not_vip"] = "VIP 꾸미기 패스가 필요해요.",
	["err.generic"] = "지금은 할 수 없어요.",
	["err.unknown_axis"] = "알 수 없는 업그레이드예요.",
	["err.unknown_ship"] = "알 수 없는 배예요.",
	["err.unknown_zone"] = "알 수 없는 행성이에요.",

	-- UI
	["ui.launch"] = "출발",
	["ui.board"] = "탑승",
	["ui.suck"] = "흡입",
	["ui.sell"] = "판매",
	["ui.upgrades"] = "업그레이드",
	["ui.shipyard"] = "조선소",
	["ui.starmap"] = "성계 지도",
	["ui.daily"] = "오늘",
	["ui.book"] = "수집 노트",
	["ui.shop"] = "상점",
	["ui.invite"] = "친구 초대",
	["ui.close"] = "닫기",
	["ui.buy"] = "사기",
	["ui.equip"] = "타기",
	["ui.equipped"] = "탑승 중",
	["ui.unlock"] = "항로 열기",
	["ui.warp"] = "워프",
	["ui.here"] = "여기",
	["ui.claim"] = "받기",
	["ui.claimed"] = "받음",
	["ui.skip_tutorial"] = "튜토리얼 건너뛰기",
	["ui.credits"] = "크레딧",
	["ui.tank"] = "탱크",
	["ui.pve_zone"] = "안전 구역",
	["ui.featured"] = "오늘의 별똥별 행성 +25%",
	["ui.friend_bonus"] = "친구 보너스 +10%",
	["ui.boost"] = "부스트",
	["ui.daily_login"] = "출석 보상",
	["ui.daily_quests"] = "오늘의 의뢰",
	["ui.playtime"] = "오늘의 비행 10분",
	["ui.leaderboard"] = "누적 크레딧 순위",
	["ui.level"] = "단계",
	["ui.requires_tier"] = "필요한 배 등급 {tier}",
	["ui.undiscovered"] = "???",
	["ui.trail"] = "꼬리 빛",
	["ui.boss"] = "떠돌이 거대 잔해",
	["ui.free"] = "무료!",
	["trail.default"] = "기본 흰빛",
	["trail.gold"] = "황금빛",
	["trail.aurora"] = "오로라빛",
	["trail.rose"] = "장밋빛",
	["trail.explorer"] = "탐험가 푸른빛",
	["trail.friend"] = "우정 노을빛",
	["ui.stats"] = "속도 {speed} · 반경 {radius} · 탱크 {capacity} · 힘 {power}",
	["ui.discovered"] = "발견 {found} / {total}",
	["ui.streak"] = "{streak}일째 보상: {credits} 크레딧",
	["ui.playtime_progress"] = "{minutes} / {goal}분",
	["ui.example_note"] = "가격은 예시 데이터예요. 결제는 Roblox 결제 창에서 한 번 더 확인해요.",
	["ui.vip_only"] = "VIP 꾸미기 패스가 있으면 고를 수 있어요.",
	["ui.trail_locked.explorer"] = "튜토리얼을 끝까지 하면 열려요",
	["ui.trail_locked.friend"] = "친구를 초대해서 같이 놀면 열려요",
	["ui.trail_locked.vip"] = "VIP 꾸미기 패스",
	["ui.daily_tomorrow"] = "내일 또 오면: {credits} 크레딧",
	["ui.language"] = "English",
	["ui.notice"] = "이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.",

	-- 버튼 상태(Game/Ui/ButtonState): 색을 못 봐도 글자로 구분된다
	["btn.cost"] = "{cost} 크레딧",
	["btn.free"] = "무료!",
	["btn.short"] = "{need} 모자라요",
	["btn.cooldown"] = "잠깐…",
	["btn.maxed"] = "최고 단계",
	["btn.owned"] = "가지고 있어요",
	["btn.opened"] = "열렸어요",
	["btn.need_ship"] = "더 큰 배 필요",
	["btn.need_tier"] = "배 등급 {tier} 필요",
	["btn.need_prev_ship"] = "앞 배 먼저",
	["btn.need_prev_zone"] = "앞 행성 먼저",
	["btn.locked"] = "잠겨 있어요",
	["btn.claim"] = "받기!",
	["btn.claimed"] = "받았어요",
	["btn.progress"] = "{progress} / {target}",
	["btn.wait"] = "아직이에요",
	["btn.suck_board"] = "타야 해요",
	["btn.suck_full"] = "가득!",
	["btn.suck_on"] = "흡입 중",

	-- 다음 목표(Game/NextGoal) · HUD 오늘 패널 · 복귀 안내(Game/Retention)
	["goal.claim"] = "선물을 받아요! (오늘 창)",
	["goal.next_zone"] = "다음 목표: {zone} 항로 {cost}",
	["goal.next_upgrade"] = "다음 목표: {axis} {cost}",
	["goal.next_ship"] = "다음 목표: {ship} {cost}",
	["goal.badge"] = "다음 배지: {goalText}",
	["goal.done"] = "모든 목표 완료! 친구와 거대 잔해를 청소해요",
	["goal.ready"] = "지금 살 수 있어요!",
	["panel.title"] = "오늘",
	["panel.login"] = "{streak}일째 출석",
	["panel.playtime"] = "{goal}분 비행 상자",
	["welcome.title"] = "다시 왔네요!",
	["welcome.days"] = "{days}일 만이에요. 보고 싶었어요!",
	["welcome.streak_kept"] = "출석 {streak}일째가 이어져요!",
	["welcome.streak_new"] = "오늘부터 출석 1일째!",
	["welcome.login"] = "출석 선물: {credits} 크레딧",
	["welcome.quests"] = "오늘의 의뢰 {count}개가 새로 왔어요",
	["welcome.featured"] = "오늘의 별똥별 행성: {zone}",
	["welcome.ok"] = "좋아요!",

	-- 청소 배지(작은 목표, Config/Progression.MILESTONES)
	["goal.collect"] = "{target}개 빨아들이기",
	["goal.sales"] = "{target}번 팔기",
	["goal.earn"] = "크레딧 {target} 벌기",
	["goal.discover"] = "{target}종류 발견하기",
	["goal.upgrades"] = "업그레이드 {target}번",
	["msg.milestone"] = "청소 배지! {goalText} (+{credits} 크레딧)",

	-- 첫 3분 온보딩 한 줄(Game/Ui/Onboarding, 한국어 16자 이하)
	["onb.launch"] = "출발을 눌러요!",
	["onb.suck"] = "흡입 버튼을 꾹!",
	["onb.fly_close"] = "반짝이 쪽으로 가요!",
	["onb.fill"] = "탱크를 꽉 채워요!",
	["onb.go_pad"] = "노란 패드로 가요!",
	["onb.sell"] = "판매를 눌러요!",
	["onb.open_upgrades"] = "업그레이드를 눌러요!",
	["onb.buy_power"] = "흡입 힘은 무료!",
	["onb.big"] = "큰 깡통도 빨아요!",
	["onb.starmap"] = "성계 지도를 눌러요!",
	["onb.claim"] = "선물을 받아요!",
}

-- English. Every key in ko must exist here with the same {placeholders} (Text.spec checks it).
local en: { [string]: string } = {
	["game.title"] = "Stardust Cleanup Crew",
	["game.studio"] = "StarRoad Game Dev Center",

	["item.stardust"] = "Stardust",
	["item.shiny_dust"] = "Shiny Stardust",
	["item.scrap_can"] = "Scrap Can",
	["item.bolt_bundle"] = "Bolt Bundle",
	["item.lost_robot"] = "Lost Little Robot",
	["item.frost_shard"] = "Frost Shard",
	["item.snow_pebble"] = "Snow Pebble",
	["item.antenna"] = "Broken Antenna",
	["item.comet_seed"] = "Comet Seed",
	["item.ember_crystal"] = "Sunset Crystal",
	["item.lava_marble"] = "Lava Marble",
	["item.solar_panel"] = "Broken Solar Panel",
	["item.star_whale_scale"] = "Star Whale Scale",
	["item.giant_fragment"] = "Giant Debris Chunk",

	["ship.sparrow"] = "Sparrow",
	["ship.bunny"] = "Bunny",
	["ship.bear"] = "Teddy",
	["ship.whale"] = "Whale",
	["ship.comet"] = "Comet",

	["upgrade.radius"] = "Suction Radius",
	["upgrade.capacity"] = "Tank Size",
	["upgrade.power"] = "Suction Power",

	["zone.meadow"] = "Meadow Planet",
	["zone.frost"] = "Frost Planet",
	["zone.ember"] = "Sunset Planet",

	["pass.auto_sell"] = "Auto Sell",
	["pass.auto_sell.desc"] = "Sells automatically anywhere when your tank is full.",
	["pass.double_tank"] = "Double Tank",
	["pass.double_tank.desc"] = "Every ship's tank holds twice as much.",
	["pass.vip"] = "VIP Style",
	["pass.vip.desc"] = "3 trail colors and a VIP name tag. Stats stay the same.",
	["product.boost"] = "Suction Boost 30 min",
	["product.boost.desc"] = "Suck things up twice as fast for 30 minutes.",
	["product.credits_small"] = "Credit Pack (S)",
	["product.credits_small.desc"] = "1,000 credits. Not counted on the leaderboard.",
	["product.credits_large"] = "Credit Pack (L)",
	["product.credits_large.desc"] = "5,000 credits. Not counted on the leaderboard.",
	["shop.example_price"] = "R$ {price} (example price)",
	["shop.not_ready"] = "Coming soon",
	["shop.confirm"] = "Are you sure? Tap again to open the Roblox purchase window.",
	["shop.owned"] = "Owned",
	["shop.disabled"] = "On hold",
	["pass.comfort"] = "Comfort Pass",
	["pass.comfort.desc"] = "Finished jobs and the 10-minute box are claimed for you. Same rewards.",
	["msg.auto_claimed"] = "Comfort Pass: claimed {credits} credits for you",
	["msg.premium_daily"] = "Premium auto login reward: day {streak}, {credits} credits",
	["trail.premium"] = "Premium Starlight",
	["ui.trail_locked.premium"] = "Roblox Premium members only (looks only)",

	["tut.launch"] = "Tap 'Launch' to hop into your ship!",
	["tut.first_suck"] = "Fly close to the sparkly stardust and hold the Suck button! ({progress}/{count})",
	["tut.fill_tank"] = "Fill your tank all the way!",
	["tut.sell"] = "Go back to the station pad in the middle and tap 'Sell'!",
	["tut.upgrade"] = "Open Upgrades and raise 'Suction Power'. The first one is free!",
	["tut.big_item"] = "Now you can suck up bigger things like scrap cans!",
	["tut.starmap"] = "Open the Star Map to see the next planet!",
	["tut.done"] = "Cleanup trainee graduated! Check today's jobs too.",
	["tut.stage1"] = "Suck it up",
	["tut.stage2"] = "Sell and upgrade",
	["tut.stage3"] = "Explore",
	["tut.stage_label"] = "Stage {stage}/{stages} · {name}",

	["quest.collect"] = "Suck up {target} things",
	["quest.collectItem"] = "Collect {target} {item}",
	["quest.sell"] = "Sell {target} times at a station",
	["quest.earn"] = "Earn {target} credits",
	["quest.bossHit"] = "Chip {target} off the giant debris",
	["quest.travel"] = "Warp between planets {target} times",

	["msg.sold"] = "Sold {count} for {credits} credits!",
	["msg.autosold"] = "Auto sell: {count} items, {credits} credits",
	["msg.discovery"] = "New find! {item} (+{credits} credits)",
	["msg.tank_full"] = "Your tank is full! Sell it at the station pad.",
	["msg.too_big"] = "Too big! Raise your Suction Power.",
	["msg.upgraded"] = "{axis} level {level}!",
	["msg.ship_bought"] = "{ship} is ready!",
	["msg.ship_equipped"] = "Switched to {ship}.",
	["msg.zone_unlocked"] = "Route to {zone} is open!",
	["msg.warped"] = "Arrived at {zone}!",
	["msg.daily"] = "Day {streak} login reward: {credits} credits",
	["msg.stage_reward"] = "Tutorial stage {stage} done! +{credits} credits",
	["msg.trail_unlocked"] = "New trail '{trail}' unlocked! Change it in the Shop.",
	["msg.invite_joined"] = "You came with a friend's invite! Trail '{trail}' unlocked.",
	["msg.invite_thanks"] = "Your invited friend is here! Trail '{trail}' unlocked.",
	["msg.quest_done"] = "Job done! Claim your reward.",
	["msg.quest_claimed"] = "Job reward: {credits} credits",
	["msg.playtime"] = "Today's flight box: {credits} credits",
	["msg.boss_appear"] = "A drifting giant debris appeared on {zone}! Let's suck it up together!",
	["msg.boss_defeated"] = "Giant debris cleaned up! Chunks are pouring out!",
	["msg.boss_expired"] = "The giant debris drifted away. You got a thank-you reward.",
	["msg.boss_reward"] = "Giant debris reward: {credits} credits",
	["msg.purchase_thanks"] = "Thank you for your purchase!",
	["msg.boost_on"] = "Suction boost on!",
	["msg.trail"] = "Trail changed.",
	["msg.data_error"] = "We couldn't load your data. Please come back in a moment.",

	["err.no_credits"] = "Not enough credits.",
	["err.max_level"] = "Already at the top level.",
	["err.ship_cap"] = "You need a bigger ship to go higher.",
	["err.owned"] = "You already have it.",
	["err.not_owned"] = "You don't have that ship yet.",
	["err.requires_ship"] = "You need the previous ship first.",
	["err.requires_zone"] = "Open the previous planet first.",
	["err.locked"] = "That planet is still locked.",
	["err.unlocked"] = "That planet is already open.",
	["err.same_zone"] = "You're already here.",
	["err.not_at_pad"] = "You can sell near a station pad.",
	["err.empty"] = "Your tank is empty.",
	["err.rate_limited"] = "Slow down a little, please.",
	["err.not_vip"] = "You need the VIP Style pass.",
	["err.generic"] = "You can't do that right now.",
	["err.unknown_axis"] = "Unknown upgrade.",
	["err.unknown_ship"] = "Unknown ship.",
	["err.unknown_zone"] = "Unknown planet.",

	["ui.launch"] = "Launch",
	["ui.board"] = "Board",
	["ui.suck"] = "Suck",
	["ui.sell"] = "Sell",
	["ui.upgrades"] = "Upgrades",
	["ui.shipyard"] = "Shipyard",
	["ui.starmap"] = "Star Map",
	["ui.daily"] = "Today",
	["ui.book"] = "Collection",
	["ui.shop"] = "Shop",
	["ui.invite"] = "Invite",
	["ui.close"] = "Close",
	["ui.buy"] = "Buy",
	["ui.equip"] = "Use",
	["ui.equipped"] = "In use",
	["ui.unlock"] = "Open route",
	["ui.warp"] = "Warp",
	["ui.here"] = "Here",
	["ui.claim"] = "Claim",
	["ui.claimed"] = "Claimed",
	["ui.skip_tutorial"] = "Skip tutorial",
	["ui.credits"] = "Credits",
	["ui.tank"] = "Tank",
	["ui.pve_zone"] = "Safe zone",
	["ui.featured"] = "Today's shooting-star planet +25%",
	["ui.friend_bonus"] = "Friend bonus +10%",
	["ui.boost"] = "Boost",
	["ui.daily_login"] = "Login reward",
	["ui.daily_quests"] = "Today's jobs",
	["ui.playtime"] = "Fly 10 minutes today",
	["ui.leaderboard"] = "Total credits ranking",
	["ui.level"] = "Level",
	["ui.requires_tier"] = "Needs ship tier {tier}",
	["ui.undiscovered"] = "???",
	["ui.trail"] = "Trail",
	["ui.boss"] = "Drifting Giant Debris",
	["ui.free"] = "Free!",
	["trail.default"] = "Plain White",
	["trail.gold"] = "Golden",
	["trail.aurora"] = "Aurora",
	["trail.rose"] = "Rose",
	["trail.explorer"] = "Explorer Blue",
	["trail.friend"] = "Friendship Sunset",
	["ui.stats"] = "Speed {speed} · Radius {radius} · Tank {capacity} · Power {power}",
	["ui.discovered"] = "Found {found} / {total}",
	["ui.streak"] = "Day {streak} reward: {credits} credits",
	["ui.playtime_progress"] = "{minutes} / {goal} min",
	["ui.example_note"] = "Prices are example data. You confirm again in the Roblox purchase window.",
	["ui.vip_only"] = "Available with the VIP Style pass.",
	["ui.trail_locked.explorer"] = "Unlocks when you finish the tutorial",
	["ui.trail_locked.friend"] = "Unlocks when you play with an invited friend",
	["ui.trail_locked.vip"] = "VIP Style pass",
	["ui.daily_tomorrow"] = "Come back tomorrow: {credits} credits",
	["ui.language"] = "한국어",
	["ui.notice"] = "This game is an original fan-made work and is not affiliated with any agency or artist.",

	["btn.cost"] = "{cost} credits",
	["btn.free"] = "Free!",
	["btn.short"] = "Need {need} more",
	["btn.cooldown"] = "Wait…",
	["btn.maxed"] = "Max level",
	["btn.owned"] = "You have it",
	["btn.opened"] = "Open",
	["btn.need_ship"] = "Needs a bigger ship",
	["btn.need_tier"] = "Needs ship tier {tier}",
	["btn.need_prev_ship"] = "Previous ship first",
	["btn.need_prev_zone"] = "Previous planet first",
	["btn.locked"] = "Locked",
	["btn.claim"] = "Claim!",
	["btn.claimed"] = "Claimed",
	["btn.progress"] = "{progress} / {target}",
	["btn.wait"] = "Not yet",
	["btn.suck_board"] = "Board first",
	["btn.suck_full"] = "Full!",
	["btn.suck_on"] = "Sucking",

	["goal.claim"] = "Claim your gifts! (Today)",
	["goal.next_zone"] = "Next: route to {zone} {cost}",
	["goal.next_upgrade"] = "Next: {axis} {cost}",
	["goal.next_ship"] = "Next: {ship} {cost}",
	["goal.badge"] = "Next badge: {goalText}",
	["goal.done"] = "All goals done! Clean the giant debris with friends",
	["goal.ready"] = "You can buy it now!",
	["panel.title"] = "Today",
	["panel.login"] = "Day {streak} login",
	["panel.playtime"] = "{goal}-minute flight box",
	["welcome.title"] = "Welcome back!",
	["welcome.days"] = "It's been {days} day(s). We missed you!",
	["welcome.streak_kept"] = "Your login streak continues: day {streak}!",
	["welcome.streak_new"] = "Login streak starts today: day 1!",
	["welcome.login"] = "Login gift: {credits} credits",
	["welcome.quests"] = "{count} new jobs are waiting today",
	["welcome.featured"] = "Today's shooting-star planet: {zone}",
	["welcome.ok"] = "Okay!",

	["goal.collect"] = "Suck up {target} things",
	["goal.sales"] = "Sell {target} times",
	["goal.earn"] = "Earn {target} credits",
	["goal.discover"] = "Discover {target} kinds",
	["goal.upgrades"] = "Upgrade {target} times",
	["msg.milestone"] = "Cleanup badge! {goalText} (+{credits} credits)",

	["onb.launch"] = "Tap Launch!",
	["onb.suck"] = "Hold the Suck button!",
	["onb.fly_close"] = "Fly to the sparkles!",
	["onb.fill"] = "Fill up your tank!",
	["onb.go_pad"] = "Go to the yellow pad!",
	["onb.sell"] = "Tap Sell!",
	["onb.open_upgrades"] = "Tap Upgrades!",
	["onb.buy_power"] = "Suction Power is free!",
	["onb.big"] = "Suck up a big can!",
	["onb.starmap"] = "Tap Star Map!",
	["onb.claim"] = "Claim your gifts!",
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
