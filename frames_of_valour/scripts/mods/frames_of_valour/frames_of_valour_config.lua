--[[
	=====================================================================
	  FRAMES OF VALOUR - CONFIGURATION
	=====================================================================
	This is THE file to edit to add / change achievements and
	frames. No need to touch the rest of the code for that.

	Lua reminders:
	  - comments start with two dashes (or a multi-line block like this one)
	  - a "table" is written between braces { ... }, like a JSON object
	  - each item of a list ends with a comma
]]

-- Size / position of each frame: tuned so that no gap is left
-- around the portrait (shield shape: rounded top corners, pointed bottom).
-- To make a frame bigger or smaller, multiply its 3 numbers (size x, size y,
-- offset) by the same factor (e.g. x1.1 = 10% bigger).
local RINGS_SIZE = { 149, 144 }
local RINGS_OFFSET = { 0, -63, 0 } -- raised by 8 px (more head, less body)

return {
	-- ===================== TEST OPTIONS =====================
	-- true = all tiers are unlocked (to see the frames right away).
	debug_unlock_all = false,

	-- Multiplies ALL thresholds (except playtime). 1 = normal.
	-- E.g. 0.01 -> 5000 headshots become 50, to test counting in 1 game.
	debug_target_scale = 1,

	-- true = writes to the game's log (console_logs) every screen that creates a
	-- portrait, to find the screens to adapt (e.g. Weave end). Set back to false.
	debug_log_portraits = false,

	-- true = tiers that have a `texture` use it (your own images).
	-- false = all tiers use their placeholder `frame` (game frames).
	use_custom_textures = true,
	-- true = development commands available: /valour_preview,
	-- /valour_list_frames, /valour_debug_kills. false = only /valour.
	debug_commands = true,

	-- TEST: true = writes the Onslaught / Onslaught Plus detection and
	-- the origin of victories (real end or /win) to the log. false to publish.
	debug_difficulty_probe = true,

	-- ⚠ Before publishing: debug_unlock_all = false, debug_target_scale = 1,
	--   debug_test_targets = false, debug_log_portraits = false and debug_commands = false.

	-- true = replaces the thresholds with those of `test_targets` below (in-game test
	-- in 1 or 2 games), and enables the /valour_reset command (reset).
	-- Series / tiers missing from the list keep their normal thresholds.
	debug_test_targets = false,

	-- Test thresholds, by series id, in tier order.
	-- Playtime (veteran) and mission duration (touch_some_grass): in MINUTES.
	test_targets = {
		veteran = { 20, 40, 60, 75 },
		sigmars_hand = { 100, 200, 300, 500 },
		skulls = { 30, 60, 100 },
		sharpshooter = { 40, 100 },
		elite_breakers = { 20, 60, 80 },
		special_hunters = { 10, 50, 60 },
		monster_slayers = { 1, 2, 3 },
		lord_slayer = { 1 },
		guardian_angel = { 1, 2, 3 },
		touch_some_grass = { 15 },
		warriors_bane = { 2, 4, 6 },
		shieldbreaker = { 1, 2, 3 },
		vermin_sweeper = { 3, 6, 10 },
		frenzy_breaker = { 3, 6, 10 },
	},

	-- Monster types counted in the "monsters" category.
	-- (Elites and specials: same lists as the game's scoreboard.)
	monster_breeds = {
		"skaven_rat_ogre",
		"skaven_stormfiend",
		"chaos_troll",
		"chaos_spawn",
		"beastmen_minotaur",
	},

	-- Lords (end-of-level bosses). Names CHECKED in game (/valour_debug_kills, 15/12/2026).
	-- A fight must only count once: second forms / mounts are ignored
	-- (chaos_spawn_exalted_champion_norsca = transformed Naglfahr, skaven_stormfiend_boss = Rasknitt's mount).
	lord_breeds = {
		"skaven_storm_vermin_warlord",        -- Skarrik Spinemanglr (Into the Nest)
		"skaven_grey_seer",                   -- Rasknitt (Skittergate)
		"chaos_exalted_champion_warcamp",     -- Bödvarr Ribspreader (War Camp)
		"chaos_exalted_champion_norsca",      -- Gatekeeper Naglfahr (Skittergate)
		"chaos_exalted_sorcerer",             -- Burblespue Halescourge (Halescourge)
		"chaos_exalted_sorcerer_drachenfels", -- Nurgloth (Enchanter's Lair)
	},

	--[[
		===================== ACHIEVEMENTS =====================
		Each entry is a SERIES of 1 to N tiers. Each tier = one frame.
		In the F4 menu, the player picks the series; the highest unlocked
		tier is displayed automatically.

		  id      : unique identifier (lowercase, digits, _). NEVER CHANGE IT
		            after release (otherwise players lose their progress).
		  scope   : "personal" -> player's total, across all their games
		            "team_run" -> total of the WHOLE team during ONE single mission
		  source  : what is counted
		            { playtime = true }       time in missions outside the Keep (thresholds in HOURS)
		            { stat = "headshots" }    headshots
		            { stat = "damage_taken" } damage taken
		            { stat = "revives" }      revives (the player who revives)
		            { stat = "saves" }        saves (freeing an ally from a special)
		            { stat = "kills_melee" }  melee kills
		            { stat = "kills_ranged" } ranged kills
		            { kills = "elites" }      elite kills ("specials", "monsters", "lords", "total")
		            { breeds = { "chaos_warrior", ... } } kills of these specific enemy types
		            team = true (in source) : also counts the kills of the whole team,
		                                      in the missions the player is in
		  require_victory : (team_run) only validated at the end of a WON mission
		  at_most : (team_run) the achievement is earned if the value is LOWER THAN OR
		            EQUAL TO the threshold at the end of a won mission (e.g. 0 revives)
		  name    : series name (the number I, II, III... is added if there are
		            several tiers)
		  desc    : description; %s is replaced by the tier threshold
		  icon    : (optional) icon in the Keep's achievements book (an official
		            achievement icon, e.g. "achievement_trophy_skaven_stormfiend_1").
		            Default: a trophy based on the tier rank.
		  tiers   : the list of tiers, from easiest to hardest
		            target  = threshold
		            frame   = PLACEHOLDER game frame (frame_0001 ... frame_0102)
		            texture = (optional) your own image, used if use_custom_textures = true
		            size / offset = (optional) display size and position of this image
		                      (default 126 x 138, like the game frames)
		            color   = (optional) tint {alpha, red, green, blue} applied to the whole frame
		            layers  = (optional) numbers of the game frame layers to keep, e.g. { 1, 4 }
		                      (many official frames are made of several layers:
		                      frame, glow, moon... see ui_player_portrait_frame_settings.lua)
		            layer_colors = (optional) tint per layer, e.g. { [4] = {255, 255, 90, 90} }
		                      (numbers = those of the original frame)
		            extra_layers = (optional) layers added on top, with your own
		                      images: { { texture = "...", size = {w, h}, offset = {x, y, 0} } }.
		                      Requires use_custom_textures = true.

		Tip: in game, type /valour_preview <frame_name> to see any game
		frame or mod tier on your portrait (e.g. /valour_preview frame_season_04_tier_2).

		Example of a series built from ONE game frame: "veteran" below,
		based on frame_geheimnisnacht_03 (layer 1 = frame, 2 and 3 = glow, 4 = moon).
	]]
	series = {
		-- Overview: see the Workshop description (workshop_description.txt at the project root).
		-- ===================== PERSONAL (win or loss) =====================
		{
			-- Given as soon as the mod is installed: an immediate reward.
			id = "valorous_welcome",
			scope = "personal",
			book_group = "valour", -- same book subcategory as Hall of Valour (limit: 11)
			source = { welcome = true },
			name = { en = "Valorous Welcome", fr = "Accueil valeureux", ru = "Доблестное приветствие", zh = "英勇的欢迎" },
			desc = { en = "Install Valour Achievements.", fr = "Installer Valour Achievements.", ru = "Установить Valour Achievements.", zh = "安装 Valour Achievements。" },
			tiers = {
				{ target = 0, frame = "frame_0027", texture = "fov_wolves_t01", size = { 138, 119 }, offset = { 0, -54, 0 } }, -- blue-grey wolves, gold ring
			},
		},
		{
			id = "veteran",
			scope = "personal",
			source = { playtime = true },
			name = { en = "Veteran of the Modded Realm", fr = "Vétéran du royaume moddé", ru = "Ветеран мира модов", zh = "模组领域老兵" },
			desc = { en = "Spend %s hours in missions.", fr = "Passer %s heures en mission.", ru = "Провести %s ч в миссиях.", zh = "在任务中度过 %s 小时。" },
			-- Crystal swords frames: white (1 h, to hook new players), green, blue, purple, then red.
			-- Without use_custom_textures: Geheimnisnacht frames.
			tiers = {
				{ target = 1,   frame = "frame_0028", texture = "fov_swwhite", size = { 106.2, 140.7 }, offset = { 0, -64.7, 0 } },
				{ target = 5,   frame = "frame_geheimnisnacht_03", layers = { 1 }, texture = "fov_swgreen", size = { 106.2, 140.7 }, offset = { 0, -64.7, 0 } },
				{ target = 25,  frame = "frame_geheimnisnacht_03", layers = { 1, 4 }, texture = "fov_swblue", size = { 105.5, 140.7 }, offset = { 0, -64.7, 0 } },
				{ target = 50,  frame = "frame_geheimnisnacht_03", texture = "fov_swpurple", size = { 105.8, 140.7 }, offset = { 0, -64.7, 0 } },
				{ target = 100, frame = "frame_geheimnisnacht_04", texture = "fov_swred", size = { 105.2, 140.4 }, offset = { 0, -64.5, 0 } },
			},
		},
		{
			id = "sigmars_hand",
			scope = "personal",
			source = { kills = "total" }, -- all kills (melee, ranged, abilities...)
			name = { en = "Sigmar's Hand", fr = "Main de Sigmar", ru = "Длань Зигмара", zh = "西格玛之手" },
			desc = { en = "Kill %s enemies.", fr = "Tuer %s ennemis.", ru = "Убить %s врагов.", zh = "击杀 %s 名敌人。" },
			-- Reworked "skulls" series (Skulls_bench sheet, runes and golden wings), 2x texture.
			tiers = {
				{ target = 5000, frame = "frame_0001", texture = "fov_skulls_bench01", size = { 123, 125 }, offset = { 0, -60, 0 } },
				{ target = 10000, frame = "frame_0002", texture = "fov_skulls_bench02", size = { 130, 138 }, offset = { 0, -60, 0 } },
				{ target = 25000, frame = "frame_0003", texture = "fov_skulls_bench03", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 50000, frame = "frame_0004", texture = "fov_skulls_bench04", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 75000, frame = "frame_0005", texture = "fov_skulls_bench05", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 100000, frame = "frame_0008", texture = "fov_skulls_bench06", size = { 128, 138 }, offset = { 0, -60, 0 } },
				{ target = 125000, frame = "frame_0009", texture = "fov_skulls_bench07", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 150000, frame = "frame_0010", texture = "fov_skulls_bench08", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 200000, frame = "frame_0011", texture = "fov_skulls_bench09", size = { 127, 138 }, offset = { 0, -60, 0 } },
				{ target = 250000, frame = "frame_0012", texture = "fov_skulls_bench10", size = { 128, 140 }, offset = { 0, -63, 0 } },
			},
		},
		{
			id = "skulls",
			scope = "personal",
			source = { stat = "headshots" },
			name = { en = "Skull Collector", fr = "Collectionneur de crânes", ru = "Собиратель черепов", zh = "颅骨收藏家" },
			desc = { en = "Land %s headshots.", fr = "Réussir %s headshots.", ru = "Сделать %s попаданий в голову.", zh = "完成 %s 次爆头。" },
			-- Rings II, III and IV (ring I, too thin, is no longer used).
			tiers = {
				{ target = 5000,  frame = "frame_0018", texture = "fov_rings_t02", size = { 158, 153 }, offset = { 0, -65, 0 } },
				{ target = 15000, frame = "frame_0019", texture = "fov_rings_t03", size = RINGS_SIZE, offset = RINGS_OFFSET },
				{ target = 50000, frame = "frame_0020", texture = "fov_rings_t04", size = RINGS_SIZE, offset = RINGS_OFFSET },
			},
		},
		{
			id = "sharpshooter",
			scope = "personal",
			source = { stat = "kills_ranged" },
			name = { en = "Sharpshooter", fr = "Fine gâchette", ru = "Меткий стрелок", zh = "神射手" },
			desc = { en = "Kill %s enemies at range.", fr = "Tuer %s ennemis à distance.", ru = "Убить %s врагов в дальнем бою.", zh = "远程击杀 %s 名敌人。" },
			-- Runic stone rings: green, blue, gold then red runes.
			tiers = {
				{ target = 5000,  frame = "frame_0014", texture = "fov_sharpshooter_t01", size = { 130, 130 }, offset = { 0, -62, 0 } },
				{ target = 10000, frame = "frame_0015", texture = "fov_bluemagic_t03", size = { 140, 150 }, offset = { 0, -72, 0 } },
				{ target = 15000, frame = "frame_0021", texture = "fov_sharpshooter_t03", size = { 141.5, 150 }, offset = { 0, -72, 0 } },
				{ target = 25000, frame = "frame_0022", texture = "fov_sharpshooter_t04", size = { 141.5, 150 }, offset = { 0, -72, 0 } },
			},
		},
		{
			id = "elite_breakers",
			book_group = "elites", -- one "Elites" subcategory in the book (limit: 11)
			scope = "personal",
			source = { kills = "elites" },
			name = { en = "Elite Breaker", fr = "Briseur d'élite", ru = "Сокрушитель элиты", zh = "精英粉碎者" },
			desc = { en = "Kill %s elites.", fr = "Tuer %s élites.", ru = "Убить %s элитных врагов.", zh = "击杀 %s 名精英敌人。" },
			-- Green arcane rings (t1 brush, t2 and t3 runic).
			tiers = {
				{ target = 2000,  frame = "frame_0024", texture = "fov_arcane_green_t01", size = { 113.5, 126 }, offset = { 0, -61.5, 0 } },
				{ target = 10000, frame = "frame_0025", texture = "fov_arcane_green_t02", size = { 128, 133 }, offset = { 0, -64.5, 0 } },
				{ target = 25000, frame = "frame_0026", texture = "fov_arcane_green_t03", size = { 123, 134 }, offset = { 0, -63.5, 0 } },
			},
		},
		{
			id = "special_hunters",
			scope = "personal",
			source = { kills = "specials" },
			name = { en = "Special Hunter", fr = "Traqueur de spéciaux", ru = "Охотник на специалистов", zh = "特殊敌人猎手" },
			desc = { en = "Kill %s specials.", fr = "Tuer %s spéciaux.", ru = "Убить %s специалистов.", zh = "击杀 %s 名特殊敌人。" },
			tiers = {
				{ target = 500,  frame = "frame_0016", texture = "fov_arcane_white_t01", size = { 114.5, 126 }, offset = { 0, -62, 0 } },
				{ target = 2500, frame = "frame_0017", texture = "fov_circles_silver_t02", size = { 130, 130 }, offset = { 0, -60, 0 } },
				{ target = 5000, frame = "frame_0034", texture = "fov_circles_silver_t03", size = { 134, 132 }, offset = { 0, -62, 0 } },
			},
		},
		{
			id = "monster_slayers",
			scope = "personal",
			source = { kills = "monsters" },
			name = { en = "Monster Slayer", fr = "Tueur de monstres", ru = "Истребитель чудовищ", zh = "怪物杀手" },
			desc = { en = "Kill %s monsters (killing blow).", fr = "Tuer %s monstres (coup fatal).", ru = "Убить %s чудовищ (добивающий удар).", zh = "对 %s 只怪物造成致命一击。" },
			-- Blue arcane rings (t1 brush, t2 and t3 runic).
			tiers = {
				{ target = 5,  frame = "frame_0029", texture = "fov_arcane_blue_t01", size = { 114.5, 126 }, offset = { 0, -60.5, 0 } },
				{ target = 25, frame = "frame_0036", texture = "fov_arcane_blue_t02", size = { 128, 133 }, offset = { 0, -64.5, 0 } },
				{ target = 50, frame = "frame_0037", texture = "fov_arcane_blue_t03", size = { 123, 134 }, offset = { 0, -63.5, 0 } },
			},
		},
		{
			-- Every lord killed by the team during the player's mission counts
			-- (the killing blow on a lord is too random).
			id = "lord_slayer",
			scope = "personal",
			source = { kills = "lords", team = true },
			name = { en = "Lord Slayer", fr = "Tueur de seigneurs", ru = "Убийца лордов", zh = "领主杀手" },
			desc = { en = "Defeat %s lords with your team.", fr = "Vaincre %s seigneurs avec ton équipe.", ru = "Победить %s лордов вместе с командой.", zh = "与队友一起击败 %s 名领主。" },
			tiers = {
				{ target = 10, frame = "frame_0032", texture = "fov_drakes", size = { 124, 140 }, offset = { 0, -64, 0 } }, -- stone drakes
			},
		},
		{
			id = "guardian_angel",
			scope = "personal",
			-- Potions drunk: speed, strength, concentration (not healing potions).
			source = { potions = true },
			name = { en = "Happy Hour", fr = "Happy Hour", ru = "Счастливый час", zh = "欢乐时光" },
			desc = { en = "Drink %s Strength, Speed or Concentration potions.", fr = "Boire %s potions de force, de vitesse ou de concentration.", ru = "Выпить %s зелий силы, скорости или концентрации.", zh = "喝下 %s 瓶力量、速度或专注药水。" },
			-- "Tank" series.
			tiers = {
				{ target = 15, frame = "frame_0006", texture = "fov_guardian_t01", size = { 114, 146 }, offset = { 0, -72.0, 0 } },
				{ target = 35, frame = "frame_0007", texture = "fov_guardian_t02", size = { 114, 146 }, offset = { 0, -71.5, 0 } },
				{ target = 75, frame = "frame_0013", texture = "fov_guardian_t03", size = { 114, 150 }, offset = { 0, -72.5, 0 } },
			},
		},

		-- ===================== SPECIFIC ENEMIES (testing) =====================
		{
			-- Chaos Warriors (without Rotshields, which have their own achievement).
			id = "warriors_bane",
			book_group = "elites", -- one "Elites" subcategory in the book (limit: 11)
			scope = "personal",
			source = { breeds = { "chaos_warrior" } },
			name = { en = "Warrior's Bane", fr = "Fléau des guerriers", ru = "Гроза воинов", zh = "勇士克星" },
			desc = { en = "Kill %s Chaos Warriors.", fr = "Tuer %s guerriers du Chaos.", ru = "Убить %s воинов Хаоса.", zh = "击杀 %s 名混沌勇士。" },
			tiers = {
				{ target = 50, frame = "frame_0038", texture = "fov_warriors_bane_t01", size = { 95, 125 }, offset = { 0, -53, 0 } },
				{ target = 100, frame = "frame_0039", texture = "fov_warriors_bane_t02", size = { 96, 129 }, offset = { 0, -53, 0 } },
				{ target = 250, frame = "frame_0040", texture = "fov_warriors_bane_t03", size = { 103, 142.5 }, offset = { 0, -63, 0 } },
			},
		},
		{
			-- Rotshields (chaos_bulwark).
			id = "shieldbreaker",
			book_group = "elites", -- one "Elites" subcategory in the book (limit: 11)
			scope = "personal",
			source = { breeds = { "chaos_bulwark" } },
			name = { en = "Shieldbreaker", fr = "Brise-boucliers", ru = "Сокрушитель щитов", zh = "破盾者" },
			desc = { en = "Kill %s Rotshields.", fr = "Tuer %s Rotshields.", ru = "Убить %s ротщитов.", zh = "击杀 %s 名腐盾卫士。" },
			tiers = {
				{ target = 15, frame = "frame_0041", texture = "fov_shieldbreaker_t01", size = { 86, 130 }, offset = { 0, -60.5, 0 } },
				{ target = 30, frame = "frame_0042", texture = "fov_shieldbreaker_t02", size = { 86, 130 }, offset = { 0, -60.5, 0 } },
				{ target = 50, frame = "frame_0043", texture = "fov_shieldbreaker_t03", size = { 89.5, 148.5 }, offset = { 0, -72, 0 } },
			},
		},
		{
			-- Stormvermin: regular, shielded and patrol (not the leaders).
			id = "vermin_sweeper",
			book_group = "elites", -- one "Elites" subcategory in the book (limit: 11)
			scope = "personal",
			source = { breeds = { "skaven_storm_vermin", "skaven_storm_vermin_with_shield", "skaven_storm_vermin_commander" } },
			name = { en = "Vermin Sweeper", fr = "Balayeur de vermine", ru = "Чистильщик паразитов", zh = "清剿鼠人" },
			desc = { en = "Kill %s Stormvermin (shielded ones included).", fr = "Tuer %s Vermines de choc (avec bouclier compris).", ru = "Убить %s штормокрысов (включая щитоносцев).", zh = "击杀 %s 名风暴鼠（含持盾者）。" },
			tiers = {
				{ target = 100, frame = "frame_0044", texture = "fov_vermin_sweeper_t01", size = { 99, 116 }, offset = { 0, -61.5, 0 } },
				{ target = 250, frame = "frame_0045", texture = "fov_vermin_sweeper_t02", size = { 105, 132 }, offset = { 0, -63.5, 0 } },
				{ target = 500, frame = "frame_0046", texture = "fov_vermin_sweeper_t03", size = { 105, 132 }, offset = { 0, -63.5, 0 } },
			},
		},
		{
			-- Berserkers: Chaos Savages (chaos_berzerker) and Plague Monks.
			id = "frenzy_breaker",
			book_group = "elites", -- one "Elites" subcategory in the book (limit: 11)
			scope = "personal",
			source = { breeds = { "chaos_berzerker", "skaven_plague_monk" } },
			name = { en = "Frenzy Breaker", fr = "Briseur de frénésie", ru = "Укротитель ярости", zh = "狂怒终结者" },
			desc = { en = "Kill %s Savages and Plague Monks.", fr = "Tuer %s Sauvages et Moines de la peste.", ru = "Убить %s дикарей и чумных монахов.", zh = "击杀 %s 名野蛮人和瘟疫僧侣。" },
			tiers = {
				{ target = 100, frame = "frame_0047", texture = "fov_frenzy_breaker_t01", size = { 124, 138 }, offset = { 0, -60, 0 } },
				{ target = 250, frame = "frame_0048", texture = "fov_frenzy_breaker_t02", size = { 126, 138 }, offset = { 0, -60, 0 } },
				{ target = 500, frame = "frame_0049", texture = "fov_frenzy_breaker_t03", size = { 126, 138 }, offset = { 0, -60, 0 } },
			},
		},

		-- ===================== A SINGLE WON MISSION =====================
		{
			-- A single tier: win a mission that lasted more than one hour.
			id = "touch_some_grass",
			scope = "team_run",
			source = { run_time = true },
			require_victory = true,
			name = { en = "Touch Some Grass", fr = "Va toucher de l'herbe", ru = "Иди потрогай траву", zh = "出门摸摸草吧" },
			desc = {
				en = "Win a mission that lasted more than %s minutes.",
				fr = "Gagner une mission qui a duré plus de %s minutes.",
				ru = "Выиграть миссию, длившуюся более %s минут.",
				zh = "赢得一场持续超过 %s 分钟的任务。",
			},
			tiers = {
				{ target = 60, frame = "frame_0030", texture = "fov_lions_t01", size = { 139, 119 }, offset = { 0, -54, 0 } }, -- white lions, gold ring
			},
		},

		-- ===================== FINAL ACHIEVEMENT =====================
		{
			-- Unlocks when all the other tiers of the mod are earned.
			-- The threshold (number of tiers) is computed automatically.
			id = "hall_of_valour",
			scope = "personal",
			book_group = "valour",
			source = { meta = true },
			name = { en = "Hall of Valour", fr = "Panthéon de la vaillance", ru = "Зал доблести", zh = "英勇殿堂" },
			desc = {
				en = "Complete every other Valour achievement (%s tiers).",
				fr = "Compléter tous les autres succès Valour (%s paliers).",
				ru = "Выполнить все остальные достижения Valour (ступеней: %s).",
				zh = "完成所有其他 Valour 成就（共 %s 个等级）。",
			},
			tiers = {
				{ target = 0, frame = "frame_0031", texture = "fov_bear", size = { 124, 145 }, offset = { 0, -68, 0 } }, -- white bear head
			},
		},
	},

	-- ===================== ONSLAUGHT (TEST) =====================
	-- Separate category in the book. One tier per difficulty: C3 Onslaught (t1),
	-- C3 Onslaught+ (t2), C3 Onslaught² (t3). A win in a higher difficulty
	-- also counts for the lower ones. Frames = PLACEHOLDERS (reused test frames).
	-- A win only counts if: real mission end (not /win), at least
	-- min_team_kills enemies killed by the team and min_minutes minutes of mission.
	-- TEST VALUES: put back 1000 kills and 9 minutes before publishing.
	onslaught = { min_team_kills = 20, min_minutes = 3 },

	onslaught_series = {
		{
			id = "ons_act_1",
			scope = "personal",
			source = { maps = { "military", "catacombs", "mines", "ground_zero" } },
			name = { en = "Act I", fr = "Acte I", ru = "Акт I", zh = "第一幕" },
			desc = {
				en = "Win every Act I mission in %s.",
				fr = "Gagner toutes les missions de l'Acte I en %s.",
				ru = "Выиграть все миссии (Акт I) в режиме %s.",
				zh = "在 %s 下赢得第一幕的所有任务。",
			},
			tiers = {
				{ variant = "ons", frame = "frame_0050", texture = "fov_desert_t01", size = { 110.3, 142 }, offset = { 0, -56.25, 0 } },
				{ variant = "onsplus", frame = "frame_0051", texture = "fov_desert_t02", size = { 112.3, 142 }, offset = { 0, -56.5, 0 } },
				{ variant = "dutch", frame = "frame_0052", texture = "fov_desert_t03", size = { 111.4, 138 }, offset = { 0, -59.25, 0 } },
			},
		},
		{
			id = "ons_act_2",
			scope = "personal",
			source = { maps = { "elven_ruins", "bell", "fort", "skaven_stronghold" } },
			name = { en = "Act II", fr = "Acte II", ru = "Акт II", zh = "第二幕" },
			desc = {
				en = "Win every Act II mission in %s.",
				fr = "Gagner toutes les missions de l'Acte II en %s.",
				ru = "Выиграть все миссии (Акт II) в режиме %s.",
				zh = "在 %s 下赢得第二幕的所有任务。",
			},
			tiers = {
				{ variant = "ons", frame = "frame_0053", texture = "fov_torii_t01", size = { 124.1, 130 }, offset = { 0, -59.5, 0 } },
				{ variant = "onsplus", frame = "frame_0054", texture = "fov_torii_t02", size = { 125.8, 132 }, offset = { 0, -60, 0 } },
				{ variant = "dutch", frame = "frame_0055", texture = "fov_torii_t03", size = { 125.8, 132 }, offset = { 0, -60, 0 } },
			},
		},
		{
			id = "ons_act_3",
			scope = "personal",
			source = { maps = { "farmlands", "ussingen", "nurgle", "warcamp" } },
			name = { en = "Act III", fr = "Acte III", ru = "Акт III", zh = "第三幕" },
			desc = {
				en = "Win every Act III mission in %s.",
				fr = "Gagner toutes les missions de l'Acte III en %s.",
				ru = "Выиграть все миссии (Акт III) в режиме %s.",
				zh = "在 %s 下赢得第三幕的所有任务。",
			},
			tiers = {
				{ variant = "ons", frame = "frame_0056", texture = "fov_crow_t01", size = { 109.7, 118 }, offset = { 0, -55.5, 0 } },
				{ variant = "onsplus", frame = "frame_0057", texture = "fov_crow_t02", size = { 109.7, 113 }, offset = { 0, -52.5, 0 } },
				{ variant = "dutch", frame = "frame_0058", texture = "fov_crow_t03", size = { 114.4, 117 }, offset = { 0, -58.25, 0 } },
			},
		},
		{
			-- Every campaign mission outside acts I-III (DLC and events),
			-- except the Prologue, Skittergate and Fortunes of War.
			id = "ons_dlc",
			scope = "personal",
			source = { maps = {
				"magnus", "cemetery", "forest_ambush",
				"dlc_bogenhafen_slum", "dlc_bogenhafen_city",
				"crater",
				"dlc_portals", "dlc_bastion", "dlc_castle",
				"dlc_dwarf_interior", "dlc_dwarf_exterior", "dlc_dwarf_beacons", "dlc_dwarf_whaling",
				"dlc_celebrate_crawl", "dlc_dwarf_fest",
				"dlc_wizards_trail", "dlc_wizards_tower",
				"dlc_termite_1", "dlc_termite_2", "dlc_termite_3",
				"dlc_reikwald_river",
			} },
			-- Left column of the book: "DLC" (like "Act I"...); right side: book name.
			book_name = { en = "DLC", fr = "DLC", ru = "DLC", zh = "DLC" },
			name = { en = "Tryhard", fr = "Tryhard", ru = "Трайхардер", zh = "肝帝" },
			desc = {
				en = "Win every DLC and event mission in %s.",
				fr = "Gagner toutes les missions de DLC et d'événement en %s.",
				ru = "Выиграть все миссии DLC и событий в режиме %s.",
				zh = "在 %s 下赢得所有 DLC 和活动任务。",
			},
			tiers = {
				{ variant = "ons", frame = "frame_0061", texture = "fov_clouds1", size = { 96.7, 119.7 }, offset = { 0, -55.3, 0 }, level_offset = 9.5 },
				{ variant = "onsplus", frame = "frame_0062", texture = "fov_clouds2", size = { 105.2, 119.7 }, offset = { 0, -55.3, 0 }, level_offset = 9.5 },
				{ variant = "dutch", frame = "frame_0063", texture = "fov_clouds3", size = { 104.4, 119.7 }, offset = { 0, -55.3, 0 }, level_offset = 9.5 },
			},
		},
		{
			-- Final achievement of the Onslaught Vanquisher tab: all its other tiers.
			id = "ons_unbroken",
			scope = "personal",
			-- + win Skittergate in any Onslaught difficulty.
			source = { meta = "onslaught", extra_maps = { "skittergate" } },
			name = { en = "Tide-breaker", fr = "Brise-Marée", ru = "Сокрушитель Волны", zh = "破潮者" },
			desc = {
				en = "Complete every other Onslaught Vanquisher achievement (%s tiers) and win Skittergate in C3DWONS or higher.",
				fr = "Compléter tous les autres succès Onslaught Vanquisher (%s paliers) et gagner Skittergate en C3DWONS ou plus.",
				ru = "Выполнить все остальные достижения Onslaught Vanquisher (ступеней: %s) и выиграть Skittergate в режиме C3DWONS или выше.",
				zh = "完成所有其他 Onslaught Vanquisher 成就（共 %s 个等级），并在 C3DWONS 或更高难度下赢得 Skittergate。",
			},
			tiers = {
				{ target = 0, frame = "frame_0060", texture = "fov_wyverns", size = { 116.6, 113 }, offset = { 0, -55.25, 0 } },
			},
		},
	},

	-- ===================== TEST FRAMES =====================
	-- Not tied to an achievement: only visible with /valour_preview test_<id>
	-- (e.g. /valour_preview test_tank_t01). Requires use_custom_textures = true.
	-- When you like a frame, assign it to a series.
	test_frames = {
		-- Empty in the public version. Add here the frames to try with /valour_preview.
	},

	-- Material files (your textures), loaded if use_custom_textures = true.
	custom_materials = {
		"materials/frames_of_valour/frames",
	},
}
