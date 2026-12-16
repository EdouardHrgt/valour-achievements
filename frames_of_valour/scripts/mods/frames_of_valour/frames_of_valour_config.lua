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
	debug_log_portraits = true,

	-- true = les paliers qui ont une `texture` l'utilisent (tes propres images).
	-- false = tous les paliers utilisent leur cadre provisoire `frame` (cadres du jeu).
	use_custom_textures = true,
	-- ⚠ Avant de publier : debug_unlock_all = false, debug_target_scale = 1,
	--   debug_test_targets = false et debug_log_portraits = false.

	-- true = remplace les seuils par ceux de `test_targets` ci-dessous (test en jeu
	-- en 1 ou 2 parties), et active la commande /valour_reset (remise à zéro).
	-- Les séries / paliers absents de la liste gardent leurs seuils normaux.
	debug_test_targets = true,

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
		guardian_angel = { 10, 100, 150 },
		touch_some_grass = { 15 },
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
			name = { en = "Valorous Welcome", fr = "Accueil valeureux" },
			desc = { en = "Install Valour Achievements.", fr = "Installer Valour Achievements." },
			tiers = {
				{ target = 0, frame = "frame_0027", texture = "fov_wolves_t01", size = { 138, 119 }, offset = { 0, -54, 0 } }, -- loups gris-bleu, anneau or
			},
		},
		{
			id = "veteran",
			scope = "personal",
			source = { playtime = true },
			name = { en = "Veteran of the Modded Realm", fr = "Vétéran du royaume moddé" },
			desc = { en = "Spend %s hours in missions.", fr = "Passer %s heures en mission." },
			-- Cadres « épées » : cuivre (1 h, pour accrocher les nouveaux joueurs), vert, bleu, rouge, puis or.
			-- Sans use_custom_textures : cadres de la Geheimnisnacht.
			tiers = {
				{ target = 1,   frame = "frame_0028", texture = "fov_swords_t05", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 5,   frame = "frame_geheimnisnacht_03", layers = { 1 }, texture = "fov_swords_t01", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 25,  frame = "frame_geheimnisnacht_03", layers = { 1, 4 }, texture = "fov_swords_t02", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 50,  frame = "frame_geheimnisnacht_03", texture = "fov_swords_t03", size = { 152, 158 }, offset = { 0, -78, 0 } },
				{ target = 100, frame = "frame_geheimnisnacht_04", texture = "fov_swords_t04b", size = { 152, 158 }, offset = { 0, -78, 0 } },
			},
		},
		{
			id = "sigmars_hand",
			scope = "personal",
			source = { stat = "kills_melee" },
			name = { en = "Sigmar's Hand", fr = "Main de Sigmar" },
			desc = { en = "Kill %s enemies in melee.", fr = "Tuer %s ennemis au corps à corps." },
			-- Série « crânes » retouchée (planche Skulls_bench, runes et ailes dorées), texture en 2x.
			tiers = {
				{ target = 5000, frame = "frame_0001", texture = "fov_skulls_bench01", size = { 123, 125 }, offset = { 0, -60, 0 } },
				{ target = 10000, frame = "frame_0002", texture = "fov_skulls_bench02", size = { 130, 138 }, offset = { 0, -60, 0 } },
				{ target = 50000, frame = "frame_0003", texture = "fov_skulls_bench03", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 100000, frame = "frame_0004", texture = "fov_skulls_bench04", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 150000, frame = "frame_0005", texture = "fov_skulls_bench05", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 200000, frame = "frame_0008", texture = "fov_skulls_bench06", size = { 128, 138 }, offset = { 0, -60, 0 } },
				{ target = 250000, frame = "frame_0009", texture = "fov_skulls_bench07", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 300000, frame = "frame_0010", texture = "fov_skulls_bench08", size = { 129, 138 }, offset = { 0, -60, 0 } },
				{ target = 400000, frame = "frame_0011", texture = "fov_skulls_bench09", size = { 127, 138 }, offset = { 0, -60, 0 } },
				{ target = 500000, frame = "frame_0012", texture = "fov_skulls_bench10", size = { 128, 140 }, offset = { 0, -63, 0 } },
			},
		},
		{
			id = "skulls",
			scope = "personal",
			source = { stat = "headshots" },
			name = { en = "Skull Collector", fr = "Collectionneur de crânes" },
			desc = { en = "Land %s headshots.", fr = "Réussir %s headshots." },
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
			name = { en = "Sharpshooter", fr = "Fine gâchette" },
			desc = { en = "Kill %s enemies at range.", fr = "Tuer %s ennemis à distance." },
			-- Série « magie bleue » (dessins II et III).
			tiers = {
				{ target = 5000,  frame = "frame_0014", texture = "fov_bluemagic_t02", size = { 129, 133 }, offset = { 0, -64, 0 } },
				{ target = 10000, frame = "frame_0015", texture = "fov_bluemagic_t03", size = { 140, 150 }, offset = { 0, -72, 0 } },
			},
		},
		{
			id = "elite_breakers",
			scope = "personal",
			source = { kills = "elites" },
			name = { en = "Elite Breakers", fr = "Briseurs d'élite" },
			desc = { en = "Kill %s elites.", fr = "Tuer %s élites." },
			-- Anneaux lumineux verts (circles green).
			tiers = {
				{ target = 2000,  frame = "frame_0024", texture = "fov_circles_green_t01", size = { 116, 136 }, offset = { 0, -62, 0 } },
				{ target = 10000, frame = "frame_0025", texture = "fov_circles_green_t02", size = { 130, 130 }, offset = { 0, -60, 0 } },
				{ target = 25000, frame = "frame_0026", texture = "fov_circles_green_t03", size = { 134, 132 }, offset = { 0, -62, 0 } },
			},
		},
		{
			id = "special_hunters",
			scope = "personal",
			source = { kills = "specials" },
			name = { en = "Special Hunters", fr = "Traqueurs de spéciaux" },
			desc = { en = "Kill %s specials.", fr = "Tuer %s spéciaux." },
			-- Anneaux argent (circles silver).
			tiers = {
				{ target = 500,  frame = "frame_0016", texture = "fov_circles_silver_t01", size = { 124, 145 }, offset = { 0, -69.5, 0 } }, -- agrandi : sans halo, l'anneau doit couvrir les coins du portrait
				{ target = 2500, frame = "frame_0017", texture = "fov_circles_silver_t02", size = { 130, 130 }, offset = { 0, -60, 0 } },
				{ target = 5000, frame = "frame_0034", texture = "fov_circles_silver_t03", size = { 134, 132 }, offset = { 0, -62, 0 } },
			},
		},
		{
			id = "monster_slayers",
			scope = "personal",
			source = { kills = "monsters" },
			name = { en = "Monster Slayers", fr = "Tueurs de monstres" },
			desc = { en = "Kill %s monsters (killing blow).", fr = "Tuer %s monstres (coup fatal)." },
			-- Anneaux lumineux bleus (circles blue).
			tiers = {
				{ target = 5,  frame = "frame_0029", texture = "fov_circles_blue_t01", size = { 116, 136 }, offset = { 0, -62, 0 } },
				{ target = 25, frame = "frame_0036", texture = "fov_circles_blue_t02", size = { 130, 130 }, offset = { 0, -60, 0 } },
				{ target = 50, frame = "frame_0037", texture = "fov_circles_blue_t03", size = { 134, 132 }, offset = { 0, -62, 0 } },
			},
		},
		{
			-- Tout seigneur tué par l'équipe pendant une mission du joueur compte
			-- (le coup fatal est trop aléatoire sur un seigneur).
			id = "lord_slayer",
			scope = "personal",
			source = { kills = "lords", team = true },
			name = { en = "Lord Slayer", fr = "Tueur de seigneurs" },
			desc = { en = "Defeat %s lords with your team.", fr = "Vaincre %s seigneurs avec ton équipe." },
			tiers = {
				{ target = 10, frame = "frame_0032", texture = "fov_drakes", size = { 124, 140 }, offset = { 0, -64, 0 } }, -- drakes de pierre
			},
		},
		{
			id = "guardian_angel",
			scope = "personal",
			-- Points de vie rendus aux alliés (trousse, talents, auras...), soins réellement utiles uniquement.
			source = { heal_given = true },
			name = { en = "Guardian Angel", fr = "Ange gardien" },
			desc = { en = "Restore %s health to your allies.", fr = "Rendre %s points de vie à vos alliés." },
			-- Série « tank ».
			tiers = {
				{ target = 1000, frame = "frame_0006", texture = "fov_guardian_t01", size = { 114, 146 }, offset = { 0, -71.0, 0 } },
				{ target = 5000, frame = "frame_0007", texture = "fov_guardian_t02", size = { 114, 146 }, offset = { 0, -71.5, 0 } },
				{ target = 10000, frame = "frame_0013", texture = "fov_guardian_t03", size = { 114, 150 }, offset = { 0, -72.5, 0 } },
			},
		},

		-- ===================== UNE SEULE MISSION GAGNÉE =====================
		{
			-- Un seul palier : gagner une mission qui a duré plus d'une heure.
			id = "touch_some_grass",
			scope = "team_run",
			source = { run_time = true },
			require_victory = true,
			name = { en = "Touch Some Grass", fr = "Va toucher de l'herbe" },
			desc = {
				en = "Win a mission that lasted more than %s minutes.",
				fr = "Gagner une mission qui a duré plus de %s minutes.",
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
			name = { en = "Hall of Valour", fr = "Panthéon de la vaillance" },
			desc = {
				en = "Complete every other Valour achievement (%s tiers).",
				fr = "Compléter tous les autres succès Valour (%s paliers).",
			},
			tiers = {
				{ target = 0, frame = "frame_0031", texture = "fov_bear", size = { 124, 145 }, offset = { 0, -68, 0 } }, -- tête d'ours blanc
			},
		},
	},

	-- ===================== CADRES À L'ESSAI =====================
	-- Pas liés à un succès : visibles seulement avec /valour_preview test_<id>
	-- (ex : /valour_preview test_tank_t01). Nécessite use_custom_textures = true.
	-- Quand un cadre te plaît, dis à quelle série l'attribuer.
	test_frames = {
		-- Anneaux lumineux glace (circles ice), pour de futurs succès.
		{ id = "circles_ice_t01", texture = "fov_circles_ice_t01", size = { 116, 136 }, offset = { 0, -62, 0 } },
		{ id = "circles_ice_t02", texture = "fov_circles_ice_t02", size = { 130, 130 }, offset = { 0, -60, 0 } },
		{ id = "circles_ice_t03", texture = "fov_circles_ice_t03", size = { 134, 132 }, offset = { 0, -62, 0 } },
		-- Lions blancs (anneau + deux têtes), à attribuer.
		{ id = "lions_t02", texture = "fov_lions_t02", size = { 134, 116 }, offset = { 0, -54.5, 0 } },   -- lions blancs, anneau or
		-- Grille de mesure : carré de 10 unités, lignes jaunes à x = ±40 et y = ±50,
		-- vertes au centre, contour rouge = forme du portrait supposée par Claude.
		{ id = "calibration", texture = "fov_calibration", size = { 150, 180 }, offset = { 0, -90, 0 } },
	},

	-- Fichiers de matériaux (tes textures), chargés si use_custom_textures = true.
	custom_materials = {
		"materials/frames_of_valour/frames",
	},
}
