--[[
	=====================================================================
	  FRAMES OF VALOUR - CONFIGURATION
	=====================================================================
	C'est LE fichier à modifier pour ajouter / changer des succès et
	des cadres. Pas besoin de toucher au reste du code pour ça.

	Rappels Lua :
	  - les commentaires commencent par deux tirets (ou bloc multi-lignes comme celui-ci)
	  - une "table" s'écrit entre accolades { ... }, comme un objet JSON
	  - chaque élément d'une liste se termine par une virgule
]]

-- Taille / position de chaque cadre : réglées pour qu'il ne reste aucun vide
-- autour du portrait (forme d'écu : coins du haut arrondis, bas en pointe).
-- Pour agrandir ou réduire un cadre, multiplie ses 3 nombres (taille x, taille y,
-- décalage) par le même facteur (ex : x1.1 = 10 % plus grand).
local RINGS_SIZE = { 149, 144 }
local RINGS_OFFSET = { 0, -63, 0 } -- relevé de 8 px (plus de tête, moins de corps)

return {
	-- ===================== OPTIONS DE TEST =====================
	-- true = tous les paliers sont débloqués (pour voir les cadres tout de suite).
	debug_unlock_all = false,

	-- Multiplie TOUS les seuils (sauf le temps de jeu). 1 = normal.
	-- Ex : 0.01 -> 5000 headshots deviennent 50, pour tester le comptage en 1 partie.
	debug_target_scale = 1,

	-- true = écrit dans le journal du jeu (console_logs) chaque écran qui crée un
	-- portrait, pour trouver les écrans à adapter (ex : fin de Weave). À remettre à false.
	debug_log_portraits = false,

	-- true = les paliers qui ont une `texture` l'utilisent (tes propres images).
	-- false = tous les paliers utilisent leur cadre provisoire `frame` (cadres du jeu).
	use_custom_textures = true,
	-- true = commandes de développement disponibles : /valour_preview,
	-- /valour_list_frames, /valour_debug_kills. false = seulement /valour.
	debug_commands = true,

	-- TEST : true = écrit dans le log la détection Onslaught / Onslaught Plus et
	-- l'origine des victoires (vraie fin ou /win). false pour publier.
	debug_difficulty_probe = true,

	-- ⚠ Avant de publier : debug_unlock_all = false, debug_target_scale = 1,
	--   debug_test_targets = false, debug_log_portraits = false et debug_commands = false.

	-- true = remplace les seuils par ceux de `test_targets` ci-dessous (test en jeu
	-- en 1 ou 2 parties), et active la commande /valour_reset (remise à zéro).
	-- Les séries / paliers absents de la liste gardent leurs seuils normaux.
	debug_test_targets = false,

	-- Seuils de test, par id de série, dans l'ordre des paliers.
	-- Temps de jeu (veteran) et durée de mission (touch_some_grass) : en MINUTES.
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

	-- Types de monstres comptés dans la catégorie "monsters".
	-- (Élites et spéciaux : mêmes listes que le tableau des scores du jeu.)
	monster_breeds = {
		"skaven_rat_ogre",
		"skaven_stormfiend",
		"chaos_troll",
		"chaos_spawn",
		"beastmen_minotaur",
	},

	-- Seigneurs (boss de fin de niveau). Noms VÉRIFIÉS en jeu (/valour_debug_kills, 15/12/2026).
	-- Un combat ne doit compter qu'une fois : on ignore les secondes formes / montures
	-- (chaos_spawn_exalted_champion_norsca = Naglfahr transformé, skaven_stormfiend_boss = monture de Rasknitt).
	lord_breeds = {
		"skaven_storm_vermin_warlord",        -- Skarrik Spinemanglr (Into the Nest)
		"skaven_grey_seer",                   -- Rasknitt (Skittergate)
		"chaos_exalted_champion_warcamp",     -- Bödvarr Ribspreader (War Camp)
		"chaos_exalted_champion_norsca",      -- Gatekeeper Naglfahr (Skittergate)
		"chaos_exalted_sorcerer",             -- Burblespue Halescourge (Halescourge)
		"chaos_exalted_sorcerer_drachenfels", -- Nurgloth (Enchanter's Lair)
	},

	--[[
		===================== SUCCÈS =====================
		Chaque entrée est une SÉRIE de 1 à N paliers. Chaque palier = un cadre.
		Dans le menu F4, le joueur choisit la série ; le palier le plus haut
		débloqué s'affiche automatiquement.

		  id      : identifiant unique (minuscules, chiffres, _). NE PLUS LE CHANGER
		            après publication (sinon les joueurs perdent leur progression).
		  scope   : "personal" -> cumul du joueur, sur toutes ses parties
		            "team_run" -> total de TOUTE l'équipe pendant UNE seule mission
		  source  : ce qui est compté
		            { playtime = true }       temps en mission hors Keep (seuils en HEURES)
		            { stat = "headshots" }    coups à la tête
		            { stat = "damage_taken" } dégâts subis
		            { stat = "revives" }      relevés (le joueur qui relève)
		            { stat = "saves" }        sauvetages (libérer un allié d'un spécial)
		            { stat = "kills_melee" }  kills au corps à corps
		            { stat = "kills_ranged" } kills à distance
		            { kills = "elites" }      kills d'élites ("specials", "monsters", "lords", "total")
		            { breeds = { "chaos_warrior", ... } } kills de ces types d'ennemis précis
		            team = true (dans source) : compte aussi les kills de toute l'équipe,
		                                      dans les missions où le joueur est présent
		  require_victory : (team_run) validé seulement en fin de mission GAGNÉE
		  at_most : (team_run) le succès est obtenu si la valeur est INFÉRIEURE OU
		            ÉGALE au seuil en fin de mission gagnée (ex : 0 relevé)
		  name    : nom de la série (le numéro I, II, III... est ajouté s'il y a
		            plusieurs paliers)
		  desc    : description ; %s est remplacé par le seuil du palier
		  icon    : (optionnel) icône dans le livre des succès du Keep (une icône de
		            succès officiel, ex : "achievement_trophy_skaven_stormfiend_1").
		            Par défaut : un trophée selon le rang du palier.
		  tiers   : la liste des paliers, du plus facile au plus dur
		            target  = seuil
		            frame   = cadre PROVISOIRE du jeu (frame_0001 ... frame_0102)
		            texture = (optionnel) ta propre image, utilisée si use_custom_textures = true
		            size / offset = (optionnel) taille d'affichage et position de cette image
		                      (par défaut 126 x 138, comme les cadres du jeu)
		            color   = (optionnel) teinte {alpha, rouge, vert, bleu} appliquée à tout le cadre
		            layers  = (optionnel) numéros des couches du cadre du jeu à garder, ex : { 1, 4 }
		                      (beaucoup de cadres officiels sont faits de plusieurs couches :
		                      cadre, lueur, lune... voir ui_player_portrait_frame_settings.lua)
		            layer_colors = (optionnel) teinte par couche, ex : { [4] = {255, 255, 90, 90} }
		                      (numéros = ceux du cadre d'origine)
		            extra_layers = (optionnel) couches ajoutées par-dessus, avec tes propres
		                      images : { { texture = "...", size = {w, h}, offset = {x, y, 0} } }.
		                      Nécessite use_custom_textures = true.

		Astuce : en jeu, tape /valour_preview <nom_du_cadre> pour voir n'importe quel
		cadre du jeu ou palier du mod sur ton portrait (ex : /valour_preview frame_season_04_tier_2).

		Exemple de série construite à partir d'UN cadre du jeu : "veteran" ci-dessous,
		basée sur frame_geheimnisnacht_03 (couche 1 = cadre, 2 et 3 = lueur, 4 = lune).
	]]
	series = {
		-- Récapitulatif : voir achievs_tiers.txt à la racine du projet.
		-- ===================== PERSONNELS (victoire ou défaite) =====================
		{
			-- Offert dès l'installation du mod : une récompense tout de suite.
			id = "valorous_welcome",
			scope = "personal",
			book_group = "valour", -- même sous-catégorie du livre que Hall of Valour (limite : 11)
			source = { welcome = true },
			name = { en = "Valorous Welcome", fr = "Accueil valeureux", ru = "Доблестное приветствие", zh = "英勇的欢迎" },
			desc = { en = "Install Valour Achievements.", fr = "Installer Valour Achievements.", ru = "Установить Valour Achievements.", zh = "安装 Valour Achievements。" },
			tiers = {
				{ target = 0, frame = "frame_0027", texture = "fov_wolves_t01", size = { 138, 119 }, offset = { 0, -54, 0 } }, -- loups gris-bleu, anneau or
			},
		},
		{
			id = "veteran",
			scope = "personal",
			source = { playtime = true },
			name = { en = "Veteran of the Modded Realm", fr = "Vétéran du royaume moddé", ru = "Ветеран мира модов", zh = "模组领域老兵" },
			desc = { en = "Spend %s hours in missions.", fr = "Passer %s heures en mission.", ru = "Провести %s ч в миссиях.", zh = "在任务中度过 %s 小时。" },
			-- Cadres « épées » : cuivre (1 h, pour accrocher les nouveaux joueurs), vert, bleu, rouge, puis or.
			-- Sans use_custom_textures : cadres de la Geheimnisnacht.
			tiers = {
				{ target = 1,   frame = "frame_0028", texture = "fov_swords_t05", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 5,   frame = "frame_geheimnisnacht_03", layers = { 1 }, texture = "fov_swords_t01", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 25,  frame = "frame_geheimnisnacht_03", layers = { 1, 4 }, texture = "fov_swords_t02", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 50,  frame = "frame_geheimnisnacht_03", texture = "fov_swords_t04b", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 100, frame = "frame_geheimnisnacht_04", texture = "fov_swords_t03", size = { 152, 158 }, offset = { 0, -78, 0 } },
			},
		},
		{
			id = "sigmars_hand",
			scope = "personal",
			source = { kills = "total" }, -- tous les kills (corps à corps, distance, capacités...)
			name = { en = "Sigmar's Hand", fr = "Main de Sigmar", ru = "Длань Зигмара", zh = "西格玛之手" },
			desc = { en = "Kill %s enemies.", fr = "Tuer %s ennemis.", ru = "Убить %s врагов.", zh = "击杀 %s 名敌人。" },
			-- Série « crânes » retouchée (planche Skulls_bench, runes et ailes dorées), texture en 2x.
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
			-- Anneaux II, III et IV (l'anneau I, trop fin, n'est plus utilisé).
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
			-- Anneaux de pierre runiques : runes vertes, bleues, dorées puis rouges.
			tiers = {
				{ target = 5000,  frame = "frame_0014", texture = "fov_sharpshooter_t01", size = { 130, 130 }, offset = { 0, -62, 0 } },
				{ target = 10000, frame = "frame_0015", texture = "fov_bluemagic_t03", size = { 140, 150 }, offset = { 0, -72, 0 } },
				{ target = 15000, frame = "frame_0021", texture = "fov_sharpshooter_t03", size = { 141.5, 150 }, offset = { 0, -72, 0 } },
				{ target = 25000, frame = "frame_0022", texture = "fov_sharpshooter_t04", size = { 141.5, 150 }, offset = { 0, -72, 0 } },
			},
		},
		{
			id = "elite_breakers",
			book_group = "elites", -- une sous-catégorie « Élites » dans le livre (limite : 11)
			scope = "personal",
			source = { kills = "elites" },
			name = { en = "Elite Breaker", fr = "Briseur d'élite", ru = "Сокрушитель элиты", zh = "精英粉碎者" },
			desc = { en = "Kill %s elites.", fr = "Tuer %s élites.", ru = "Убить %s элитных врагов.", zh = "击杀 %s 名精英敌人。" },
			-- Anneaux arcaniques verts (t1 pinceau, t2 et t3 runiques).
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
			-- Anneaux arcaniques bleus (t1 pinceau, t2 et t3 runiques).
			tiers = {
				{ target = 5,  frame = "frame_0029", texture = "fov_arcane_blue_t01", size = { 114.5, 126 }, offset = { 0, -60.5, 0 } },
				{ target = 25, frame = "frame_0036", texture = "fov_arcane_blue_t02", size = { 128, 133 }, offset = { 0, -64.5, 0 } },
				{ target = 50, frame = "frame_0037", texture = "fov_arcane_blue_t03", size = { 123, 134 }, offset = { 0, -63.5, 0 } },
			},
		},
		{
			-- Tout seigneur tué par l'équipe pendant une mission du joueur compte
			-- (le coup fatal est trop aléatoire sur un seigneur).
			id = "lord_slayer",
			scope = "personal",
			source = { kills = "lords", team = true },
			name = { en = "Lord Slayer", fr = "Tueur de seigneurs", ru = "Убийца лордов", zh = "领主杀手" },
			desc = { en = "Defeat %s lords with your team.", fr = "Vaincre %s seigneurs avec ton équipe.", ru = "Победить %s лордов вместе с командой.", zh = "与队友一起击败 %s 名领主。" },
			tiers = {
				{ target = 10, frame = "frame_0032", texture = "fov_drakes", size = { 124, 140 }, offset = { 0, -64, 0 } }, -- drakes de pierre
			},
		},
		{
			id = "guardian_angel",
			scope = "personal",
			-- Potions bues : vitesse, force, concentration (pas les potions de soin).
			source = { potions = true },
			name = { en = "Happy Hour", fr = "Happy Hour", ru = "Счастливый час", zh = "欢乐时光" },
			desc = { en = "Drink %s Strength, Speed or Concentration potions.", fr = "Boire %s potions de force, de vitesse ou de concentration.", ru = "Выпить %s зелий силы, скорости или концентрации.", zh = "喝下 %s 瓶力量、速度或专注药水。" },
			-- Série « tank ».
			tiers = {
				{ target = 15, frame = "frame_0006", texture = "fov_guardian_t01", size = { 114, 146 }, offset = { 0, -72.0, 0 } },
				{ target = 35, frame = "frame_0007", texture = "fov_guardian_t02", size = { 114, 146 }, offset = { 0, -71.5, 0 } },
				{ target = 75, frame = "frame_0013", texture = "fov_guardian_t03", size = { 114, 150 }, offset = { 0, -72.5, 0 } },
			},
		},

		-- ===================== ENNEMIS PRÉCIS (en test) =====================
		{
			-- Guerriers du Chaos (sans les Rotshields, qui ont leur propre succès).
			id = "warriors_bane",
			book_group = "elites", -- une sous-catégorie « Élites » dans le livre (limite : 11)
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
			book_group = "elites", -- une sous-catégorie « Élites » dans le livre (limite : 11)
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
			-- Vermines de choc : normales, à bouclier et de patrouille (pas les chefs).
			id = "vermin_sweeper",
			book_group = "elites", -- une sous-catégorie « Élites » dans le livre (limite : 11)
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
			-- Berserkers : Sauvages du Chaos (chaos_berzerker) et Moines de la peste.
			id = "frenzy_breaker",
			book_group = "elites", -- une sous-catégorie « Élites » dans le livre (limite : 11)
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

		-- ===================== UNE SEULE MISSION GAGNÉE =====================
		{
			-- Un seul palier : gagner une mission qui a duré plus d'une heure.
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
				{ target = 60, frame = "frame_0030", texture = "fov_lions_t01", size = { 139, 119 }, offset = { 0, -54, 0 } }, -- lions blancs, anneau or
			},
		},

		-- ===================== SUCCÈS FINAL =====================
		{
			-- Se débloque quand tous les autres paliers du mod sont obtenus.
			-- Le seuil (nombre de paliers) est calculé automatiquement.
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
				{ target = 0, frame = "frame_0031", texture = "fov_bear", size = { 124, 145 }, offset = { 0, -68, 0 } }, -- tête d'ours blanc
			},
		},
	},

	-- ===================== ONSLAUGHT (TEST) =====================
	-- Catégorie à part dans le livre. Un palier par difficulté : C3 Onslaught (t1),
	-- C3 Onslaught+ (t2), C3 Onslaught² (t3). Une victoire en difficulté plus haute
	-- valide aussi les plus basses. Cadres = PROVISOIRES (cadres à l'essai réutilisés).
	-- Une victoire compte seulement si : vraie fin de mission (pas /win), au moins
	-- min_team_kills ennemis tués par l'équipe et min_minutes minutes de mission.
	onslaught = { min_team_kills = 600, min_minutes = 9 },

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
				{ variant = "onssquared", frame = "frame_0052", texture = "fov_desert_t03", size = { 111.4, 138 }, offset = { 0, -59.25, 0 } },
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
				{ variant = "onssquared", frame = "frame_0055", texture = "fov_torii_t03", size = { 125.8, 132 }, offset = { 0, -60, 0 } },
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
				{ variant = "onssquared", frame = "frame_0058", texture = "fov_crow_t03", size = { 114.4, 117 }, offset = { 0, -58.25, 0 } },
			},
		},
		{
			-- Les cartes que personne n'aime jouer (pour l'instant : Skittergate).
			id = "ons_cursed",
			scope = "personal",
			-- Un seul palier : n'importe quelle difficulté Onslaught compte
			-- (une victoire en Ons+ ou Ons² coche aussi Ons).
			source = { maps = { "skittergate" } },
			name = { en = "Nobody Asked For This", fr = "Personne n'a demandé ça", ru = "Никто об этом не просил", zh = "没人想打的图" },
			desc = {
				en = "Win every one of these dreaded missions in C3 Onslaught, Onslaught+ or Onslaught².",
				fr = "Gagner toutes ces missions redoutées en C3 Onslaught, Onslaught+ ou Onslaught².",
				ru = "Выиграть все эти ненавистные миссии в режиме C3 Onslaught, Onslaught+ или Onslaught².",
				zh = "在 C3 Onslaught、Onslaught+ 或 Onslaught² 下赢得所有这些令人头疼的任务。",
			},
			tiers = {
				{ variant = "ons", frame = "frame_0059", texture = "fov_rat", size = { 119.9, 145 }, offset = { 0, -66, 0 } },
			},
		},
		{
			-- Succès final de l'onglet Onslaught Vanquisher : tous ses autres paliers.
			id = "ons_unbroken",
			scope = "personal",
			source = { meta = "onslaught" },
			name = { en = "Unbroken", fr = "Inébranlable", ru = "Несломленный", zh = "不屈者" },
			desc = {
				en = "Complete every other Onslaught Vanquisher achievement (%s tiers).",
				fr = "Compléter tous les autres succès Onslaught Vanquisher (%s paliers).",
				ru = "Выполнить все остальные достижения Onslaught Vanquisher (ступеней: %s).",
				zh = "完成所有其他 Onslaught Vanquisher 成就（共 %s 个等级）。",
			},
			tiers = {
				{ target = 0, frame = "frame_0060", texture = "fov_wyverns", size = { 116.6, 113 }, offset = { 0, -55.25, 0 } },
			},
		},
	},

	-- ===================== CADRES À L'ESSAI =====================
	-- Pas liés à un succès : visibles seulement avec /valour_preview test_<id>
	-- (ex : /valour_preview test_tank_t01). Nécessite use_custom_textures = true.
	-- Quand un cadre te plaît, dis à quelle série l'attribuer.
	test_frames = {
		-- Vide en version publique (à vider avant upload). Ajouter ici les cadres à essayer avec /valour_preview.
		{ id = "pig", texture = "fov_pig", size = { 123.4, 145 }, offset = { 0, -63, 0 } },
		{ id = "rat", texture = "fov_rat", size = { 119.9, 145 }, offset = { 0, -66, 0 } },
		{ id = "wolf", texture = "fov_wolf", size = { 121.3, 145 }, offset = { 0, -63, 0 } },
		{ id = "desert_t01", texture = "fov_desert_t01", size = { 110.3, 142 }, offset = { 0, -56.25, 0 } },
		{ id = "desert_t02", texture = "fov_desert_t02", size = { 112.3, 142 }, offset = { 0, -56.5, 0 } },
		{ id = "desert_t03", texture = "fov_desert_t03", size = { 111.4, 138 }, offset = { 0, -59.25, 0 } },
		{ id = "torii_t01", texture = "fov_torii_t01", size = { 124.1, 130 }, offset = { 0, -59.5, 0 } },
		{ id = "torii_t02", texture = "fov_torii_t02", size = { 125.8, 132 }, offset = { 0, -60, 0 } },
		{ id = "torii_t03", texture = "fov_torii_t03", size = { 125.8, 132 }, offset = { 0, -60, 0 } },
		{ id = "wyverns", texture = "fov_wyverns", size = { 116.6, 113 }, offset = { 0, -55.25, 0 } },
		{ id = "foret", texture = "fov_foret", size = { 119, 113.2 }, offset = { 0, -55.7, 0 } },
		{ id = "glace", texture = "fov_glace", size = { 116.5, 118 }, offset = { 0, -60.5, 0 } },
		{ id = "crow_t01", texture = "fov_crow_t01", size = { 109.7, 118 }, offset = { 0, -55.5, 0 } },
		{ id = "crow_t02", texture = "fov_crow_t02", size = { 109.7, 113 }, offset = { 0, -52.5, 0 } },
		{ id = "crow_t03", texture = "fov_crow_t03", size = { 114.4, 117 }, offset = { 0, -58.25, 0 } },
	},

	-- Fichiers de matériaux (tes textures), chargés si use_custom_textures = true.
	custom_materials = {
		"materials/frames_of_valour/frames",
	},
}
