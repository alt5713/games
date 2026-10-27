--!strict
--[[
	문자열 테이블 (한국어 + 영어). 키 체계:
	  b.*   건물 이름      t.*   연습생 이름     ui.*  UI 라벨
	  err.* 실패 사유      msg.* 알림           shop.* 상점
	{name} 형태의 자리표시자는 Strings.format 이 채운다.
	아동 이용자를 고려해 짧고 순한 표현을 쓴다.
]]

local Strings = {}

Strings.DEFAULT_LANGUAGE = "ko"
Strings.SUPPORTED = { "ko", "en" }

-- stylua: ignore
local tables: { [string]: { [string]: string } } = {
	ko = {
		["b.stage_practice"] = "연습실",
		["b.dropper_mic"] = "버스킹 마이크",
		["b.conveyor_basic"] = "응원 레일",
		["b.dropper_speaker"] = "스트리트 스피커",
		["b.upgrade_mirror"] = "전신 거울",
		["b.dropper_dance"] = "댄스 연습 매트",
		["b.stage_small_theater"] = "소극장",
		["b.dropper_lightstick"] = "응원봉 공방",
		["b.conveyor_led"] = "LED 레일",
		["b.dropper_ticket"] = "티켓 부스",
		["b.upgrade_sound"] = "음향 콘솔",
		["b.dropper_banner"] = "응원 현수막",
		["b.stage_concert_hall"] = "콘서트홀",
		["b.dropper_fanclub"] = "팬클럽 부스",
		["b.conveyor_moving"] = "무빙 워크",
		["b.dropper_broadcast"] = "중계 카메라",
		["b.upgrade_hologram"] = "홀로그램 연출",
		["b.stage_arena"] = "아레나",
		["b.dropper_goods"] = "굿즈 스토어",
		["b.conveyor_skyway"] = "스카이 레일",
		["b.dropper_worldtour"] = "투어 트럭",
		["b.upgrade_fireworks"] = "불꽃 연출",
		["b.stage_dome"] = "돔 공연장",
		["b.dropper_dome_screen"] = "대형 스크린",
		["b.upgrade_encore"] = "앙코르 함성",

		["t.dotori"] = "도토리",
		["t.mallang"] = "말랑",
		["t.bori"] = "보리",
		["t.kongi"] = "콩이",
		["t.saebyeok"] = "새벽별",
		["t.parangsae"] = "파랑새",
		["t.haessal"] = "햇살",
		["t.byeolttong"] = "별똥별",
		["t.noeul"] = "노을빛",
		["t.aurora"] = "오로라",
		["t.hyeseong"] = "혜성",
		["r.common"] = "일반",
		["r.rare"] = "희귀",
		["r.epic"] = "영웅",
		["r.legendary"] = "전설",
		["ui.pool.standard"] = "팬 뽑기",
		["ui.pool.lucky"] = "행운 뽑기 (희귀 이상 확정)",
		["ui.level"] = "Lv.{level}",
		["ui.power"] = "파워 {value}",

		["ui.fans"] = "팬",
		["ui.build"] = "건설",
		["ui.collect"] = "수집",
		["ui.collector"] = "팬 수집기",
		["ui.per_second"] = "{value}/초",
		["ui.rebirth"] = "리버스",
		["ui.rebirths"] = "리버스 {count}회",
		["ui.multiplier"] = "배수 x{value}",
		["ui.shop"] = "상점",
		["ui.trainees"] = "연습생",
		["ui.show"] = "공연",
		["ui.daily"] = "출석",
		["ui.close"] = "닫기",
		["ui.info"] = "정보",
		["ui.constructing"] = "건설 중: {name} ({time})",
		["ui.auto_collect_on"] = "자동 수집 중",
		["ui.draw"] = "뽑기 ({cost} 팬)",
		["ui.odds_title"] = "확률표 (공개)",
		["ui.lineup"] = "공연 멤버 {count}/{max}",
		["ui.perform"] = "공연 시작!",
		["ui.cooldown"] = "다음 공연까지 {time}",
		["ui.claim"] = "받기",
		["ui.claimed"] = "오늘 받음",
		["ui.day"] = "{day}일차",
		["ui.leaderboard"] = "누적 팬 랭킹",
		["ui.rebirth_confirm"] = "리버스하면 팬과 건물이 처음으로 돌아가고 배수가 x{next}로 올라가요. 연습생은 그대로예요.",
		["ui.rebirth_need"] = "리버스까지 {cost} 팬 필요",
		["ui.price_sample"] = "{price} R$ (예시)",
		["ui.price"] = "{price} R$",
		["ui.owned"] = "보유 중",
		["ui.premium_perk"] = "Premium 회원 보너스 +10% 팬",
		["ui.premium_get"] = "Premium 알아보기",
		["ui.notice"] = "이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.",
		["ui.joint_bonus"] = "합동 공연 보너스 +{percent}%",
		["ui.offline"] = "쉬는 동안 팬 {amount}명이 찾아왔어요!",
		["ui.info_body"] = "버튼 패드에 다가가 건설하고, 수집기에서 팬을 모아요. 연습생을 모아 공연을 열고, 친구와 함께 공연하면 보너스가 있어요. 유료 뽑기의 확률은 상점에 공개돼 있어요.",

		["err.unknown"] = "할 수 없는 동작이에요.",
		["err.owned"] = "이미 가지고 있어요.",
		["err.locked"] = "먼저 앞 단계를 지어 주세요.",
		["err.constructing"] = "다른 무대를 짓는 중이에요.",
		["err.funds"] = "팬이 조금 더 필요해요.",
		["err.rate_limited"] = "조금만 천천히 눌러 주세요.",
		["err.cooldown"] = "아직 쉬는 시간이에요.",
		["err.no_lineup"] = "공연 멤버를 한 명 이상 골라 주세요.",
		["err.already_claimed"] = "오늘 출석 보상은 이미 받았어요.",
		["err.rebirth_funds"] = "리버스하려면 팬이 더 필요해요.",

		["msg.construction_done"] = "건설 완료!",
		["msg.rebirth_done"] = "리버스 완료! 새 배수 x{value}",
		["msg.purchase_thanks"] = "구매해 주셔서 고마워요!",
		["msg.daily_claimed"] = "출석 보상 {amount} 팬을 받았어요!",
		["msg.session_goal"] = "함께 놀아줘서 고마워요! 보너스 {amount} 팬",
		["msg.friend_show"] = "친구 {name} 님이 공연했어요! 30초 안에 공연하면 합동 보너스!",
		["msg.show_done"] = "공연 성공! 팬 {amount}명 증가",
		["msg.new_trainee"] = "새 연습생 {name} 합류!",
		["msg.dupe_trainee"] = "{name} 레벨 업!",

		["shop.pass.double_fans"] = "팬 2배",
		["shop.pass.double_fans.desc"] = "모든 팬 획득량이 영구히 2배가 돼요.",
		["shop.pass.auto_collect"] = "자동 수집",
		["shop.pass.auto_collect.desc"] = "수집기에 들르지 않아도 팬이 바로 들어와요.",
		["shop.pass.vip_skin"] = "VIP 무대 스킨",
		["shop.pass.vip_skin.desc"] = "무대가 반짝이는 VIP 색으로 바뀌어요. (꾸미기 전용)",
		["shop.product.fans_small"] = "팬 묶음 (소)",
		["shop.product.fans_small.desc"] = "현재 초당 팬 10분치를 바로 받아요.",
		["shop.product.fans_large"] = "팬 묶음 (대)",
		["shop.product.fans_large.desc"] = "현재 초당 팬 1시간치를 바로 받아요.",
		["shop.product.build_boost"] = "즉시 건설",
		["shop.product.build_boost.desc"] = "짓고 있는 무대를 바로 완성해요.",
		["shop.product.lucky_draw"] = "행운 연습생 뽑기",
		["shop.product.lucky_draw.desc"] = "희귀 이상 연습생이 나오는 뽑기예요. 확률은 아래에 공개돼 있어요.",
		["shop.passes"] = "게임 패스",
		["shop.products"] = "아이템",
	},
	en = {
		["b.stage_practice"] = "Practice Room",
		["b.dropper_mic"] = "Busking Mic",
		["b.conveyor_basic"] = "Cheer Rail",
		["b.dropper_speaker"] = "Street Speaker",
		["b.upgrade_mirror"] = "Dance Mirror",
		["b.dropper_dance"] = "Dance Mat",
		["b.stage_small_theater"] = "Small Theater",
		["b.dropper_lightstick"] = "Lightstick Workshop",
		["b.conveyor_led"] = "LED Rail",
		["b.dropper_ticket"] = "Ticket Booth",
		["b.upgrade_sound"] = "Sound Console",
		["b.dropper_banner"] = "Cheer Banner",
		["b.stage_concert_hall"] = "Concert Hall",
		["b.dropper_fanclub"] = "Fan Club Booth",
		["b.conveyor_moving"] = "Moving Walkway",
		["b.dropper_broadcast"] = "Broadcast Camera",
		["b.upgrade_hologram"] = "Hologram FX",
		["b.stage_arena"] = "Arena",
		["b.dropper_goods"] = "Merch Store",
		["b.conveyor_skyway"] = "Sky Rail",
		["b.dropper_worldtour"] = "Tour Truck",
		["b.upgrade_fireworks"] = "Fireworks FX",
		["b.stage_dome"] = "Dome Stadium",
		["b.dropper_dome_screen"] = "Giant Screen",
		["b.upgrade_encore"] = "Encore Roar",

		["t.dotori"] = "Acorn",
		["t.mallang"] = "Squishy",
		["t.bori"] = "Barley",
		["t.kongi"] = "Bean",
		["t.saebyeok"] = "Dawn Star",
		["t.parangsae"] = "Bluebird",
		["t.haessal"] = "Sunbeam",
		["t.byeolttong"] = "Shooting Star",
		["t.noeul"] = "Sunset Glow",
		["t.aurora"] = "Aurora",
		["t.hyeseong"] = "Comet",
		["r.common"] = "Common",
		["r.rare"] = "Rare",
		["r.epic"] = "Epic",
		["r.legendary"] = "Legendary",
		["ui.pool.standard"] = "Fan Draw",
		["ui.pool.lucky"] = "Lucky Draw (Rare or better)",
		["ui.level"] = "Lv.{level}",
		["ui.power"] = "Power {value}",

		["ui.fans"] = "Fans",
		["ui.build"] = "Build",
		["ui.collect"] = "Collect",
		["ui.collector"] = "Fan Collector",
		["ui.per_second"] = "{value}/s",
		["ui.rebirth"] = "Rebirth",
		["ui.rebirths"] = "Rebirths {count}",
		["ui.multiplier"] = "Boost x{value}",
		["ui.shop"] = "Shop",
		["ui.trainees"] = "Trainees",
		["ui.show"] = "Show",
		["ui.daily"] = "Daily",
		["ui.close"] = "Close",
		["ui.info"] = "Info",
		["ui.constructing"] = "Building: {name} ({time})",
		["ui.auto_collect_on"] = "Auto-collect on",
		["ui.draw"] = "Draw ({cost} fans)",
		["ui.odds_title"] = "Drop rates",
		["ui.lineup"] = "Show lineup {count}/{max}",
		["ui.perform"] = "Start show!",
		["ui.cooldown"] = "Next show in {time}",
		["ui.claim"] = "Claim",
		["ui.claimed"] = "Claimed today",
		["ui.day"] = "Day {day}",
		["ui.leaderboard"] = "Top Total Fans",
		["ui.rebirth_confirm"] = "Rebirth resets fans and buildings and raises your boost to x{next}. You keep your trainees.",
		["ui.rebirth_need"] = "Need {cost} fans to rebirth",
		["ui.price_sample"] = "{price} R$ (sample)",
		["ui.price"] = "{price} R$",
		["ui.owned"] = "Owned",
		["ui.premium_perk"] = "Premium bonus +10% fans",
		["ui.premium_get"] = "About Premium",
		["ui.notice"] = "This is an original fan-made game. It is not affiliated with any agency or artist.",
		["ui.joint_bonus"] = "Joint show bonus +{percent}%",
		["ui.offline"] = "{amount} fans visited while you were away!",
		["ui.info_body"] = "Walk up to the button pads to build and collect fans at the collector. Gather trainees to hold shows, and perform with friends for a bonus. Paid draw rates are shown in the shop.",

		["err.unknown"] = "You can't do that.",
		["err.owned"] = "You already have it.",
		["err.locked"] = "Build the previous step first.",
		["err.constructing"] = "Another stage is being built.",
		["err.funds"] = "You need a few more fans.",
		["err.rate_limited"] = "Slow down a little!",
		["err.cooldown"] = "Still on break.",
		["err.no_lineup"] = "Pick at least one member for the show.",
		["err.already_claimed"] = "You already claimed today's reward.",
		["err.rebirth_funds"] = "You need more fans to rebirth.",

		["msg.construction_done"] = "Construction complete!",
		["msg.rebirth_done"] = "Rebirth complete! New boost x{value}",
		["msg.purchase_thanks"] = "Thank you for your purchase!",
		["msg.daily_claimed"] = "You got {amount} fans for checking in!",
		["msg.session_goal"] = "Thanks for playing! Bonus {amount} fans",
		["msg.friend_show"] = "Your friend {name} just performed! Perform within 30s for a joint bonus!",
		["msg.show_done"] = "Great show! +{amount} fans",
		["msg.new_trainee"] = "{name} joined your team!",
		["msg.dupe_trainee"] = "{name} leveled up!",

		["shop.pass.double_fans"] = "2x Fans",
		["shop.pass.double_fans.desc"] = "Earn twice the fans, forever.",
		["shop.pass.auto_collect"] = "Auto Collect",
		["shop.pass.auto_collect.desc"] = "Fans go straight to you without visiting the collector.",
		["shop.pass.vip_skin"] = "VIP Stage Skin",
		["shop.pass.vip_skin.desc"] = "A sparkly VIP color for your stage. (Cosmetic only)",
		["shop.product.fans_small"] = "Fan Pack (S)",
		["shop.product.fans_small.desc"] = "Get 10 minutes of your current income now.",
		["shop.product.fans_large"] = "Fan Pack (L)",
		["shop.product.fans_large.desc"] = "Get 1 hour of your current income now.",
		["shop.product.build_boost"] = "Instant Build",
		["shop.product.build_boost.desc"] = "Finish the stage under construction right away.",
		["shop.product.lucky_draw"] = "Lucky Trainee Draw",
		["shop.product.lucky_draw.desc"] = "A draw with Rare or better trainees only. Rates are shown below.",
		["shop.passes"] = "Game Passes",
		["shop.products"] = "Items",
	},
}

Strings.tables = tables

function Strings.normalizeLanguage(localeId: string?): string
	if localeId == nil then
		return Strings.DEFAULT_LANGUAGE
	end
	local lang = string.lower(string.sub(localeId, 1, 2))
	if tables[lang] then
		return lang
	end
	return "en"
end

function Strings.get(key: string, language: string?): string
	local lang = language or Strings.DEFAULT_LANGUAGE
	local value = (tables[lang] and tables[lang][key]) or tables[Strings.DEFAULT_LANGUAGE][key]
	return value or key
end

function Strings.format(key: string, language: string?, args: { [string]: any }?): string
	local text = Strings.get(key, language)
	if args then
		text = text:gsub("{(%w+)}", function(name)
			local value = args[name]
			return if value == nil then "{" .. name .. "}" else tostring(value)
		end)
	end
	return text
end

return Strings
