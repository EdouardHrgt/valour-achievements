-- Mod texts (English, French, Russian, Chinese). VMF picks the game's
-- language, and falls back to English if a translation is missing (e.g. test texts).
local mod = get_mod("frames_of_valour")
local config = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_defs")

local all_texts = {
	language = {
		en = "Mod language",
		fr = "Langue du mod",
		ru = "Язык мода",
		zh = "模组语言",
	},
	language_description = {
		en = "Language of Valour Achievements texts (achievements, chat, book). English by default; \"Game language\" follows your game settings.",
		fr = "Langue des textes de Valour Achievements (succès, chat, livre). Anglais par défaut ; « Langue du jeu » suit les réglages du jeu.",
		ru = "Язык текстов Valour Achievements (достижения, чат, книга). По умолчанию английский; «Язык игры» следует настройкам игры.",
		zh = "Valour Achievements 文本（成就、聊天、成就书）的语言。默认英语；“游戏语言”跟随游戏设置。",
	},
	-- Language names: always written in their own language.
	language_en = { en = "English" },
	language_fr = { en = "Français" },
	language_ru = { en = "Русский" },
	language_zh = { en = "中文" },
	language_auto = {
		en = "Game language",
		fr = "Langue du jeu",
		ru = "Язык игры",
		zh = "游戏语言",
	},
	mod_description = {
		en = "21 new achievements (63 tiers), each tier unlocks an exclusive portrait frame. They count in campaign missions and ranked Weaves; Versus, Chaos Wastes and Quick Play Weaves are not covered. See the Valour Achievements tab of the Achievements book, or type /valour in chat.",
		fr = "21 nouveaux succès (63 paliers), chaque palier débloque un cadre de portrait exclusif. Ils comptent en missions de campagne et en Weaves classées ; Versus, Chaos Wastes et Weaves en partie rapide ne sont pas couverts. Voir l'onglet Valour Achievements du livre des succès, ou tapez /valour dans le chat.",
		ru = "21 новое достижение (63 ступени), каждая ступень открывает уникальную рамку портрета. Они учитываются в миссиях кампании и рейтинговых Weaves; Versus, Chaos Wastes и Weaves в быстрой игре не учитываются. Смотрите вкладку Valour Achievements в книге достижений или введите /valour в чате.",
		zh = "21 个新成就（63 个等级），每个等级解锁一个专属头像框。在战役任务和排位 Weaves 中计入；不包括 Versus、Chaos Wastes 和快速游戏 Weaves。请查看成就书中的 Valour Achievements 标签页，或在聊天中输入 /valour。",
	},
	hide_level = {
		en = "Hide player level on portraits (recommended)",
		fr = "Masquer le niveau des joueurs sur les portraits (recommandé)",
		ru = "Скрыть уровень игроков на портретах (рекомендуется)",
		zh = "隐藏头像上的玩家等级（推荐）",
	},
	hide_level_description = {
		en = "Removes the level number shown at the bottom of every portrait in the HUD and the Tab player list, so it does not cover the frames.",
		fr = "Retire le chiffre de niveau affiché en bas des portraits du HUD et de la liste des joueurs (Tab), pour qu'il ne cache pas les cadres.",
		ru = "Убирает номер уровня внизу каждого портрета в интерфейсе и в списке игроков (Tab), чтобы он не закрывал рамки.",
		zh = "移除界面和玩家列表（Tab）中每个头像底部的等级数字，以免遮挡头像框。",
	},
	frame_none = {
		en = "None (game frame)",
		fr = "Aucun (cadre du jeu)",
		ru = "Нет (рамка игры)",
		zh = "无（游戏头像框）",
	},
	command_description = {
		en = "Show Valour Achievements and your progress.",
		fr = "Affiche les succès Valour et leur progression.",
		ru = "Показать достижения Valour и ваш прогресс.",
		zh = "显示 Valour 成就及你的进度。",
	},
	msg_unlocked = {
		en = "Achievement unlocked: %s! Claim your new portrait frame in the Achievements book.",
		fr = "Succès débloqué : %s ! Réclamez votre nouveau cadre dans le livre des succès.",
		ru = "Достижение получено: %s! Заберите новую рамку портрета в книге достижений.",
		zh = "成就解锁：%s！请在成就书中领取你的新头像框。",
	},
	msg_locked = {
		en = "This frame is still locked: %s",
		fr = "Ce cadre n'est pas encore débloqué : %s",
		ru = "Эта рамка ещё не открыта: %s",
		zh = "该头像框尚未解锁：%s",
	},
	msg_header = {
		en = "Valour Achievements:",
		fr = "Valour Achievements - succès :",
		ru = "Valour Achievements — достижения:",
		zh = "Valour Achievements 成就：",
	},
	msg_this_mission = {
		en = "this mission",
		fr = "cette mission",
		ru = "эта миссия",
		zh = "本次任务",
	},
	msg_series_line = {
		en = "%s - tier %d/%d - %s",
		fr = "%s - palier %d/%d - %s",
		ru = "%s - ступень %d/%d - %s",
		zh = "%s - 等级 %d/%d - %s",
	},
	msg_series_next = {
		en = "next: %s (%s)",
		fr = "prochain : %s (%s)",
		ru = "далее: %s (%s)",
		zh = "下一个：%s（%s）",
	},
	msg_series_done = {
		en = "complete!",
		fr = "terminée !",
		ru = "выполнено!",
		zh = "已完成！",
	},
	msg_debug_scale = {
		en = "TEST MODE: targets multiplied by %s (debug_target_scale).",
		fr = "MODE TEST : seuils multipliés par %s (debug_target_scale).",
	},
	list_command_description = {
		en = "List the game's portrait frames (optional filter). * = no inventory item, probably unused.",
		fr = "Liste les cadres de portrait du jeu (filtre facultatif). * = aucun objet d'inventaire, probablement inutilisé.",
	},
	msg_list_frames = {
		en = "%d frames found, %d marked * (no inventory item). Try one with /valour_preview <name>.",
		fr = "%d cadres trouvés, dont %d marqués * (aucun objet d'inventaire). Essaie-en un avec /valour_preview <nom>.",
	},
	msg_list_frames_log = {
		en = "Too many to show here: the full list is in the console log (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs). Add a filter, e.g. /valour_list_frames event",
		fr = "Trop nombreux pour le chat : la liste complète est dans le journal (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs). Ajoute un filtre, ex. /valour_list_frames event",
	},
	debug_kills_command_description = {
		en = "Toggle the kill diagnostic: every enemy type killed is written to the console log.",
		fr = "Active / désactive le diagnostic des kills : chaque type d'ennemi tué est écrit dans le journal.",
	},
	msg_debug_kills_on = {
		en = "Kill diagnostic ON: enemy types are written to the console log (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs).",
		fr = "Diagnostic des kills ACTIVÉ : les types d'ennemis sont écrits dans le journal (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs).",
	},
	msg_debug_kills_off = {
		en = "Kill diagnostic OFF.",
		fr = "Diagnostic des kills DÉSACTIVÉ.",
	},
	msg_debug_kill = {
		en = "[diagnostic] big enemy killed: %s (by %s)",
		fr = "[diagnostic] gros ennemi tué : %s (par %s)",
	},
	preview_command_description = {
		en = "Preview any portrait frame on yourself. No argument = back to normal.",
		fr = "Affiche n'importe quel cadre sur ton portrait. Sans argument = retour à la normale.",
	},
	msg_preview_on = {
		en = "Preview: %s (type /valour_preview to stop).",
		fr = "Aperçu : %s (tape /valour_preview pour arrêter).",
	},
	msg_preview_off = {
		en = "Preview stopped.",
		fr = "Aperçu arrêté.",
	},
	msg_preview_unknown = {
		en = "Unknown frame: %s",
		fr = "Cadre inconnu : %s",
	},
	book_category = {
		en = "Valour Achievements",
		fr = "Valour Achievements",
		ru = "Valour Achievements",
		zh = "Valour Achievements",
	},
	book_group_ons_info = {
		en = "How it works",
		fr = "Comment ça marche ?",
		ru = "Как это работает",
		zh = "规则说明",
	},
	ons_info_title = {
		en = "How it works",
		fr = "Comment ça marche ?",
		ru = "Как это работает",
		zh = "规则说明",
	},
	ons_info_desc = {
		en = "A win counts only if all of these are true. It also counts for the lower difficulties.",
		fr = "Une victoire ne compte que si tout ceci est vrai. Elle compte aussi pour les difficultés inférieures.",
		ru = "Победа засчитывается, только если выполнено всё это. Она засчитывается и для более низких уровней.",
		zh = "只有满足以下全部条件，胜利才会计入。胜利也计入更低的难度。",
	},
	ons_info_req_1 = {
		en = "RECOMMENDED: be in the lobby before the mission starts",
		fr = "RECOMMANDÉ : être dans le lobby avant le lancement de la partie",
		ru = "РЕКОМЕНДУЕТСЯ: быть в лобби до начала миссии",
		zh = "建议：在任务开始前进入大厅",
	},
	ons_info_req_2 = {
		en = "Beastmen Loader installed",
		fr = "Beastmen Loader installé",
		ru = "Установлен Beastmen Loader",
		zh = "已安装 Beastmen Loader",
	},
	ons_info_req_3 = {
		en = "Real mission end (/win doesn't count)",
		fr = "Vraie fin de mission (/win ne compte pas)",
		ru = "Настоящее завершение миссии (/win не считается)",
		zh = "真正完成任务（/win 不计入）",
	},
	ons_info_req_4 = {
		en = "Mission of at least 9 minutes",
		fr = "Mission d'au moins 9 minutes",
		ru = "Миссия длится не менее 9 минут",
		zh = "任务时长至少 9 分钟",
	},
	ons_info_req_5 = {
		en = "At least 1000 enemies killed by the team",
		fr = "Au moins 1000 ennemis tués par l'équipe",
		ru = "Команда убила не менее 1000 врагов",
		zh = "队伍至少击杀 1000 名敌人",
	},
	book_onslaught = {
		en = "Onslaught Vanquisher",
		fr = "Onslaught Vanquisher",
		ru = "Onslaught Vanquisher",
		zh = "Onslaught Vanquisher",
	},
	map_win_command_description = {
		en = "Test: mark a mission as won in an Onslaught difficulty.",
		fr = "Test : marque une mission comme gagnée dans une difficulté Onslaught.",
	},
	book_group_personal = {
		en = "Personal",
		fr = "Personnels",
		ru = "Личные",
		zh = "个人",
	},
	book_group_valour = {
		en = "Valour",
		fr = "Vaillance",
		ru = "Доблесть",
		zh = "英勇",
	},
	book_group_elites = {
		en = "Elites",
		fr = "Élites",
		ru = "Элита",
		zh = "精英",
	},
	book_group_team_run = {
		en = "Team (one mission)",
		fr = "Équipe (une mission)",
		ru = "Команда (одна миссия)",
		zh = "团队（单次任务）",
	},
	msg_debug_test = {
		en = "TEST MODE: lowered thresholds (debug_test_targets = true). /valour_reset confirm resets all progress.",
		fr = "MODE TEST : seuils réduits (debug_test_targets = true). /valour_reset confirm remet toute la progression à zéro.",
	},
	reset_command_description = {
		en = "TEST: reset all Valour Achievements progress (type /valour_reset confirm).",
		fr = "TEST : remet toute la progression Valour Achievements à zéro (taper /valour_reset confirm).",
	},
	msg_reset_confirm = {
		en = "This erases ALL Valour Achievements progress. Type /valour_reset confirm to do it.",
		fr = "Ceci efface TOUTE la progression Valour Achievements. Tape /valour_reset confirm pour le faire.",
	},
	msg_reset_done = {
		en = "Valour Achievements progress reset (Valorous Welcome kept).",
		fr = "Progression Valour Achievements remise à zéro (Accueil valeureux conservé).",
	},
	book_stats = {
		en = "Valour Stats",
		fr = "Valour Stats",
		ru = "Valour Stats",
		zh = "Valour Stats",
	},
	book_stats_combat = {
		en = "Combat",
		fr = "Combat",
		ru = "Бой",
		zh = "战斗",
	},
	book_stats_support = {
		en = "Team support",
		fr = "Soutien",
		ru = "Поддержка",
		zh = "团队支援",
	},
	book_stats_missions = {
		en = "Missions",
		fr = "Missions",
		ru = "Миссии",
		zh = "任务",
	},
	stat_name_melee = {
		en = "Melee kills",
		fr = "Kills au corps à corps",
		ru = "Убийства в ближнем бою",
		zh = "近战击杀",
	},
	stat_name_ranged = {
		en = "Ranged kills",
		fr = "Kills à distance",
		ru = "Убийства в дальнем бою",
		zh = "远程击杀",
	},
	stat_name_headshots = {
		en = "Headshots",
		fr = "Headshots",
		ru = "Попадания в голову",
		zh = "爆头",
	},
	stat_name_elites = {
		en = "Elites killed",
		fr = "Élites tués",
		ru = "Убито элитных врагов",
		zh = "击杀精英",
	},
	stat_name_specials = {
		en = "Specials killed",
		fr = "Spéciaux tués",
		ru = "Убито специалистов",
		zh = "击杀特殊敌人",
	},
	stat_name_monsters = {
		en = "Monsters killed",
		fr = "Monstres tués",
		ru = "Убито чудовищ",
		zh = "击杀怪物",
	},
	stat_name_lords = {
		en = "Lords defeated (team)",
		fr = "Seigneurs vaincus (équipe)",
		ru = "Побеждено лордов (команда)",
		zh = "击败领主（团队）",
	},
	stat_name_revives = {
		en = "Allies revived",
		fr = "Alliés relevés",
		ru = "Поднято союзников",
		zh = "救起队友",
	},
	stat_name_heal_given = {
		en = "Health restored to allies",
		fr = "PV rendus aux alliés",
		ru = "Восстановлено здоровья союзникам",
		zh = "为队友恢复的生命值",
	},
	stat_name_deaths = {
		en = "Deaths",
		fr = "Morts",
		ru = "Смерти",
		zh = "死亡次数",
	},
	stat_name_playtime = {
		en = "Time in missions",
		fr = "Temps en mission",
		ru = "Время в миссиях",
		zh = "任务时间",
	},
	stat_name_diff_hardest = {
		en = "Legend",
		fr = "Légende",
		ru = "Легенда",
		zh = "传奇",
	},
	stat_name_diff_cataclysm = {
		en = "C1",
		fr = "C1",
		ru = "C1",
		zh = "C1",
	},
	stat_name_diff_cataclysm_2 = {
		en = "Cataclysm 2",
		fr = "Cataclysme 2",
		ru = "Катаклизм 2",
		zh = "灾变 2",
	},
	stat_name_diff_ons_ons = { en = "C3DWONS", fr = "C3DWONS", ru = "C3DWONS", zh = "C3DWONS" },
	stat_name_diff_ons_onsplus = { en = "C3DWONS+", fr = "C3DWONS+", ru = "C3DWONS+", zh = "C3DWONS+" },
	stat_name_diff_ons_dutch = { en = "C3DWDUTCH", fr = "C3DWDUTCH", ru = "C3DWDUTCH", zh = "C3DWDUTCH" },
	stat_name_diff_cataclysm_3 = {
		en = "C3",
		fr = "C3",
		ru = "C3",
		zh = "C3",
	},
	stat_difficulty_desc = {
		en = "%s won · %s lost (%s)",
		fr = "%s gagnées · %s perdues (%s)",
		ru = "побед: %s · поражений: %s (%s)",
		zh = "胜 %s · 负 %s（%s）",
	},
	stats_button = {
		en = "Stats",
		fr = "Stats",
		ru = "Статистика",
		zh = "统计",
	},
	stats_section = {
		en = "— %s —",
		fr = "— %s —",
		ru = "— %s —",
		zh = "— %s —",
	},
	stat_short_melee = {
		en = "Melee",
		fr = "Mêlée",
		ru = "Ближний бой",
		zh = "近战",
	},
	stat_short_ranged = {
		en = "Ranged",
		fr = "Distance",
		ru = "Дальний бой",
		zh = "远程",
	},
	stat_short_elites = {
		en = "Elites",
		fr = "Élites",
		ru = "Элита",
		zh = "精英",
	},
	stat_short_specials = {
		en = "Specials",
		fr = "Spéciaux",
		ru = "Специалисты",
		zh = "特殊敌人",
	},
	stat_short_monsters = {
		en = "Monsters",
		fr = "Monstres",
		ru = "Чудовища",
		zh = "怪物",
	},
	stat_short_deaths = {
		en = "Deaths",
		fr = "Morts",
		ru = "Смерти",
		zh = "死亡",
	},
	stats_line = {
		en = "%s: %s",
		fr = "%s : %s",
		ru = "%s: %s",
		zh = "%s：%s",
	},
	msg_debug = {
		en = "DEBUG MODE: all frames unlocked (debug_unlock_all = true).",
		fr = "MODE DEBUG : tous les cadres sont débloqués (debug_unlock_all = true).",
	},
}

-- Achievement names and descriptions come directly from the config file.
for _, tier in ipairs(config.tiers) do
	all_texts["ach_name_" .. tier.id] = tier.name

	all_texts["ach_desc_" .. tier.id] = tier.desc
end

for _, series in ipairs(config.series) do
	all_texts["series_name_" .. series.id] = series.name

	-- Optional shorter name for the left column of the book (e.g. "DLC").
	if series.book_name then
		all_texts["series_book_name_" .. series.id] = series.book_name
	end
end

-- Mod language (F4 option "language", saved from one session to the next
-- by VMF). Default: English, whatever the game language.
--   "auto" -> VMF picks based on the game language (English if no translation)
--   "fr"   -> each text only keeps its French version ("en" = VMF fallback)
-- VMF keeps THIS table: we fill it in place, which allows changing
-- language during a game (see on_setting_changed in frames_of_valour.lua).
local localization = {}

local KEEP_ALL = { language_en = true, language_fr = true, language_ru = true, language_zh = true }

local function apply_language(lang)
	for key, texts in pairs(all_texts) do
		if lang == "auto" or KEEP_ALL[key] then
			localization[key] = texts
		else
			localization[key] = { en = texts[lang] or texts.en }
		end
	end
end

mod._apply_language = apply_language
apply_language(mod:get("language") or "en")

return localization
