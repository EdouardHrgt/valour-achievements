--[[
	=====================================================================
	  FRAMES OF VALOUR - script principal
	=====================================================================
	Fonctionnement général :
	  1. On déclare un cadre par palier dans la table du jeu UIPlayerPortraitFrameSettings.
	  2. On compte la progression en se branchant ("hook") sur les fonctions
	     de statistiques du jeu (celles qui alimentent le tableau des scores).
	  3. Quand un seuil est atteint, le palier est débloqué et sauvegardé.
	  4. On hooke CosmeticSystem.get_equipped_frame pour que le HUD affiche
	     notre cadre à la place de celui du jeu.
	  5. Les joueurs qui ont le mod s'échangent leur cadre via le réseau VMF.

	Doc VMF : https://vmf-docs.verminti.de
	Code du jeu : https://github.com/Aussiemon/Vermintide-2-Source-Code

	Rappel Lua : "local" = variable visible seulement dans ce fichier,
	"~=" veut dire "différent de", ".." concatène des chaînes, et les
	tableaux commencent à l'index 1.
]]

local mod = get_mod("frames_of_valour")

-- =====================================================================
-- 0. Branchements "quand c'est prêt"
-- =====================================================================
-- Beaucoup d'écrans du jeu (HUD, Tab, livre des succès...) ne sont chargés
-- qu'en cours de partie. On ne se branche sur une classe du jeu que lorsqu'elle
-- existe vraiment : on réessaie régulièrement tant qu'elle n'est pas là.
-- kind = "hook" (on peut changer le résultat) ou "hook_safe" (on observe seulement).
local pending_hooks = {}

local function apply_pending_hooks()
	for i = #pending_hooks, 1, -1 do
		local entry = pending_hooks[i]
		local object = rawget(_G, entry.class_name)

		if type(object) == "table" and type(object[entry.method]) == "function" then
			mod[entry.kind](mod, object, entry.method, entry.callback)
			table.remove(pending_hooks, i)
		end
	end
end

local function hook_when_ready(kind, class_name, method, callback)
	pending_hooks[#pending_hooks + 1] = {
		kind = kind,
		class_name = class_name,
		method = method,
		callback = callback,
	}
	apply_pending_hooks()
end

local CONFIG = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_defs")
local SERIES = CONFIG.series
local TIERS = CONFIG.tiers

-- Taille et position par défaut d'un cadre texturé (comme les cadres officiels).
local TEXTURE_SIZE = { 126, 138 }
local TEXTURE_OFFSET = { 0, -60, 0 }

-- Index pour retrouver vite une série ou un palier par son id.
local SERIES_BY_ID, TIER_BY_ID = {}, {}
for _, series in ipairs(SERIES) do SERIES_BY_ID[series.id] = series end
for _, tier in ipairs(TIERS) do TIER_BY_ID[tier.id] = tier end

-- Séries rangées par statistique suivie : { ["stat:headshots"] = { série, ... } }
local SERIES_BY_KEY = {}
for _, series in ipairs(SERIES) do
	SERIES_BY_KEY[series.key] = SERIES_BY_KEY[series.key] or {}
	table.insert(SERIES_BY_KEY[series.key], series)
end

-- Statistiques du jeu à surveiller (tout le reste est ignoré tout de suite).
local WATCHED_STATS = { kills_per_breed = true, revives = true, kills_melee = true, kills_ranged = true, headshots = true }
for _, series in ipairs(SERIES) do
	if series.source.stat then
		WATCHED_STATS[series.source.stat] = true
	end
end

-- Nom sous lequel un palier est enregistré dans la table du jeu.
-- Le préfixe "fov_" évite tout conflit avec les cadres officiels.
local function frame_settings_name(tier_id)
	return "fov_" .. tier_id
end

-- =====================================================================
-- 1. Déclaration des cadres
-- =====================================================================

local function register_frame(tier)
	local layers

	if tier.frame.texture then
		-- Ta propre image : une seule couche.
		layers = {
			{
				layer = 10,
				texture = tier.frame.texture,
				color = { 255, 255, 255, 255 },
				size = table.clone(tier.frame.size or TEXTURE_SIZE),
				offset = table.clone(tier.frame.offset or TEXTURE_OFFSET),
			},
		}
	else
		-- Cadre provisoire : copie d'un cadre du jeu (sinon on modifierait l'original !).
		local base = UIPlayerPortraitFrameSettings[tier.frame.frame]

		if not base then
			mod:warning("Cadre introuvable : '%s' (palier %s). Utilisation de 'default'.",
				tostring(tier.frame.frame), tier.id)
			base = UIPlayerPortraitFrameSettings.default
		end

		layers = table.clone(base)

		-- Ne garder que certaines couches du cadre du jeu (ex : { 1, 4 }).
		if tier.frame.layers then
			local kept = {}

			for _, index in ipairs(tier.frame.layers) do
				if layers[index] then
					kept[#kept + 1] = layers[index]
				else
					mod:warning("Couche %s introuvable dans '%s' (palier %s).",
						tostring(index), tostring(tier.frame.frame), tier.id)
				end
			end

			layers = kept
		end
	end

	-- Teinte de toutes les couches...
	if tier.frame.color then
		for _, layer in ipairs(layers) do
			layer.color = table.clone(tier.frame.color)
		end
	end

	-- ...ou couche par couche. Les numéros sont ceux du cadre d'ORIGINE
	-- (avant le filtre `layers`).
	if tier.frame.layer_colors and not tier.frame.texture then
		local base = UIPlayerPortraitFrameSettings[tier.frame.frame] or {}
		local order = tier.frame.layers or {}

		if #order == 0 then
			for index = 1, #base do order[index] = index end
		end

		for position, original_index in ipairs(order) do
			local color = tier.frame.layer_colors[original_index]

			if color and layers[position] then
				layers[position].color = table.clone(color)
			end
		end
	end

	-- Couches ajoutées par-dessus (ex : gemmes).
	for _, extra in ipairs(tier.frame.extra_layers or {}) do
		local layer = table.clone(extra)
		layer.layer = layer.layer or 12
		layer.color = layer.color or { 255, 255, 255, 255 }
		layers[#layers + 1] = layer
	end

	UIPlayerPortraitFrameSettings[frame_settings_name(tier.id)] = layers
end

for _, tier in ipairs(TIERS) do
	register_frame(tier)
end

-- Cadres à l'essai (config.test_frames) : enregistrés sous "fov_test_<id>",
-- visibles seulement avec /valour_preview test_<id>.
if CONFIG.use_custom_textures then
	for _, test in ipairs(CONFIG.test_frames or {}) do
		register_frame({
			id = "test_" .. test.id,
			frame = { texture = test.texture, size = test.size, offset = test.offset },
		})
	end
end

-- Textures personnalisées : on ajoute nos matériaux à la liste que le jeu
-- injecte dans chaque interface créée (UIRenderer._injected_material_sets).
-- Le package du mod (qui contient ces matériaux) est chargé avant ce script.
local function inject_materials()
	if not CONFIG.use_custom_textures then
		return
	end

	local injected = rawget(_G, "UIRenderer") and UIRenderer._injected_material_sets

	if not injected then
		mod:warning("UIRenderer._injected_material_sets introuvable : les textures personnalisées ne s'afficheront pas.")
		return
	end

	for _, material in ipairs(CONFIG.custom_materials or {}) do
		if not table.contains(injected, material) then
			injected[#injected + 1] = material
		end
	end
end

local function remove_materials()
	local injected = rawget(_G, "UIRenderer") and UIRenderer._injected_material_sets

	if injected then
		for _, material in ipairs(CONFIG.custom_materials or {}) do
			for i = #injected, 1, -1 do
				if injected[i] == material then
					table.remove(injected, i)
				end
			end
		end
	end
end

inject_materials()

-- =====================================================================
-- 2. Progression sauvegardée
-- =====================================================================
-- mod:get / mod:set lisent et écrivent dans le fichier de config du jeu
-- (%AppData%\Fatshark\Vermintide 2\user_settings.config). VMF écrit sur le
-- disque à chaque changement d'état du jeu (chargement de mission, etc.).
--
-- progress.values[id_série]    = cumul personnel (secondes pour le temps de jeu)
-- progress.unlocked[id_palier] = true

--
-- SIGNATURE : chaque valeur enregistrée est accompagnée d'une empreinte calculée
-- avec une clé propre au mod. Une valeur modifiée à la main dans le fichier n'a
-- plus la bonne empreinte : elle est ignorée au chargement (remise à zéro).
-- Ce n'est pas inviolable (le code du mod est lisible), mais ça empêche de
-- tricher en deux clics avec le Bloc-notes.

local SIGNATURE_KEY = "fov|v1|9c2e7a41"

-- Empreinte d'une chaîne : deux hachages simples sur 32 bits, en hexadécimal.
local function fingerprint(text)
	local h1, h2 = 5381, 52711

	for i = 1, #text do
		local byte = text:byte(i)
		h1 = (h1 * 33 + byte) % 4294967296
		h2 = (h2 * 31 + byte * 7 + i) % 4294967296
	end

	return string.format("%08x%08x", h1, h2)
end

local function sign(kind, key, value)
	return fingerprint(SIGNATURE_KEY .. "|" .. kind .. "|" .. key .. "|" .. tostring(value))
end

local progress = { values = {}, unlocked = {}, unlocked_at = {}, claimed = {} }
local tampered = false

do
	local saved = mod:get("progress") or {}
	local sigs = saved.sigs

	for key, value in pairs(saved.values or {}) do
		-- Ancien format sans signature (avant cette version) : accepté une fois.
		if not sigs or sigs["v:" .. key] == sign("v", key, value) then
			progress.values[key] = value
		else
			tampered = true
		end
	end

	for key in pairs(saved.unlocked or {}) do
		if not sigs or sigs["u:" .. key] == sign("u", key, true) then
			progress.unlocked[key] = true
		else
			tampered = true
		end
	end

	-- Récompenses « réclamées » dans le livre (clic sur le succès, comme les officiels).
	for key in pairs(saved.claimed or {}) do
		if progress.unlocked[key] and sigs and sigs["c:" .. key] == sign("c", key, true) then
			progress.claimed[key] = true
		end
	end

	-- Date d'obtention (secondes depuis 1970), signée elle aussi.
	for key, timestamp in pairs(saved.unlocked_at or {}) do
		if progress.unlocked[key] and sigs and sigs["t:" .. key] == sign("t", key, timestamp) then
			progress.unlocked_at[key] = timestamp
		end
	end
end

-- Happy Hour (ex-Ange gardien) comptait avant les PV rendus aux alliés ; il compte maintenant les
-- potions bues. L'ancienne valeur est effacée une fois (paliers déjà obtenus conservés).
if progress.values["migration:guardian_potions"] == nil then
	progress.values.guardian_angel = nil
	progress.values["stats:heal_given"] = nil
	progress.values["migration:guardian_potions"] = 1
end

if tampered then
	mod:warning("Progression modifiée hors du jeu détectée : les valeurs concernées ont été ignorées.")
end

local function save_progress()
	-- Les valeurs sont enregistrées en nombres entiers, pour que la signature
	-- reste identique après passage par le fichier de config.
	local saved = { values = {}, unlocked = {}, sigs = {} }

	for key, value in pairs(progress.values) do
		local stored = math.floor(value)
		saved.values[key] = stored
		saved.sigs["v:" .. key] = sign("v", key, stored)
	end

	for key in pairs(progress.unlocked) do
		saved.unlocked[key] = true
		saved.sigs["u:" .. key] = sign("u", key, true)
	end

	saved.claimed = {}

	for key in pairs(progress.claimed) do
		saved.claimed[key] = true
		saved.sigs["c:" .. key] = sign("c", key, true)
	end

	saved.unlocked_at = {}

	for key, timestamp in pairs(progress.unlocked_at) do
		local stored = math.floor(timestamp)
		saved.unlocked_at[key] = stored
		saved.sigs["t:" .. key] = sign("t", key, stored)
	end

	mod:set("progress", saved)
end

local function is_unlocked(tier_id)
	return CONFIG.debug_unlock_all or progress.unlocked[tier_id] == true
end

-- Cadre « possédé » : succès débloqué ET récompense réclamée dans le livre.
-- Seuls ces cadres sont dans l'inventaire et peuvent être affichés.
local function is_owned(tier_id)
	return CONFIG.debug_unlock_all or (progress.unlocked[tier_id] == true and progress.claimed[tier_id] == true)
end

-- Compteurs de la mission en cours, pour toute l'équipe : { ["kills:elites"] = 12, ... }
-- Remis à zéro à chaque chargement de niveau.
local run = {}

-- Valeur actuelle d'une série (cumul perso ou total d'équipe de la mission).
-- Nombre de paliers obtenus comptant pour un succès final :
-- « Hall of Valour » = tous hors Onslaught, « Unbroken » = ceux des séries Onslaught.
local function count_other_unlocked(meta_series)
	local onslaught = meta_series and meta_series.source.meta == "onslaught"
	local count = 0

	for tier_id in pairs(progress.unlocked) do
		local tier = TIER_BY_ID[tier_id]
		local key = tier and tier.series.key

		if key and key ~= "meta" and ((key == "maps") == onslaught) then
			count = count + 1
		end
	end

	-- Missions à gagner en plus (Unbroken : Skittergate, n'importe quel Onslaught).
	for _, level in ipairs(meta_series and meta_series.source.extra_maps or {}) do
		if progress.values["map:ons:" .. level] == 1 then
			count = count + 1
		end
	end

	return count
end

local function series_value(series)
	if series.key == "meta" then
		return count_other_unlocked(series)
	end

	if series.scope == "team_run" then
		return run[series.key] or 0
	end

	return progress.values[series.id] or 0
end

-- =====================================================================
-- 3. Déblocage
-- =====================================================================

local broadcast_frame -- définie plus bas (section 6)
local refresh_inventory -- définie plus bas (section 6 ter)
local check_meta -- définie juste après check_series

local function unlock(tier)
	if progress.unlocked[tier.id] then
		return
	end

	progress.unlocked[tier.id] = true

	-- Le module "os" n'est pas forcément disponible dans le jeu : on vérifie.
	local os_lib = rawget(_G, "os")

	if os_lib and os_lib.time then
		progress.unlocked_at[tier.id] = os_lib.time()
	end

	save_progress()

	mod:echo("%s", mod:localize("msg_unlocked", mod:localize("ach_name_" .. tier.id)))

	-- Nouvel objet (ou objet amélioré) dans l'inventaire des portraits.
	if refresh_inventory then
		refresh_inventory()
	end

	-- Si le joueur affiche cette série, son cadre vient de changer : on prévient les autres.
	if broadcast_frame and mod:get("equipped_frame") == "series_" .. tier.series.id then
		broadcast_frame()
	end

	-- Un palier de plus : le succès final est peut-être atteint.
	if tier.series.key ~= "meta" and check_meta then
		check_meta()
	end
end

-- Succès Onslaught : une carte gagnée dans une difficulté = progress.values["map:<difficulté>:<carte>"] = 1.
local VARIANT_RANK = { ons = 1, onsplus = 2, onssquared = 3 }

local function map_won(variant, level)
	return progress.values["map:" .. variant .. ":" .. level] == 1
end

local function maps_done(series, variant)
	local done = 0

	for _, level in ipairs(series.source.maps) do
		if map_won(variant, level) then
			done = done + 1
		end
	end

	return done
end

-- Vérifie les paliers d'une série.
-- `at_victory` = true quand on est appelé en fin de mission gagnée.
local function check_series(series, at_victory)
	if series.key == "maps" then
		for _, tier_id in ipairs(series.tier_ids) do
			local tier = TIER_BY_ID[tier_id]

			if not progress.unlocked[tier_id] and maps_done(series, tier.variant) >= #series.source.maps then
				unlock(tier)
			end
		end

		return
	end

	-- "au plus" n'a de sens qu'en fin de mission : on ne vérifie qu'à la victoire.
	if (series.require_victory or series.at_most) and not at_victory then
		return
	end

	local value = series_value(series)

	for _, tier_id in ipairs(series.tier_ids) do
		if not progress.unlocked[tier_id] then
			local tier = TIER_BY_ID[tier_id]
			local reached

			if series.at_most then
				reached = value <= tier.target
			else
				reached = value >= tier.target
			end

			if reached then
				unlock(tier)
			end
		end
	end
end

check_meta = function()
	for _, series in ipairs(SERIES_BY_KEY.meta or {}) do
		check_series(series)
	end
end

-- Carte gagnée dans une difficulté Onslaught : valide aussi les difficultés plus basses.
local function record_map_win(level, variant)
	local rank = VARIANT_RANK[variant]

	if not rank or not level then
		return false
	end

	for other, other_rank in pairs(VARIANT_RANK) do
		if other_rank <= rank then
			progress.values["map:" .. other .. ":" .. level] = 1
		end
	end

	for _, series in ipairs(SERIES_BY_KEY.maps or {}) do
		check_series(series)
	end

	check_meta() -- Unbroken compte aussi Skittergate, qui n'a pas de palier à lui

	save_progress()

	return true
end

mod._record_map_win = record_map_win -- pour les tests
mod._maps_done = maps_done

-- Ajoute `amount` à une statistique suivie.
-- `is_local` = la stat concerne le joueur local (pour les séries personnelles).
-- Statistiques (onglet « Valour Stats » du livre) : cumuls enregistrés dans
-- progress.values sous "stats:<nom>". Personnelles, sauf les seigneurs (équipe).
local PERSONAL_STATS = {
	["stat:kills_melee"] = "melee",
	["stat:kills_ranged"] = "ranged",
	["stat:headshots"] = "headshots",
	["kills:elites"] = "elites",
	["kills:specials"] = "specials",
	["kills:monsters"] = "monsters",
	["stat:revives"] = "revives",
}

local function add_stat(name, amount)
	local key = "stats:" .. name
	progress.values[key] = (progress.values[key] or 0) + amount
end

local function add_to(key, amount, is_local)
	run[key] = (run[key] or 0) + amount

	if is_local and PERSONAL_STATS[key] then
		add_stat(PERSONAL_STATS[key], amount)
	elseif key == "kills:lords" then
		add_stat("lords", amount) -- seigneurs : toute l'équipe, comme Lord Slayer
	end

	local series_list = SERIES_BY_KEY[key]

	if not series_list then
		return
	end

	for _, series in ipairs(series_list) do
		if series.scope == "personal" then
			-- team = true : les kills de l'équipe comptent aussi (mission du joueur).
			if is_local or series.source.team then
				progress.values[series.id] = (progress.values[series.id] or 0) + amount
				check_series(series)
			end
		else
			check_series(series)
		end
	end
end

-- Succès offerts dès l'installation (« Accueil valeureux ») : débloqués au chargement.
do
	local granted = false
	local os_lib = rawget(_G, "os")

	for _, series in ipairs(SERIES_BY_KEY.welcome or {}) do
		for _, tier_id in ipairs(series.tier_ids) do
			if not progress.unlocked[tier_id] then
				progress.unlocked[tier_id] = true

				if os_lib and os_lib.time then
					progress.unlocked_at[tier_id] = os_lib.time()
				end

				granted = true
			end
		end
	end

	-- Succès final déjà mérité (ex : paliers obtenus avant son ajout).
	for _, series in ipairs(SERIES_BY_KEY.meta or {}) do
		local value = series_value(series)

		for _, tier_id in ipairs(series.tier_ids) do
			if not progress.unlocked[tier_id] and value >= TIER_BY_ID[tier_id].target then
				progress.unlocked[tier_id] = true

				if os_lib and os_lib.time then
					progress.unlocked_at[tier_id] = os_lib.time()
				end

				granted = true
			end
		end
	end

	if granted then
		save_progress()
	end
end

-- =====================================================================
-- 4. Contexte (en mission ? Versus ?) et catégories d'ennemis
-- =====================================================================

local function in_mission()
	-- Managers.state.game_mode n'existe que pendant une partie,
	-- et DamageUtils.is_in_inn vaut true dans le Keep.
	return Managers.state ~= nil
		and Managers.state.game_mode ~= nil
		and not (rawget(_G, "DamageUtils") and DamageUtils.is_in_inn)
end

local function is_versus()
	local mechanism = Managers.mechanism
	return mechanism ~= nil and mechanism:current_mechanism_name() == "versus"
end

-- Les succès ne comptent qu'en campagne (missions classiques, y compris
-- événements et contrats) : ni Versus, ni Chaos Wastes, ni Weaves.
local function is_campaign()
	local mechanism = Managers.mechanism

	if mechanism and mechanism:current_mechanism_name() ~= "adventure" then
		return false
	end

	local game_mode = Managers.state and Managers.state.game_mode
	local ok, key = pcall(function()
		return game_mode:game_mode_key()
	end)

	return not (ok and key == "weave")
end

-- Élites et spéciaux : listes du tableau des scores de fin de partie (ScoreboardHelper),
-- pour compter exactement comme le jeu. Monstres : liste de la config.
local CATEGORY_BREEDS = { elites = {}, specials = {}, monsters = {}, lords = {} }

-- Succès sur des ennemis précis (source.breeds) : une catégorie par succès,
-- comptée sous "kills:<id du succès>".
for _, series in ipairs(SERIES) do
	if series.source.breeds then
		local set = {}

		for _, breed_name in ipairs(series.source.breeds) do
			set[breed_name] = true
		end

		CATEGORY_BREEDS[series.id] = set
	end
end
local categories_loaded = false

for _, breed_name in ipairs(CONFIG.monster_breeds) do
	CATEGORY_BREEDS.monsters[breed_name] = true
end

for _, breed_name in ipairs(CONFIG.lord_breeds or {}) do
	CATEGORY_BREEDS.lords[breed_name] = true
end

-- Diagnostic /valour_debug_kills : écrit dans le journal (console_logs), préfixe [fov_debug] :
--   - en début de mission (au 1er kill) : hôte ou non, carte, mode, joueurs (toi / humain / bot) ;
--   - chaque type d'ennemi tué (une fois par mission), et chaque monstre / seigneur / boss à chaque fois,
--     avec le joueur qui a le kill (source 1 : statistique kills_per_breed) ;
--   - en parallèle, les morts de monstres / seigneurs / boss vues par StatisticsUtil.register_kill
--     (source 2), pour savoir laquelle fonctionne quand on n'est pas l'hôte.
-- Le réglage est mémorisé : il reste actif au prochain lancement tant qu'on ne le coupe pas.
-- Seulement avec les commandes de développement (debug_commands dans la config).
local debug_kills = CONFIG.debug_commands == true and mod:get("debug_kills") == true
local debug_seen = {}
local debug_header_done = false

local function dbg(fmt, ...)
	print("[fov_debug] " .. string.format(fmt, ...))
end

local function safe(fn, fallback)
	local ok, value = pcall(fn)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

-- Qui se cache derrière un stats_id : "you", "human:<nom>", "bot:<nom>" ou "unknown".
local function describe_stats_id(stats_id)
	return safe(function()
		for _, player in pairs(Managers.player:players()) do
			if player:stats_id() == stats_id then
				local name = tostring(safe(function() return player:name() end, "?"))

				if player.local_player then
					return "you:" .. name
				elseif player.bot_player then
					return "bot:" .. name
				end

				return "human:" .. name
			end
		end
	end, "unknown:" .. tostring(stats_id))
end

local function is_big_breed(breed_name)
	if CATEGORY_BREEDS.monsters[breed_name] or CATEGORY_BREEDS.lords[breed_name] then
		return true
	end

	local breeds = rawget(_G, "Breeds")
	local breed = breeds and breeds[breed_name]
	return breed ~= nil and (breed.boss == true or breed.is_boss == true)
end

local function debug_header()
	if debug_header_done then
		return
	end

	debug_header_done = true
	dbg("=== mission : is_server=%s level=%s mechanism=%s game_mode=%s ===",
		tostring(safe(function() return Managers.player.is_server end, "?")),
		tostring(safe(function() return Managers.state.game_mode:level_key() end, "?")),
		tostring(safe(function() return Managers.mechanism:current_mechanism_name() end, "?")),
		tostring(safe(function() return Managers.state.game_mode:game_mode_key() end, "?")))

	safe(function()
		for _, player in pairs(Managers.player:players()) do
			dbg("player : %s stats_id=%s", describe_stats_id(player:stats_id()), tostring(player:stats_id()))
		end
		return true
	end)
end

local function log_kill(breed_name, stats_id)
	if not debug_kills or not breed_name then
		return
	end

	debug_header()

	local big = is_big_breed(breed_name)

	if debug_seen[breed_name] and not big then
		return
	end

	debug_seen[breed_name] = true

	local breeds = rawget(_G, "Breeds")
	local breed = breeds and breeds[breed_name]
	local killer = describe_stats_id(stats_id)

	dbg("stat kill : breed=%s killer=%s boss_flag=%s in_lord_list=%s in_monster_list=%s",
		tostring(breed_name), killer, tostring(breed and breed.boss or false),
		tostring(CATEGORY_BREEDS.lords[breed_name] == true), tostring(CATEGORY_BREEDS.monsters[breed_name] == true))

	if big then
		mod:echo("%s", mod:localize("msg_debug_kill", breed_name, killer))
	end
end

-- Source 2 : mort d'unité vue par StatisticsUtil.register_kill (si la fonction existe).
hook_when_ready("hook_safe", "StatisticsUtil", "register_kill", function(victim_unit, damage_data, statistics_db, is_server)
	if not debug_kills then
		return
	end

	local breed_name = safe(function()
		local breed = Unit.get_data(victim_unit, "breed")
		return breed and breed.name
	end, nil)

	if breed_name and is_big_breed(breed_name) then
		debug_header()
		dbg("register_kill : breed=%s is_server_arg=%s", tostring(breed_name), tostring(is_server))
	end
end)

local function load_categories()
	if categories_loaded or not rawget(_G, "ScoreboardHelper") then
		return
	end

	for _, topic in ipairs(ScoreboardHelper.scoreboard_topic_stats) do
		local target = (topic.name == "kills_elites" and CATEGORY_BREEDS.elites)
			or (topic.name == "kills_specials" and CATEGORY_BREEDS.specials)

		if target and topic.stat_types then
			for _, stat_type in ipairs(topic.stat_types) do
				if stat_type[1] == "kills_per_breed" then
					target[stat_type[2]] = true
				end
			end
		end
	end

	categories_loaded = true
end

-- =====================================================================
-- 5. Comptage
-- =====================================================================

-- Temps de jeu : VMF appelle mod.update à chaque frame (dt = durée de la frame).
local SAVE_INTERVAL = 60 -- secondes
local time_since_save = 0
local PLAYTIME_SERIES = SERIES_BY_KEY.playtime or {}

local time_since_hook_retry = 0

local safe_difficulty

-- Difficulté de la partie ("hardest" = Légende, "cataclysm", "cataclysm_2", "cataclysm_3"...).
safe_difficulty = function()
	local ok, difficulty = pcall(function()
		return Managers.state.difficulty:get_difficulty()
	end)

	return ok and type(difficulty) == "string" and difficulty or "unknown"
end


-- Fin d'une mission de campagne. Victoire : le jeu l'a déclarée (/win compris).
-- Défaite : écran de défaite (équipe éliminée) ou /restart. Quitter la partie
-- ou se déconnecter ne compte PAS (fréquent en moddé pour tester quelque chose).
local function finish_mission_stats(won)
	if not run.stats_mission or run.stats_done then
		return
	end

	run.stats_done = true
	add_stat((won and "won:" or "lost:") .. (run.difficulty or safe_difficulty()), 1)
	save_progress()
end

-- =====================================================================
-- Succès Onslaught : détection de la difficulté et des vraies victoires
-- =====================================================================
-- Onslaught et Onslaught Plus ajoutent leur marque au nom de la partie
-- ("||Onslaught|| Bobely") quelques secondes, au lancement depuis le Keep :
-- on la surveille au Keep et on la retient pour la mission.
-- Onslaught² : pas encore détecté (aucune marque trouvée).
local ONS = CONFIG.onslaught or {}
local ons_seen_tag = nil
local ons_watch_timer = 0

local function lobby_name()
	local ok, name = pcall(function()
		return Managers.state.network:lobby():lobby_data("unique_server_name")
	end)

	return ok and type(name) == "string" and name or ""
end

local function current_level_key()
	local ok, key = pcall(function()
		return Managers.state.game_mode:level_key()
	end)

	return ok and key or nil
end

local function lobby_ons_tag(name)
	if name:find("||OnslaughtPlus||", 1, true) then
		return "onsplus"
	elseif name:find("||Onslaught||", 1, true) then
		return "ons"
	end

	return nil
end

local function watch_ons_tag(dt)
	ons_watch_timer = ons_watch_timer + dt

	if ons_watch_timer < 0.2 then
		return
	end

	ons_watch_timer = 0

	if current_level_key() == "inn_level" then
		local tag = lobby_ons_tag(lobby_name())

		if tag then
			ons_seen_tag = tag
		end
	end
end

local function is_server()
	local ok, server = pcall(function()
		return Managers.player.is_server
	end)

	return ok and server == true
end

-- Client : la fin de mission se décide chez l'hôte. Vraie fin = une zone de fin activée.
local function end_zone_active()
	local ok, active = pcall(function()
		for _, ext in pairs(Managers.state.entity:get_entities("EndZoneExtension")) do
			if ext._activated then
				return true
			end
		end

		return false
	end)

	return ok and active
end

-- Victoire de campagne : compte pour les succès Onslaught si tout est réuni.
local function ons_victory()
	local variant = run.ons_variant

	if not variant then
		return
	end

	local legit = run.legit_end

	if not is_server() then
		legit = end_zone_active()
	end

	local minutes = (run.run_time or 0) / 60
	local kills = run["kills:total"] or 0

	if legit and minutes >= (ONS.min_minutes or 9) and kills >= (ONS.min_team_kills or 600) then
		record_map_win(current_level_key(), variant)
	end
end

-- Invités qui rejoignent en cours de mission : la marque du nom de partie a
-- déjà disparu. Le mod de l'hôte (s'il a aussi Valour Achievements) leur envoie
-- la difficulté Onslaught qu'il a vue au lancement.
local ons_received = nil -- { level = ..., variant = ... } reçu de l'hôte
local ONS_SHARE_INTERVAL = 15
local ons_share_timer = 0

mod:network_register("fov_ons_mode", function(sender_peer_id, level, variant)
	if is_server() or type(level) ~= "string" or not VARIANT_RANK[variant] then
		return
	end

	ons_received = { level = level, variant = variant }

	-- Mission déjà commencée chez nous sans marque vue : on prend celle de l'hôte.
	if run.stats_mission and run.difficulty == "cataclysm_3" and not run.ons_variant and level == current_level_key() then
		run.ons_variant = variant
	end
end)

local function share_ons_mode(recipient)
	if is_server() and run.ons_variant and in_mission() then
		mod:network_send("fov_ons_mode", recipient or "others", current_level_key(), run.ons_variant)
	end
end

mod.update = function(dt)
	watch_ons_tag(dt)

	if #pending_hooks > 0 then
		time_since_hook_retry = time_since_hook_retry + dt

		if time_since_hook_retry >= 1 then
			time_since_hook_retry = 0
			apply_pending_hooks()
		end
	end

	if not in_mission() or not is_campaign() then
		return
	end

	-- Durée de la mission en cours (remise à zéro à chaque chargement de niveau).
	run.run_time = (run.run_time or 0) + dt
	add_stat("playtime", dt)

	-- Mission de campagne en cours : sa difficulté servira au bilan victoire / défaite.
	if not run.stats_mission then
		run.stats_mission = true
		run.difficulty = safe_difficulty()

		if run.difficulty == "cataclysm_3" then
			run.ons_variant = ons_seen_tag
				or (ons_received and ons_received.level == current_level_key() and ons_received.variant)
				or nil
		end
	end

	-- Hôte : rappel régulier de la difficulté aux invités (un message envoyé juste
	-- à l'arrivée d'un joueur peut partir avant que VMF ne soit prêt chez lui).
	ons_share_timer = ons_share_timer + dt

	if ons_share_timer >= ONS_SHARE_INTERVAL then
		ons_share_timer = 0
		share_ons_mode()
	end

	for _, series in ipairs(PLAYTIME_SERIES) do
		progress.values[series.id] = (progress.values[series.id] or 0) + dt
	end

	time_since_save = time_since_save + dt

	if time_since_save >= SAVE_INTERVAL then
		time_since_save = 0
		save_progress()

		for _, series in ipairs(PLAYTIME_SERIES) do
			check_series(series)
		end
	end
end

-- Nouveau niveau chargé -> compteurs de mission à zéro.
mod.on_game_state_changed = function(status, state_name)
	apply_pending_hooks()

	if state_name == "StateIngame" and status == "enter" then
		run = {}

		if current_level_key() == "inn_level" then
			ons_seen_tag = nil -- retour au Keep : on attend le prochain lancement
			ons_received = nil
		end
		debug_seen = {}
		debug_header_done = false
		load_categories()

		if refresh_inventory then
			refresh_inventory()
		end
	end
end

-- Toutes les statistiques du jeu passent par increment_stat (+1) ou
-- modify_stat_by_amount (+montant, ex : dégâts). C'est ce qui alimente le
-- tableau des scores de fin de partie, pour TOUS les joueurs de l'équipe.
local function on_stat(stats_id, stat_name, sub_name, amount)
	if not WATCHED_STATS[stat_name] or not in_mission() or not is_campaign() then
		return
	end

	local local_player = Managers.player:local_player()
	local is_local = local_player ~= nil and local_player:stats_id() == stats_id

	if stat_name == "kills_per_breed" then
		-- sub_name = type d'ennemi tué (ex : "skaven_storm_vermin")
		load_categories()
		log_kill(sub_name, stats_id)
		add_to("kills:total", amount, is_local)

		for category, breeds in pairs(CATEGORY_BREEDS) do
			if breeds[sub_name] then
				add_to("kills:" .. category, amount, is_local)
			end
		end
	else
		add_to("stat:" .. stat_name, amount, is_local)
	end
end

-- hook_safe = notre fonction est appelée APRÈS l'originale, sans pouvoir la casser.
-- Les noms entre guillemets permettent à VMF d'appliquer le hook même si la
-- classe n'est pas encore chargée au démarrage.
local probe_on_stat, probe_on_victory -- SONDE (test), définies plus bas

hook_when_ready("hook_safe", "StatisticsDatabase", "increment_stat", function(self, stats_id, stat_name, sub_name)
	on_stat(stats_id, stat_name, sub_name, 1)
	if probe_on_stat then
		probe_on_stat(stats_id, stat_name, sub_name)
	end
end)

hook_when_ready("hook_safe", "StatisticsDatabase", "modify_stat_by_amount", function(self, stats_id, stat_name, ...)
	-- Le montant est le DERNIER argument (ex : stats_id, "damage_taken", 25).
	local n = select("#", ...)
	local amount = n > 0 and select(n, ...) or 0
	local sub_name = n > 1 and select(1, ...) or nil

	if type(amount) == "number" and amount > 0 then
		on_stat(stats_id, stat_name, sub_name, amount)
	end
end)

-- Potions bues (Happy Hour) : vitesse, force et concentration, pas les potions de soin.
-- La fin de l'action de boire se joue sur la machine du joueur, hôte comme client.
local COUNTED_POTIONS = {
	speed_boost_potion = true,
	damage_boost_potion = true,
	cooldown_reduction_potion = true,
}

local function my_unit()
	local local_player = Managers.player and Managers.player:local_player()
	return local_player and local_player.player_unit
end

hook_when_ready("hook", "ActionPotion", "finish", function(func, self, reason, ...)
	local action = self.current_action
	local template = action and action.buff_template
	local drunk = reason == "action_complete" and COUNTED_POTIONS[template]
		and self.owner_unit ~= nil and self.owner_unit == my_unit()

	local results = { pcall(func, self, reason, ...) }

	if not results[1] then
		error(results[2], 0)
	end

	if drunk and in_mission() and is_campaign() then
		add_to("potions", 1, true)
	end

	return unpack(results, 2)
end)

-- Morts du joueur local (passage à l'état « mort », pas les mises à terre).
hook_when_ready("hook", "GenericStatusExtension", "set_dead", function(func, self, dead, ...)
	local was_dead = self.dead
	local result = func(self, dead, ...)

	if dead and not was_dead and in_mission() and is_campaign() then
		local local_player = Managers.player and Managers.player:local_player()

		if local_player and self.player == local_player then
			add_stat("deaths", 1)
		end
	end

	return result
end)

-- Mission perdue : game_lost répond "vrai" seulement quand la partie s'est
-- terminée sur une défaite (écran de défaite), chez l'hôte comme chez les clients.
-- Le jeu l'interroge aussi ailleurs (musique...) : on ne regarde que la réponse.
hook_when_ready("hook", "GameModeManager", "game_lost", function(func, self, ...)
	local lost = func(self, ...)

	if lost and is_campaign() then
		finish_mission_stats(false)
	end

	return lost
end)

-- /restart : relance de la mission en cours (côté hôte) = défaite.
hook_when_ready("hook_safe", "GameModeManager", "retry_level", function()
	if is_campaign() then
		finish_mission_stats(false)
	end
end)

-- Mission gagnée : le jeu appelle register_complete_level dans sa branche "victoire".
hook_when_ready("hook_safe", "StatisticsUtil", "register_complete_level", function()
	if probe_on_victory then
		probe_on_victory()
	end

	if not is_campaign() then
		return
	end

	finish_mission_stats(true)
	ons_victory()

	for _, series in ipairs(SERIES) do
		if series.scope == "team_run" then
			check_series(series, true)
		end
	end

	save_progress()
end)

-- =====================================================================
-- 6. Affichage du cadre + synchro réseau entre joueurs moddés
-- =====================================================================

-- Cadres des autres joueurs qui ont le mod : { [peer_id] = id_du_palier }
local remote_frames = {}

-- Aperçu forcé par la commande /valour_preview (nom d'un cadre, ou nil).
local preview_frame = nil

-- Palier le plus haut débloqué d'une série (nil si aucun).
local function highest_tier(series)
	for index = #series.tier_ids, 1, -1 do
		if is_owned(series.tier_ids[index]) then
			return index, series.tier_ids[index]
		end
	end

	return nil
end

-- Valeurs possibles d'un choix de cadre :
--   "none"              -> cadre du jeu
--   "series_skulls"     -> série crânes, palier le plus haut débloqué (évolue tout seul)
--   "tier_skulls_t01"   -> un palier précis, choisi dans l'inventaire
local function tier_from_setting(value)
	if type(value) == "string" and value:sub(1, 5) == "tier_" then
		return TIER_BY_ID[value:sub(6)]
	end

	return nil
end

-- "series_skulls" (ou "tier_skulls_t01") -> la série "skulls"
local function series_from_setting(value)
	if type(value) == "string" and value:sub(1, 7) == "series_" then
		return SERIES_BY_ID[value:sub(8)]
	end

	local tier = tier_from_setting(value)
	return tier and tier.series or nil
end

-- Id du palier affiché pour un choix (nil = cadre du jeu).
local function frame_id_for_setting(value)
	local tier = tier_from_setting(value)

	-- Palier précis : affiché s'il est débloqué, sinon le plus haut de la série.
	if tier and is_owned(tier.id) then
		return tier.id
	end

	local series = series_from_setting(value)

	if series then
		local _, tier_id = highest_tier(series)
		return tier_id
	end

	return nil
end

-- Le choix de la carrière jouée. "equipped_frame" (l'option F4) contient la
-- série ; si un palier précis a été choisi dans l'inventaire, il est rangé
-- dans "frames_by_career" et prend le dessus (voir plus bas).
local current_choice

-- Id du palier que le joueur local affiche (nil = cadre du jeu).
local function local_frame_id()
	return frame_id_for_setting(current_choice())
end

-- ---------------------------------------------------------------------
-- Un cadre par carrière
-- ---------------------------------------------------------------------
-- Les choix sont enregistrés dans l'option "frames_by_career" :
--   { es_mercenary = "series_skulls", we_shade = "none", ... }
-- À chaque changement de carrière, on recopie le choix de la nouvelle
-- carrière dans "equipped_frame" (l'option visible dans le menu F4).

-- "es_mercenary" à partir des numéros de héros et de carrière du jeu.
local function career_name_of(profile_index, career_index)
	local profiles = rawget(_G, "SPProfiles")
	local profile = profiles and type(profile_index) == "number" and profiles[profile_index]
	local career = profile and profile.careers and type(career_index) == "number" and profile.careers[career_index]

	return career and career.name or nil
end

-- Carrière jouée en ce moment (nil si on ne sait pas encore, ex. au chargement).
local function current_career()
	-- Au démarrage du jeu, local_player() plante tant que le réseau n'est pas prêt.
	local ok_player, player = pcall(function()
		return Managers.player and Managers.player:local_player()
	end)

	if not ok_player then
		return nil
	end

	if not player then
		return nil
	end

	if player.career_name then
		local ok, name = pcall(player.career_name, player)

		if ok and type(name) == "string" and name ~= "" then
			return name
		end
	end

	if player.profile_index and player.career_index then
		local ok1, profile_index = pcall(player.profile_index, player)
		local ok2, career_index = pcall(player.career_index, player)

		if ok1 and ok2 then
			return career_name_of(profile_index, career_index)
		end
	end

	return nil
end

local function frames_by_career()
	local map = mod:get("frames_by_career")
	return type(map) == "table" and map or nil
end

-- Choix enregistré pour une carrière ("none" si rien).
local function setting_for_career(career)
	local map = frames_by_career()
	return map and map[career] or "none"
end

-- Enregistre le choix pour une carrière.
local function save_career_choice(career, value)
	local map = frames_by_career() or {}
	map[career] = value
	mod:set("frames_by_career", map)
end

-- Valeur de l'option F4 qui correspond à un choix : le palier précis s'il a sa
-- propre entrée dans la liste (séries à plusieurs paliers), sinon la série.
local function option_for(value)
	local tier = tier_from_setting(value)

	if tier and #tier.series.tier_ids == 1 then
		return "series_" .. tier.series.id
	end

	return value
end

current_choice = function()
	local equipped = mod:get("equipped_frame")
	local career = current_career()
	local saved = career and setting_for_career(career)

	-- Palier précis de la même série que l'option F4 : c'est lui qui compte.
	if tier_from_setting(saved) and series_from_setting(saved) == series_from_setting(equipped) then
		return saved
	end

	return equipped
end

-- Les appels réseau doivent être déclarés au chargement du mod.
mod:network_register("fov_frame", function(sender_peer_id, tier_id)
	-- On n'accepte que des ids connus, pour éviter un crash si les versions diffèrent.
	if type(tier_id) == "string" and TIER_BY_ID[tier_id] then
		remote_frames[sender_peer_id] = tier_id
	else
		remote_frames[sender_peer_id] = nil
	end
end)

broadcast_frame = function(recipient)
	mod:network_send("fov_frame", recipient or "others", local_frame_id() or "none")
end

mod.on_user_joined = function(player)
	if player and player.peer_id then
		broadcast_frame(player.peer_id)
		share_ons_mode(player.peer_id)
	end
end

mod.on_user_left = function(player)
	if player and player.peer_id then
		remote_frames[player.peer_id] = nil
	end
end

-- Changement dans le menu F4.
mod.on_setting_changed = function(setting_id)
	if setting_id == "language" then
		-- Les textes changent tout de suite (chat, livre, inventaire) ; le menu
		-- F4 lui-même se met à jour à sa prochaine ouverture.
		if mod._apply_language then
			mod._apply_language(mod:get("language") or "en")
		end

		return
	end

	if setting_id ~= "equipped_frame" then
		return
	end

	-- Choisir un cadre (F4 ou inventaire) annule l'aperçu de /valour_preview.
	preview_frame = nil

	-- Le choix ne vaut que pour la carrière jouée.
	local career = current_career()

	if career then
		save_career_choice(career, mod:get("equipped_frame"))
	end

	local equipped = mod:get("equipped_frame")
	local series = series_from_setting(equipped)
	local chosen_tier = tier_from_setting(equipped)

	if chosen_tier and not is_owned(chosen_tier.id) then
		-- Palier précis pas encore obtenu : on affiche le plus haut de la série.
		mod:echo("%s", mod:localize("msg_locked", mod:localize("ach_name_" .. chosen_tier.id)))
	elseif series and not highest_tier(series) then
		mod:echo("%s", mod:localize("msg_locked", mod:localize("ach_name_" .. series.tier_ids[1])))
	end

	broadcast_frame()
end

-- Surveille la carrière jouée et applique son cadre quand elle change.
local last_career = nil
local time_since_career_check = 1

local function check_career(dt)
	time_since_career_check = time_since_career_check + dt

	if time_since_career_check < 0.5 then
		return
	end

	time_since_career_check = 0

	local career = current_career()

	if not career or career == last_career then
		return
	end

	last_career = career

	-- Première fois avec cette version : le cadre choisi avant reste sur la
	-- carrière jouée ; les autres carrières gardent leur cadre du jeu.
	if not frames_by_career() then
		save_career_choice(career, mod:get("equipped_frame") or "none")
	end

	local value = setting_for_career(career)
	local tier = tier_from_setting(value)
	local option = option_for(value)

	if mod:get("equipped_frame") ~= option then
		-- on_setting_changed enregistrerait la série seule : on remet le palier précis après.
		mod:set("equipped_frame", option, true) -- prévient aussi les autres joueurs

		if tier then
			save_career_choice(career, value)
			broadcast_frame()
		end
	else
		broadcast_frame()
	end
end

local base_update = mod.update
mod.update = function(dt)
	check_career(dt)
	return base_update(dt)
end

-- ===================== SONDE (TEST, à retirer) =====================
-- Objectif : valider des victoires "réelles" (pas /win) en C3 Onslaught /
-- Onslaught Plus, chez l'hôte et chez les clients. Écrit seulement dans le log.
local function probe_log(fmt, ...)
	print("[frames_of_valour][probe] " .. string.format(fmt, ...))
end

local probe_tag = nil      -- marque Onslaught vue au Keep
local probe_last_name = nil
local probe_timer = 0
local probe_mission_time = 0   -- secondes passées dans le niveau
local probe_my_kills = 0
local probe_team_kills = 0

local function probe_local_stats_id()
	local ok, id = pcall(function()
		return Managers.player:local_player():stats_id()
	end)

	return ok and id or nil
end

local probe_breeds_seen = {}

probe_on_stat = function(stats_id, stat_name, sub_name)
	if CONFIG.debug_difficulty_probe and stat_name == "kills_per_breed" then
		-- Chaque type d'ennemi tué, une fois par mission (cherche l'élite propre à Onslaught²).
		if sub_name and not probe_breeds_seen[sub_name] then
			probe_breeds_seen[sub_name] = true
			probe_log("ennemi tué (1re fois) : %s", tostring(sub_name))
		end
		probe_team_kills = probe_team_kills + 1
		if stats_id == probe_local_stats_id() then
			probe_my_kills = probe_my_kills + 1
		end
	end
end

local function probe_lobby_name()
	local ok, name = pcall(function()
		return Managers.state.network:lobby():lobby_data("unique_server_name")
	end)

	return ok and type(name) == "string" and name or ""
end

local function probe_level_key()
	local ok, key = pcall(function()
		return Managers.state.game_mode:level_key()
	end)

	return ok and key or "?"
end

local function probe_is_server()
	local ok, server = pcall(function()
		return Managers.player.is_server
	end)

	return ok and server
end

local function probe_end_zones()
	local ok, res = pcall(function()
		local list = {}
		for unit, ext in pairs(Managers.state.entity:get_entities("EndZoneExtension")) do
			local left = ext.end_time_left and ext:end_time_left() or "?"
			local total = ext.end_time and ext:end_time() or "?"
			list[#list + 1] = string.format("activated=%s left=%s/%s", tostring(ext._activated), tostring(left), tostring(total))
		end
		return #list > 0 and table.concat(list, " | ") or "aucune"
	end)

	return ok and res or ("erreur " .. tostring(res))
end

local probe_update_base = mod.update
mod.update = function(dt)
	if CONFIG.debug_difficulty_probe then
		probe_mission_time = probe_mission_time + dt
		probe_timer = probe_timer + dt
		if probe_timer >= 0.2 then
			probe_timer = 0
			local name = probe_lobby_name()
			if name ~= probe_last_name then
				probe_log("nom de partie = %q (niveau %s, serveur=%s)", name, probe_level_key(), tostring(probe_is_server()))
				probe_last_name = name
			end
			if name:find("||OnslaughtPlus||", 1, true) then
				probe_tag = "onsplus"
			elseif name:find("||Onslaught||", 1, true) then
				probe_tag = probe_tag or "ons"
			end
		end
	end
	return probe_update_base(dt)
end

local probe_state_base = mod.on_game_state_changed
mod.on_game_state_changed = function(status, state_name)
	if CONFIG.debug_difficulty_probe and status == "enter" and state_name == "StateIngame" then
		local level = probe_level_key()
		probe_log("===== entrée niveau %s, difficulté %s, marque retenue=%s, serveur=%s", level,
			tostring(safe_difficulty()), tostring(probe_tag), tostring(probe_is_server()))
		if level == "inn_level" then
			probe_tag = nil
		end
		probe_mission_time = 0
		probe_my_kills = 0
		probe_team_kills = 0
		probe_breeds_seen = {}
		-- Tout ce qui parle de « squared » / « champion » dans le jeu (variables globales, types d'ennemis).
		for k, v in pairs(_G) do
			if type(k) == "string" and (k:lower():find("squared", 1, true) or k:lower():find("onslaught", 1, true)) then
				probe_log("_G.%s (%s)", k, type(v))
			end
		end
		if rawget(_G, "Breeds") then
			for name in pairs(Breeds) do
				if type(name) == "string" and (name:find("champion", 1, true) or name:find("_op_", 1, true)) then
					probe_log("ennemi déclaré : %s", name)
				end
			end
		end
		local op = get_mod("OnslaughtPlus")
		if op then
			local keys = {}
			for k in pairs(op) do keys[#keys + 1] = k end
			table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
			for _, k in ipairs(keys) do
				local v = op[k]
				local t = type(v)
				if t == "boolean" or t == "number" or t == "string" then
					probe_log("OnslaughtPlus.%s = %s", tostring(k), tostring(v))
				elseif t == "table" then
					local n = 0
					for _ in pairs(v) do n = n + 1 end
					probe_log("OnslaughtPlus.%s = <table %d>", tostring(k), n)
				elseif t == "function" and tostring(k):lower():find("squ", 1, true) then
					probe_log("OnslaughtPlus.%s = <fonction>", tostring(k))
				end
			end
			for _, setting in ipairs({ "squared", "onslaught_squared", "mode", "enabled" }) do
				local ok, val = pcall(function() return op:get(setting) end)
				if ok and val ~= nil then
					probe_log("OnslaughtPlus:get(%q) = %s", setting, tostring(val))
				end
			end
		end
	end
	if probe_state_base then
		return probe_state_base(status, state_name)
	end
end

-- Hôte : d'où vient la fin de mission ? Zone de fin ou script du niveau = vraie
-- victoire ; autre chose (ex : /win du mod GoToLevel) = ne compte pas.
-- ATTENTION : ce hook sert aux succès Onslaught, il RESTE quand on retire la sonde
-- (seul le bloc « if CONFIG.debug_difficulty_probe » est à retirer).
hook_when_ready("hook_safe", "GameModeManager", "complete_level", function()
	local dbg = rawget(_G, "debug")
	local trace = dbg and dbg.traceback and dbg.traceback("", 2) or ""

	if trace:find("end_zone_extension", 1, true) or trace:find("flow_callbacks", 1, true) then
		run.legit_end = true
	end

	if CONFIG.debug_difficulty_probe then
		local origins = {}
		for path in trace:gmatch("([%w_/%.%-]+%.lua)") do
			if not origins[path] then
				origins[#origins + 1] = path
				origins[path] = true
			end
		end
		probe_log("complete_level appelé, origine : %s", table.concat(origins, " < "))
	end
end)

-- Tous : victoire déclarée par le jeu
probe_on_victory = function()
	if not CONFIG.debug_difficulty_probe then
		return
	end
	probe_log("VICTOIRE niveau %s, difficulté %s, marque=%s, serveur=%s, durée=%dmin%02ds, kills moi=%d équipe=%d, zones de fin : %s",
		probe_level_key(), tostring(safe_difficulty()), tostring(probe_tag), tostring(probe_is_server()),
		math.floor(probe_mission_time / 60), math.floor(probe_mission_time % 60), probe_my_kills, probe_team_kills, probe_end_zones())
end



-- Nom du cadre du mod à afficher pour un joueur (nil = garder le cadre du jeu).
local function mod_frame_for_player(player)
	if player == Managers.player:local_player() then
		if preview_frame then
			return preview_frame
		end

		local tier_id = local_frame_id()
		return tier_id and frame_settings_name(tier_id)
	end

	if player:is_player_controlled() and player.peer_id then
		local tier_id = remote_frames[player.peer_id]
		return tier_id and frame_settings_name(tier_id)
	end

	return nil
end

-- HUD (portraits en bas à gauche) : il demande le cadre de chaque joueur ici.
-- hook (pas hook_safe) : on peut remplacer la valeur renvoyée.
hook_when_ready("hook", "CosmeticSystem", "get_equipped_frame", function(func, self, unit)
	local original_frame = func(self, unit)

	if not Unit.alive(unit) then
		return original_frame
	end

	local player = Managers.player:owner(unit)

	return player and mod_frame_for_player(player) or original_frame
end)

-- Liste des joueurs (Tab) : pour les humains, elle lit directement le cadre
-- officiel équipé (CosmeticUtils.get_cosmetic_slot). On ne remplace cette
-- réponse QUE pendant la mise à jour de la liste, pour ne rien toucher d'autre.
local in_player_list = false

hook_when_ready("hook", "IngamePlayerListUI", "_update_player_information", function(func, self, ...)
	in_player_list = true
	local results = { pcall(func, self, ...) }
	in_player_list = false

	if not results[1] then
		error(results[2], 0) -- on relaie l'erreur d'origine du jeu
	end

	return unpack(results, 2)
end)

hook_when_ready("hook", "CosmeticUtils", "get_cosmetic_slot", function(func, player, slot, ...)
	local result = func(player, slot, ...)

	if in_player_list and slot == "slot_frame" and player then
		local frame_name = mod_frame_for_player(player)

		if frame_name then
			-- La liste n'utilise que item_name (= nom du cadre à dessiner).
			return { item_name = frame_name }
		end
	end

	return result
end)

-- Écrans qui ne montrent QUE tes propres héros (sélection du personnage,
-- menu principal, fenêtres « personnage » et « options » du héros) : ils lisent
-- le cadre équipé sur la carrière. On le remplace par ton cadre du mod.
-- (Pas en Versus : son défilé d'équipe affiche aussi les autres joueurs.)
-- Quand l'écran précise la carrière (sélection du personnage : un portrait
-- par carrière), on montre le cadre choisi pour CETTE carrière.
local function own_frame_or(original, profile_index, career_index)
	local local_player = Managers.player and Managers.player:local_player()

	if is_versus() or not local_player then
		return original
	end

	local career = career_name_of(profile_index, career_index)

	if career and career ~= current_career() then
		local tier_id = frame_id_for_setting(setting_for_career(career))
		return tier_id and frame_settings_name(tier_id) or original
	end

	return mod_frame_for_player(local_player) or original
end

for _, class_name in ipairs({ "HeroDioramaUI", "StartMenuStateOverview", "HeroWindowCharacterInfo", "HeroWindowOptions" }) do
	hook_when_ready("hook", class_name, "_get_portrait_frame", function(func, self, profile_index, career_index, ...)
		return own_frame_or(func(self, profile_index, career_index, ...), profile_index, career_index)
	end)
end

-- Tableaux des scores de fin de partie (mission classique ET Weaves) : chaque
-- joueur y a son cadre officiel. On travaille sur une COPIE des données pour
-- ne rien modifier d'autre.
local function scores_with_our_frames(players_session_scores)
	-- En fin de partie, le joueur local peut déjà être en cours de retrait :
	-- on prend son identifiant réseau directement, et son cadre depuis les réglages.
	local local_player = Managers.player and Managers.player:local_player()
	local local_peer = (rawget(_G, "Network") and Network.peer_id and Network.peer_id())
		or (local_player and local_player.peer_id)
	local scores = {}

	for stats_id, player_data in pairs(players_session_scores or {}) do
		local copy = table.clone(player_data)

		if copy.peer_id and copy.is_player_controlled ~= false and not is_versus() then
			local frame_name

			if copy.peer_id == local_peer and (copy.local_player_id or 1) == 1 then
				local tier_id = local_frame_id()
				frame_name = preview_frame or (tier_id and frame_settings_name(tier_id))
			elseif remote_frames[copy.peer_id] then
				frame_name = frame_settings_name(remote_frames[copy.peer_id])
			end

			copy.portrait_frame = frame_name or copy.portrait_frame
		end

		scores[stats_id] = copy
	end

	return scores
end

hook_when_ready("hook", "EndViewStateScore", "_setup_player_scores", function(func, self, players_session_scores)
	return func(self, scores_with_our_frames(players_session_scores))
end)

-- Écran de fin des Weaves : mêmes données, autre écran.
hook_when_ready("hook", "EndViewStateWeave", "_setup_team_results", function(func, self, players_session_scores)
	return func(self, scores_with_our_frames(players_session_scores))
end)

-- Diagnostic : note dans le journal QUI crée chaque portrait (une fois par écran),
-- pour trouver les écrans qui n'affichent pas encore nos cadres.
if CONFIG.debug_log_portraits then
	local logged = {}

	hook_when_ready("hook", "UIWidgets", "create_portrait_frame", function(func, scenegraph_id, frame_settings_name, ...)
		local dbg = rawget(_G, "debug")
		local trace = dbg and dbg.traceback and dbg.traceback("", 2) or "?"
		local key = tostring(scenegraph_id) .. "|" .. trace:sub(1, 300)

		if not logged[key] then
			logged[key] = true
			print("[frames_of_valour] portrait: scenegraph=" .. tostring(scenegraph_id)
				.. " frame=" .. tostring(frame_settings_name) .. " pile=" .. trace:gsub("\n", " <- "))
		end

		return func(scenegraph_id, frame_settings_name, ...)
	end)
end

-- Niveau des joueurs : le HUD et la liste Tab créent chaque portrait avec un
-- texte de niveau. Si l'option est cochée, on leur passe un texte vide.
hook_when_ready("hook", "UnitFrameUI", "set_portrait_frame", function(func, self, frame_settings_name, level_text)
	if mod:get("hide_level") then
		level_text = ""
	end

	return func(self, frame_settings_name, level_text)
end)

-- Liste Tab : portraits des joueurs de la liste...
hook_when_ready("hook", "IngamePlayerListUI", "_create_portrait_frame_widget", function(func, self, frame_settings_name, portrait_texture, level_text)
	if mod:get("hide_level") then
		level_text = ""
	end

	return func(self, frame_settings_name, portrait_texture, level_text)
end)

-- ...et grand portrait du joueur sélectionné.
hook_when_ready("hook", "IngamePlayerListUI", "_create_player_portrait", function(func, self, frame_settings_name, portrait_texture, level_text)
	if mod:get("hide_level") then
		level_text = ""
	end

	return func(self, frame_settings_name, portrait_texture, level_text)
end)

-- =====================================================================
-- 6 bis. Livre des succès (au Keep)
-- =====================================================================
-- Le livre affiche des catégories de succès officiels. On y ajoute un onglet
-- « Frames of Valour », UNIQUEMENT dans cet écran : la liste officielle du jeu
-- (utilisée aussi pour la synchro avec les serveurs de Fatshark) n'est pas touchée.
-- Nos succès sont marqués « réclamés » : aucun bouton de récompense ne s'active.

local BOOK_CATEGORY_KEY = "fov_book_category"
local BOOK_ONS_CATEGORY_KEY = "fov_book_onslaught"
local BOOK_SERIES_PREFIX = "fov_book_series_"
local BOOK_MAX_SUBCATEGORIES = 11 -- limite d'affichage d'un onglet du livre

-- Textes affichés par le livre : il les cherche via le système de traduction du jeu.
local function book_text(text_id)
	if text_id == BOOK_CATEGORY_KEY then
		return mod:localize("book_category")
	end

	if text_id == BOOK_ONS_CATEGORY_KEY then
		return mod:localize("book_onslaught")
	end

	-- Nom / description de nos objets d'inventaire : ceux du palier atteint.
	local item_kind, item_series = text_id:match("^fov_item_(%a+)_(.+)$")

	if item_kind and TIER_BY_ID[item_series] then
		local tier_id = item_series

		if item_kind == "name" then
			return mod:localize("ach_name_" .. tier_id)
		elseif item_kind == "desc" then
			return mod:localize("ach_desc_" .. tier_id)
		end
	end

	if text_id == "fov_book_stats" then
		return mod:localize("book_stats")
	end

	local stats_group = text_id:match("^fov_book_stats_(.+)$")

	if stats_group then
		return mod:localize("book_stats_" .. stats_group)
	end

	if text_id:sub(1, #BOOK_SERIES_PREFIX) == BOOK_SERIES_PREFIX then
		local series_id = text_id:sub(#BOOK_SERIES_PREFIX + 1)

		if SERIES_BY_ID[series_id] then
			return mod:localize("series_name_" .. series_id)
		else
			return mod:localize("book_group_" .. series_id)
		end
	end

	return nil
end

hook_when_ready("hook", "LocalizationManager", "_base_lookup", function(func, self, text_id)
	if type(text_id) == "string" and text_id:sub(1, 4) == "fov_" then
		local text = book_text(text_id)

		if text then
			return text
		end
	end

	return func(self, text_id)
end)

-- Notre catégorie : une sous-catégorie par série, ou par groupe (book_group dans la config :
-- plusieurs séries partagent alors une sous-catégorie). Trop de groupes -> un par type.
local function build_book_category(category_key, book_category)
	local subcategories = {}
	local groups, group_order = {}, {}
	local all_series = {}

	for _, series in ipairs(SERIES) do
		if series.book_category == book_category then
			all_series[#all_series + 1] = series
		end
	end

	for _, series in ipairs(all_series) do
		local key = series.book_group or series.id

		if not groups[key] then
			groups[key] = {}
			group_order[#group_order + 1] = key
		end

		for _, tier_id in ipairs(series.tier_ids) do
			table.insert(groups[key], tier_id)
		end
	end

	if #group_order <= BOOK_MAX_SUBCATEGORIES then
		for _, key in ipairs(group_order) do
			subcategories[#subcategories + 1] = {
				name = BOOK_SERIES_PREFIX .. key,
				type = "achievements", -- le livre exige ce champ sur chaque catégorie
				entries = groups[key],
			}
		end
	else
		for _, scope in ipairs({ "personal", "team_run" }) do
			local entries = {}

			for _, series in ipairs(all_series) do
				if series.scope == scope then
					for _, tier_id in ipairs(series.tier_ids) do
						entries[#entries + 1] = tier_id
					end
				end
			end

			subcategories[#subcategories + 1] = { name = BOOK_SERIES_PREFIX .. scope, type = "achievements", entries = entries }
		end
	end

	return { name = category_key, type = "achievements", present_progression = false, categories = subcategories }
end

local BOOK_CATEGORY = build_book_category(BOOK_CATEGORY_KEY, nil)
-- Onglet des succès Onslaught (Acte I, II, III et les cartes maudites).
local BOOK_ONS_CATEGORY = build_book_category(BOOK_ONS_CATEGORY_KEY, "onslaught")

-- Onglet « Valour Stats » : une ligne par statistique (nom + valeur), sans
-- barre ni récompense. Les ids "fovstat_..." ne sont connus que du mod.
local STATS_LAYOUT = {
	-- combat : affiché par paires sur la page (2 stats par ligne, libellés courts).
	{ group = "combat", pairs = true, stats = { "melee", "ranged", "elites", "specials", "monsters", "deaths" } },
	{ group = "missions", stats = { "diff_cataclysm_3", "diff_cataclysm", "diff_hardest" } },
}
local STAT_PREFIX = "fovstat_"

local function is_stat_id(id)
	return type(id) == "string" and id:sub(1, #STAT_PREFIX) == STAT_PREFIX
end

local BOOK_STATS_CATEGORY

do
	local subcategories = {}

	for _, section in ipairs(STATS_LAYOUT) do
		local entries = {}

		for _, name in ipairs(section.stats) do
			entries[#entries + 1] = STAT_PREFIX .. name
		end

		subcategories[#subcategories + 1] = { name = "fov_book_stats_" .. section.group, type = "achievements", entries = entries }
	end

	BOOK_STATS_CATEGORY = { name = "fov_book_stats", type = "achievements", present_progression = false, categories = subcategories }
end
local extended_outline_cache = {}

hook_when_ready("hook", "HeroViewStateAchievements", "_get_layout", function(func, self, layout_type, ...)
	local layout = func(self, layout_type, ...)

	if layout_type ~= "achievements" or type(layout) ~= "table" or type(layout.categories) ~= "table" then
		return layout
	end

	-- Copie du sommaire officiel, avec notre onglet EN TÊTE de liste
	-- (au-dessus de « Missions ») ; mise en cache.
	local extended = extended_outline_cache[layout]

	if not extended then
		extended = setmetatable({ categories = { BOOK_CATEGORY } }, { __index = layout })

		if #BOOK_ONS_CATEGORY.categories > 0 then
			extended.categories[2] = BOOK_ONS_CATEGORY
		end

		for _, category in ipairs(layout.categories) do
			extended.categories[#extended.categories + 1] = category
		end

		extended_outline_cache[layout] = extended
	end

	return extended
end)

-- La colonne des catégories calcule sa hauteur de défilement un peu trop juste :
-- la dernière catégorie (la nôtre, sous « Versus ») dépassait sans pouvoir défiler
-- jusqu'à elle. On ajoute la hauteur d'un onglet + une marge dans l'écran des succès.
hook_when_ready("hook", "HeroViewStateAchievements", "_get_category_entries_height", function(func, self, ...)
	local height = func(self, ...)

	if type(height) ~= "number" or self._achievement_layout_type ~= "achievements" then
		return height
	end

	local tab_height = 50
	local first_tab = self._category_tab_widgets and self._category_tab_widgets[1]
	local scenegraph = self.ui_scenegraph
	local node = first_tab and scenegraph and scenegraph[first_tab.scenegraph_id]

	if node and node.size and type(node.size[2]) == "number" then
		tab_height = node.size[2]
	end

	return height + tab_height + 40
end)

-- Icône d'un palier : celle de la config, sinon un trophée selon le rang.
local DEFAULT_TIER_ICONS = {
	"achievement_trophy_victor_level_1",
	"achievement_trophy_victor_level_2",
	"achievement_trophy_victor_level_3",
}

local function tier_icon(tier)
	return tier.series.icon or DEFAULT_TIER_ICONS[math.min(tier.index, #DEFAULT_TIER_ICONS)]
end

-- Les données d'un de nos paliers, au format attendu par le livre.
local book_reward -- définie plus bas (section objets d'inventaire)

-- Nom traduit d'une mission ("military" -> "Righteous Stand").
local function level_display_name(level)
	local ok, text = pcall(function()
		local settings = LevelSettings[level]
		return Localize(settings and settings.display_name or ("level_name_" .. level))
	end)

	return ok and type(text) == "string" and text or level
end

local function book_entry_data(tier)
	local series = tier.series
	local completed = is_unlocked(tier.id)
	local description = mod:localize("ach_desc_" .. tier.id)
	local progress_bar
	local requirements

	if series.key == "maps" then
		-- Liste des missions, cochées quand elles sont gagnées dans cette difficulté.
		requirements = {}

		for _, level in ipairs(series.source.maps) do
			requirements[#requirements + 1] = {
				name = level_display_name(level),
				completed = map_won(tier.variant, level),
			}
		end

		if not completed then
			progress_bar = { maps_done(series, tier.variant), #series.source.maps }
		end
	elseif series.source.meta == "onslaught" then
		-- Unbroken : chaque acte (paliers obtenus / total) + les missions en plus.
		requirements = {}

		for _, other in ipairs(SERIES_BY_KEY.maps or {}) do
			local got = 0

			for _, tier_id in ipairs(other.tier_ids) do
				if progress.unlocked[tier_id] then
					got = got + 1
				end
			end

			requirements[#requirements + 1] = {
				name = string.format("%s (%d/%d)", mod:localize("series_name_" .. other.id), got, #other.tier_ids),
				completed = got == #other.tier_ids,
			}
		end

		for _, level in ipairs(series.source.extra_maps or {}) do
			requirements[#requirements + 1] = {
				name = level_display_name(level),
				completed = map_won("ons", level),
			}
		end

		if not completed then
			progress_bar = { math.min(series_value(series), tier.target), tier.target }
		end
	elseif completed then
		-- Pas de date d'obtention affichée (choix de design).
	elseif series.scope == "personal" then
		-- Barre de progression (les succès d'équipe se jouent en une mission : pas de barre).
		local current = series_value(series)
		local target = tier.target

		if series.key == "playtime" then
			-- En minutes : la barre avance vraiment (le texte est remis en heures
			-- et minutes par le hook de _set_widget_bar_progress plus bas).
			current, target = current / 60, tier.target / 60
		end

		progress_bar = { math.min(math.floor(current), target), target }
	end

	return {
		id = tier.id,
		name = mod:localize("ach_name_" .. tier.id),
		desc = description,
		icon = tier_icon(tier),
		completed = completed,
		claimed = completed and progress.claimed[tier.id] == true, -- à réclamer d'un clic, comme les officiels
		progress = progress_bar,
		requirements = requirements,
		reward = book_reward and book_reward(tier) or nil,
	}
end

-- 850, 1.2k, 15.4k, 100k, 1.5M
local function short_number(n)
	n = math.floor(n or 0)

	local function trim(s)
		return (s:gsub("%.0([kM])$", "%1"))
	end

	if n < 1000 then
		return tostring(n)
	elseif n < 100000 then
		return trim(string.format("%.1fk", n / 1000))
	elseif n < 1000000 then
		return string.format("%dk", math.floor(n / 1000))
	end

	return trim(string.format("%.1fM", n / 1000000))
end

local function stat_value(name)
	return progress.values["stats:" .. name] or 0
end

mod._stat_value, mod._short_number = stat_value, short_number -- pour les tests

local function stat_entry_data(stat_id)
	local name = stat_id:sub(#STAT_PREFIX + 1)
	local difficulty = name:match("^diff_(.+)$")
	local description

	if difficulty then
		local won, lost = stat_value("won:" .. difficulty), stat_value("lost:" .. difficulty)
		local total = won + lost
		local rate = total > 0 and (tostring(math.floor(won * 100 / total + 0.5)) .. "%") or "-"

		description = mod:localize("stat_difficulty_desc", short_number(won), short_number(lost), rate)
	elseif name == "playtime" then
		local minutes = math.floor(stat_value("playtime") / 60)
		description = string.format("%dh%02d", math.floor(minutes / 60), minutes % 60)
	else
		description = short_number(stat_value(name))
	end

	return {
		id = stat_id,
		name = mod:localize("stat_name_" .. name),
		desc = description,
		icon = difficulty and "achievement_trophy_victor_level_3" or "achievement_trophy_victor_level_1",
		completed = true,
		claimed = true, -- pas de bouton « réclamer »
	}
end

hook_when_ready("hook", "AchievementManager", "get_data_by_id", function(func, self, achievement_id, ...)
	local tier = TIER_BY_ID[achievement_id]

	if tier then
		return book_entry_data(tier)
	end

	if is_stat_id(achievement_id) then
		return stat_entry_data(achievement_id)
	end

	return func(self, achievement_id, ...)
end)

-- Réclamer une récompense : pour nos succès, tout se passe sur ton PC (le
-- cadre est déjà dans l'inventaire depuis le déblocage) ; on marque juste le
-- succès comme réclamé et on met le livre à jour comme le jeu le fait.
-- Réclame la récompense d'un palier débloqué : le cadre devient « possédé ».
local function claim_tier(tier_id)
	local tier = TIER_BY_ID[tier_id]

	if not tier or not is_unlocked(tier.id) or progress.claimed[tier.id] then
		return false
	end

	progress.claimed[tier.id] = true
	save_progress()

	-- Le cadre arrive dans l'inventaire ; si la série est affichée, elle passe au nouveau palier.
	if refresh_inventory then
		refresh_inventory()
	end

	if broadcast_frame then
		broadcast_frame()
	end

	return true
end

mod._claim_tier = claim_tier -- pour les tests

local function claim_book_widget(view, widget)
	local content = widget and widget.content

	if not content or not claim_tier(content.id) then
		return false
	end

	content.claimed = true
	content.claiming = false

	if widget.style and widget.style.reward_icon then
		widget.style.reward_icon.saturated = true
	end

	local list = view._claimable_challenge_widgets

	if type(list) == "table" then
		for i = #list, 1, -1 do
			if list[i] == widget then
				table.remove(list, i)
			end
		end
	end

	return true
end

local present_claim_reward -- définie plus bas (section objets d'inventaire)

local function refresh_book_after_claim(view)
	for _, name in ipairs({ "_update_new_status_for_current_tab", "_update_buttons_new_status", "_handle_claim_all_challenges" }) do
		if view[name] then
			pcall(view[name], view)
		end
	end
end

hook_when_ready("hook", "HeroViewStateAchievements", "_claim_reward", function(func, self, widget, ...)
	local content = widget and widget.content

	if content and TIER_BY_ID[content.id] then
		if claim_book_widget(self, widget) then
			if self.play_sound then
				pcall(self.play_sound, self, "Play_gui_achivements_menu_claim_reward")
			end

			refresh_book_after_claim(self)

			-- Fenêtre de récompense au centre de l'écran, comme pour les succès officiels.
			if present_claim_reward then
				pcall(present_claim_reward, self, content.id)
			end
		end

		return
	end

	return func(self, widget, ...)
end)

-- « Tout réclamer » : nos succès sont réclamés ici, les officiels par le jeu.
hook_when_ready("hook", "HeroViewStateAchievements", "_claim_multiple_rewards", function(func, self, challenge_widgets, ...)
	local others, claimed_ids = {}, {}

	-- Copie : le jeu passe sa propre liste (_claimable_challenge_widgets), dont
	-- claim_book_widget retire chaque succès réclamé. La parcourir directement
	-- en sautait un sur deux.
	local widgets = {}

	for i, widget in ipairs(challenge_widgets or {}) do
		widgets[i] = widget
	end

	for _, widget in ipairs(widgets) do
		local content = widget and widget.content

		if content and TIER_BY_ID[content.id] then
			if claim_book_widget(self, widget) then
				claimed_ids[#claimed_ids + 1] = content.id
			end
		else
			others[#others + 1] = widget
		end
	end

	local claimed_any = #claimed_ids > 0

	-- Une seule fenêtre qui enchaîne toutes les récompenses, comme le jeu.
	if claimed_any and present_claim_reward then
		pcall(present_claim_reward, self, claimed_ids)
	end

	if #others > 0 then
		return func(self, others, ...)
	end

	if claimed_any then
		if self.play_sound then
			pcall(self.play_sound, self, "Play_gui_achivements_menu_claim_reward")
		end

		refresh_book_after_claim(self)
	end
end)

-- Temps de jeu : la barre est en minutes, le texte en heures et minutes.
local function format_minutes(minutes)
	minutes = math.floor(minutes)

	if minutes < 60 then
		return string.format("%d min", minutes)
	end

	local hours, rest = math.floor(minutes / 60), minutes % 60

	if rest == 0 then
		return string.format("%dh", hours)
	end

	return string.format("%dh%02d", hours, rest)
end

hook_when_ready("hook_safe", "HeroViewStateAchievements", "_set_widget_bar_progress", function(self, widget, current, required)
	local content = widget and widget.content
	local tier = content and TIER_BY_ID[content.achievement_id or content.id]

	if tier and tier.series.key == "playtime" then
		content.progress_text = format_minutes(current) .. " / " .. format_minutes(required)
	end
end)

-- Nos icônes de récompense sont des images hors atlas : le jeu ne sait pas les
-- « masquer » quand la liste défile, elles débordaient sous le livre. On les
-- cache dès qu'elles sortent (même en partie) de la zone visible de la liste.
-- Page d'accueil du livre : le bouton « Résumé » devient « Stats » et la lettre
-- de Lohner au centre est remplacée par nos statistiques.
local STATS_TEXT_SIZE = 24
local STATS_TITLE_SIZE = 30
local STATS_TITLE_COLOR = { 125, 25, 15 }
local STATS_VALUE_COLOR = { 25, 60, 150 } -- valeurs en bleu, le reste en noir

local function blue(text)
	return string.format("{#color(%d,%d,%d)}%s{#reset()}", STATS_VALUE_COLOR[1], STATS_VALUE_COLOR[2], STATS_VALUE_COLOR[3], text)
end

-- Victoires / défaites : nombres en vert vif et rouge vif, pour trancher avec
-- le reste de la page (la police du jeu n'a pas les symboles ✔ / ✘).
local STATS_WON_COLOR = { 0, 120, 20 }
local STATS_LOST_COLOR = { 180, 0, 0 }

local function colored(color, text)
	return string.format("{#color(%d,%d,%d)}%s{#reset()}", color[1], color[2], color[3], text)
end

local function won_lost_text(won, lost, rate)
	return string.format("%s / %s (%s)",
		colored(STATS_WON_COLOR, short_number(won)), colored(STATS_LOST_COLOR, short_number(lost)), rate)
end

-- Majuscules (lettres latines accentuées et cyrilliques comprises ; le chinois n'a pas de casse).
local UPPER_EXTRA = {
	["é"] = "É", ["è"] = "È", ["ê"] = "Ê", ["à"] = "À", ["â"] = "Â", ["ç"] = "Ç", ["ô"] = "Ô", ["î"] = "Î", ["û"] = "Û", ["ù"] = "Ù",
}

local function utf8_upper(text)
	text = text:upper()

	for lower, upper in pairs(UPPER_EXTRA) do
		text = text:gsub(lower, upper)
	end

	-- Cyrillique : а..п (D0 B0..BF) -> А..П (D0 90..9F), р..я (D1 80..8F) -> Р..Я (D0 A0..AF), ё -> Ё
	text = text:gsub("\208([\176-\191])", function(b) return "\208" .. string.char(b:byte() - 32) end)
	text = text:gsub("\209([\128-\143])", function(b) return "\208" .. string.char(b:byte() + 32) end)
	text = text:gsub("\209\145", "\208\129")

	return text
end

mod._utf8_upper = utf8_upper -- pour les tests

local function stats_page_text()
	local lines = {}
	local function line(text) lines[#lines + 1] = text end
	local function stat_value_text(name)
		local value

		if name == "playtime" then
			local minutes = math.floor(stat_value("playtime") / 60)
			value = string.format("%dh%02d", math.floor(minutes / 60), minutes % 60)
		else
			value = short_number(stat_value(name))
		end

		return value
	end
	local function pair_line(a, b)
		local function part(name)
			return mod:localize("stats_line", mod:localize("stat_short_" .. name), blue(stat_value_text(name)))
		end

		line(b and (part(a) .. "  ·  " .. part(b)) or part(a))
	end

	for index, section in ipairs(STATS_LAYOUT) do
		if index > 1 then
			line("")
		end

		-- Titre de section : plus gros, en majuscules et rouge sombre (directives de texte du jeu).
		local title = mod:localize("stats_section", mod:localize("book_stats_" .. section.group))
		line(string.format("{#size(%d);color(%d,%d,%d)}%s{#reset()}", STATS_TITLE_SIZE, STATS_TITLE_COLOR[1], STATS_TITLE_COLOR[2], STATS_TITLE_COLOR[3], utf8_upper(title)))

		if section.pairs then
			for i = 1, #section.stats, 2 do
				pair_line(section.stats[i], section.stats[i + 1])
			end
		end

		for _, name in ipairs(section.pairs and {} or section.stats) do
			local difficulty = name:match("^diff_(.+)$")

			if difficulty then
				local won, lost = stat_value("won:" .. difficulty), stat_value("lost:" .. difficulty)
				local total = won + lost
				local rate = total > 0 and (tostring(math.floor(won * 100 / total + 0.5)) .. "%") or "-"

				line(mod:localize("stats_line", mod:localize("stat_name_" .. name), won_lost_text(won, lost, rate)))
			else
				line(mod:localize("stats_line", mod:localize("stat_name_" .. name), blue(stat_value_text(name))))
			end
		end
	end

	return table.concat(lines, "\n")
end

mod._stats_page_text = stats_page_text -- pour les tests

local function show_stats_page(view)
	local button = view._widgets_by_name and view._widgets_by_name.summary_button

	if button and button.content then
		button.content.title_text = mod:localize("stats_button")
	end

	local center = view._summary_widgets_by_name and view._summary_widgets_by_name.summary_center_text

	if center and center.content and view._draw_summary then
		center.content.text = stats_page_text()

		local style = center.style and center.style.text

		if style then
			style.font_size = STATS_TEXT_SIZE
			style.vertical_alignment = "top"
		end
	end
end

-- Lignes de stats : pas de récompense ni de mention « réclamée » à afficher.
local STAT_HIDDEN_STYLES = {
	"reward_background", "reward_swirl", "reward_icon", "reward_icon_background", "reward_hover",
	"reward_icon_claimed", "reward_illusion_frame", "claimed_text", "claimed_text_shadow",
}

hook_when_ready("hook", "HeroViewStateAchievements", "draw", function(func, self, ...)
	pcall(show_stats_page, self)

	local widgets = self._achievement_widgets
	local scenegraph = self.ui_scenegraph
	local mask = scenegraph and scenegraph.achievement_window_mask

	for _, widget in ipairs(widgets or {}) do
		local content, style = widget.content, widget.style

		if content and style and is_stat_id(content.id) then
			for _, style_id in ipairs(STAT_HIDDEN_STYLES) do
				local s = style[style_id]

				if s and s.color then
					s.color[1] = 0
				elseif s and s.text_color then
					s.text_color[1] = 0
				end
			end

			if content.reward_button_hotspot then
				content.reward_button_hotspot.disable_button = true
			end
		end
	end

	if widgets and mask and rawget(_G, "UISceneGraph") then
		local ok, mask_pos = pcall(UISceneGraph.get_world_position, scenegraph, "achievement_window_mask")

		if ok and mask_pos then
			local bottom, top = mask_pos[2], mask_pos[2] + mask.size[2]

			for _, widget in ipairs(widgets) do
				local content, style = widget.content, widget.style
				local icon_style = style and style.reward_icon

				if content and icon_style and TIER_BY_ID[content.id] and widget.scenegraph_id then
					local ok2, pos = pcall(UISceneGraph.get_world_position, scenegraph, widget.scenegraph_id)

					if ok2 and pos then
						local y = pos[2] + (widget.offset and widget.offset[2] or 0) + icon_style.offset[2]
						local visible = y >= bottom and y + icon_style.size[2] <= top

						icon_style.color[1] = visible and 255 or 0
					end
				end
			end
		end
	end

	return func(self, ...)
end)

-- Le livre redemande au jeu de « préparer » les succès de l'onglet ouvert.
-- On retire nos identifiants de cette liste : le jeu ne les connaît pas.
hook_when_ready("hook", "AchievementManager", "setup_achievement_data_from_list", function(func, self, achievement_ids, ...)
	local filtered = {}

	for _, achievement_id in ipairs(achievement_ids or {}) do
		if not TIER_BY_ID[achievement_id] and not is_stat_id(achievement_id) then
			filtered[#filtered + 1] = achievement_id
		end
	end

	return func(self, filtered, ...)
end)

-- Par sécurité : jamais de réclamation de récompense pour nos succès.
hook_when_ready("hook", "AchievementManager", "can_claim_achievement_rewards", function(func, self, achievement_id, ...)
	if TIER_BY_ID[achievement_id] or is_stat_id(achievement_id) then
		return false
	end

	return func(self, achievement_id, ...)
end)

-- =====================================================================
-- 6 ter. Inventaire des portraits (Héros > Cosmétiques > Portraits)
-- =====================================================================
-- Chaque série dont au moins un palier est débloqué devient un objet
-- « portrait » dans l'inventaire. Ces objets n'existent QUE sur ta machine :
-- rien n'est envoyé aux serveurs de Fatshark.
-- En équiper un change simplement l'option « Cadre équipé » du mod. Le cadre
-- officiel enregistré sur le serveur ne bouge pas : les joueurs sans le mod
-- ne reçoivent jamais un nom de cadre qu'ils ne connaissent pas (sinon crash).
-- Principe inspiré de More Items Library (Aussiemon), sans en dépendre.

local INVENTORY_PREFIX = "frames_of_valour_" -- backend_id de nos objets
local ITEM_NAME_PREFIX = "fov_item_"         -- nom de nos objets (ItemMasterList)

-- Nos cadres sont toujours proposés dans l'inventaire (plus d'option F4).
local function inventory_enabled()
	return true
end

-- Un objet par palier débloqué (pas seulement le plus haut).
local function tier_backend_id(tier_id)
	return INVENTORY_PREFIX .. tier_id
end

local function tier_from_backend_id(backend_id)
	if type(backend_id) == "string" and backend_id:sub(1, #INVENTORY_PREFIX) == INVENTORY_PREFIX then
		return TIER_BY_ID[backend_id:sub(#INVENTORY_PREFIX + 1)]
	end

	return nil
end

local function is_mod_item(item)
	return type(item) == "table" and tier_from_backend_id(item.backend_id) ~= nil
end

-- Icône dans la grille : ta texture, sinon l'icône du cadre du jeu d'origine.
local function tier_inventory_icon(tier)
	if tier.frame.texture then
		return tier.frame.texture .. "_icon"
	end

	local base = rawget(ItemMasterList, tier.frame.frame)
	local fallback = rawget(ItemMasterList, "frame_0000")

	return base and base.inventory_icon or fallback and fallback.inventory_icon or "icons_placeholder"
end

-- Fond de l'icône dans l'inventaire (couleur de rareté) selon le palier :
-- premier palier bleu (rare), paliers du milieu orange (exotique), dernier rouge (unique).
-- Succès à un seul palier : Accueil valeureux bleu, Hall of Valour rouge, les autres orange.
local SINGLE_TIER_RARITY = { valorous_welcome = "rare", hall_of_valour = "unique" }

local function tier_rarity(tier)
	local count = tier.series and tier.series.tiers and #tier.series.tiers or 1

	if count <= 1 then
		return SINGLE_TIER_RARITY[tier.series and tier.series.id] or "exotic"
	elseif tier.index == 1 then
		return "rare"
	elseif tier.index == count then
		return "unique"
	end

	return "exotic"
end

mod._tier_rarity = tier_rarity -- pour les tests
mod._all_tiers = CONFIG.tiers -- pour les tests
mod._progress_value = function(key) return progress.values[key] end -- pour les tests

-- La fiche d'un de nos objets dans ItemMasterList (créée une fois, réutilisée).
local function item_master_data(tier)
	local name = ITEM_NAME_PREFIX .. tier.id
	local data = rawget(ItemMasterList, name) or {}

	-- La fiche de l'objet.
	data.name = name
	data.key = name
	data.item_type = "frame"
	data.slot_type = "frame"
	data.rarity = tier_rarity(tier)
	data.display_name = "fov_item_name_" .. tier.id
	data.description = "fov_item_desc_" .. tier.id
	data.information_text = "information_text_frame"
	data.inventory_icon = tier_inventory_icon(tier)
	data.hud_icon = "unit_frame_02"
	data.temporary_template = frame_settings_name(tier.id)
	data.can_wield = rawget(_G, "CanWieldAllItemTemplates") or data.can_wield or {}

	-- Certaines fenêtres relisent la fiche dans ItemMasterList : on l'y range
	-- (mais PAS dans NetworkLookup : cet objet ne doit jamais passer sur le réseau).
	rawset(ItemMasterList, name, data)

	return data
end

-- Récompense affichée dans le livre des succès : l'icône du cadre du palier
-- (au survol, la fiche de l'objet). Rien n'est jamais réclamé ni envoyé au serveur.
book_reward = function(tier)
	local ok, data = pcall(item_master_data, tier)
	return ok and data and data.name or nil
end

local function build_backend_item(tier)
	local name = ITEM_NAME_PREFIX .. tier.id
	local backend_id = tier_backend_id(tier.id)
	local data = item_master_data(tier)

	return {
		backend_id = backend_id,
		ItemInstanceId = backend_id,
		ItemId = name,
		key = name,
		data = data,
		rarity = data.rarity,
		CustomData = { rarity = data.rarity },
		CatalogVersion = "1",
		PurchaseDate = "2018-03-08T00:00:00.132Z",
		RemainingUses = 1,
		UnitPrice = 0,
		IsModItem = true,
		CreatedBy = "frames_of_valour",
		bypass_skin_ownership_check = true,
	}
end

-- Le jeu reconstruit sa liste d'objets ; on y ajoute les nôtres. On travaille
-- sur une copie pour ne jamais modifier les données reçues du serveur.
hook_when_ready("hook_safe", "BackendInterfaceItemPlayfab", "_refresh_items", function(self)
	if not inventory_enabled() or type(self._items) ~= "table" then
		return
	end

	local items = {}

	for backend_id, item in pairs(self._items) do
		items[backend_id] = item
	end

	for _, series in ipairs(SERIES) do
		for _, tier_id in ipairs(series.tier_ids) do
			if is_owned(tier_id) then
				items[tier_backend_id(tier_id)] = build_backend_item(TIER_BY_ID[tier_id])
			end
		end
	end

	self._items = items
end)

-- Sécurité : même si une autre fenêtre (ou un autre mod) essaie d'enregistrer
-- un de nos objets sur le serveur, on refuse.
hook_when_ready("hook", "BackendInterfaceItemPlayfab", "set_loadout_item", function(func, self, item_id, ...)
	if tier_from_backend_id(item_id) then
		return false
	end

	return func(self, item_id, ...)
end)

local function item_interface()
	local backend = Managers.backend
	return backend and backend.get_interface and backend:get_interface("items")
end

-- Fenêtre « récompense obtenue » du livre (même affichage que le jeu : nom du
-- cadre + son icône). Les fenêtres s'enchaînent si plusieurs sont réclamées.
present_claim_reward = function(view, tier_ids)
	if type(tier_ids) ~= "table" then
		tier_ids = { tier_ids }
	end

	local interface = item_interface()

	if not interface or not view._present_reward then
		return
	end

	local Localize_fn = rawget(_G, "Localize")
	local claimed = Localize_fn and Localize_fn("achv_menu_reward_claimed_title") or ""
	local presentation = {}

	for _, tier_id in ipairs(tier_ids) do
		local item = interface:get_item_from_id(tier_backend_id(tier_id))

		if item then
			local name = Localize_fn and Localize_fn(item.data.display_name) or mod:localize("ach_name_" .. tier_id)

			presentation[#presentation + 1] = {
				{ widget_type = "description", value = { name, claimed } },
				{ widget_type = "item", value = item },
			}
		end
	end

	if #presentation > 0 then
		view:_present_reward(presentation)
	end
end

-- Demande au jeu de reconstruire sa liste d'objets (au prochain accès).
refresh_inventory = function()
	local interface = item_interface()

	if interface and interface.make_dirty then
		interface:make_dirty()
	end
end

-- Notre objet actuellement « équipé » (nil = cadre du jeu).
local function equipped_mod_item()
	if not inventory_enabled() then
		return nil
	end

	local tier_id = local_frame_id()
	local interface = tier_id and item_interface()

	return interface and interface:get_item_from_id(tier_backend_id(tier_id)) or nil
end

-- Équiper depuis l'inventaire.
hook_when_ready("hook", "HeroViewStateOverview", "_set_loadout_item", function(func, self, item, ...)
	local tier = is_mod_item(item) and tier_from_backend_id(item.backend_id)
	local item_data = type(item) == "table" and item.data

	-- Équiper un cadre depuis l'inventaire annule l'aperçu de /valour_preview.
	if item_data and item_data.slot_type == "frame" then
		preview_frame = nil
	end

	if tier then
		-- Un de nos cadres : on change l'option du mod (la série), puis on retient
		-- le palier précis pour la carrière jouée. Rien n'est envoyé au serveur.
		local option = option_for("tier_" .. tier.id)

		if mod:get("equipped_frame") ~= option then
			mod:set("equipped_frame", option, true)
		end

		local career = current_career()

		if career then
			save_career_choice(career, "tier_" .. tier.id)
		end

		broadcast_frame()
	else
		func(self, item, ...)

		-- Un cadre officiel : on revient au cadre du jeu.
		local data = type(item) == "table" and item.data

		if data and data.slot_type == "frame" and mod:get("equipped_frame") ~= "none" then
			mod:set("equipped_frame", "none", true)
		end

		return
	end

	-- Rafraîchit l'affichage de l'inventaire (coche « équipé »).
	self.loadout_sync_id = (self.loadout_sync_id or 0) + 1
	self.inventory_sync_id = (self.inventory_sync_id or 0) + 1

	if Managers.state and Managers.state.event then
		Managers.state.event:trigger("event_set_loadout_items")
	end
end)

-- Grille de l'inventaire : la coche « équipé » va sur notre objet.
hook_when_ready("hook", "ItemGridUI", "get_equipped_items", function(func, self, ...)
	local equipped = func(self, ...)
	local ours = equipped_mod_item()

	if type(equipped) == "table" and ours then
		for backend_id, item in pairs(equipped) do
			if type(item) == "table" and item.data and item.data.slot_type == "frame" then
				equipped[backend_id] = nil
			end
		end

		equipped[ours.backend_id] = ours
	end

	return equipped
end)

-- Case « Portrait » de l'équipement cosmétique : afficher notre objet.
hook_when_ready("hook", "HeroWindowCosmeticsLoadout", "_equip_item_presentation", function(func, self, item, slot, ...)
	local data = type(item) == "table" and item.data

	if data and data.slot_type == "frame" then
		item = equipped_mod_item() or item
	end

	return func(self, item, slot, ...)
end)

-- =====================================================================
-- 7. Commande de chat /valour
-- =====================================================================

local function format_value(series, value)
	if series.key == "playtime" then
		return string.format("%.1fh", value / 3600)
	end

	return tostring(math.floor(value))
end

mod:command("valour", mod:localize("command_description"), function()
	mod:echo("%s", mod:localize("msg_header"))

	if CONFIG.debug_unlock_all then
		mod:echo("%s", mod:localize("msg_debug"))
	end

	if (CONFIG.debug_target_scale or 1) ~= 1 then
		mod:echo("%s", mod:localize("msg_debug_scale", tostring(CONFIG.debug_target_scale)))
	end

	if CONFIG.debug_test_targets then
		mod:echo("%s", mod:localize("msg_debug_test"))
	end

	for _, series in ipairs(SERIES) do
		local reached = 0

		for index, tier_id in ipairs(series.tier_ids) do
			if progress.unlocked[tier_id] then
				reached = index
			end
		end

		local next_tier = TIER_BY_ID[series.tier_ids[reached + 1]]
		local status

		if next_tier then
			local value = format_value(series, series_value(series))

			if series.scope == "team_run" then
				value = value .. ", " .. mod:localize("msg_this_mission")
			end

			status = mod:localize("msg_series_next", mod:localize("ach_desc_" .. next_tier.id), value)
		else
			status = mod:localize("msg_series_done")
		end

		mod:echo("%s", mod:localize("msg_series_line",
			mod:localize("series_name_" .. series.id), reached, #series.tier_ids, status))
	end
end)

-- /valour_preview <nom>  : affiche temporairement n'importe quel cadre sur ton portrait.
--   Exemples : /valour_preview frame_season_04_tier_2   (un cadre du jeu)
--              /valour_preview skulls_t03                 (un palier du mod)
-- /valour_preview         : revient au cadre normal.
-- Pratique pour trouver le nom d'un cadre officiel ou vérifier un palier.
-- Seulement pour toi : rien n'est envoyé aux autres joueurs.
-- Outils de développement : absents de la version publique (debug_commands = false).
if CONFIG.debug_commands then
	mod:command("valour_preview", mod:localize("preview_command_description"), function(name)
		if not name or name == "" then
			preview_frame = nil
			mod:echo("%s", mod:localize("msg_preview_off"))
			return
		end

		if TIER_BY_ID[name] or UIPlayerPortraitFrameSettings[frame_settings_name(name)] then
			name = frame_settings_name(name) -- palier du mod ou cadre à l'essai (test_...)
		end

		if UIPlayerPortraitFrameSettings[name] then
			preview_frame = name
			mod:echo("%s", mod:localize("msg_preview_on", name))
		else
			mod:echo("%s", mod:localize("msg_preview_unknown", name))
		end
	end)

	-- /valour_list_frames [filtre] : liste les cadres du jeu.
	--   Exemples : /valour_list_frames            (tous, écrits dans le journal)
	--              /valour_list_frames geheim     (seulement ceux qui contiennent "geheim")
	-- Les cadres marqués * n'ont aucun objet d'inventaire : probablement inutilisés
	-- ou impossibles à obtenir. On les essaie avec /valour_preview <nom>.
	mod:command("valour_list_frames", mod:localize("list_command_description"), function(filter)
		local settings = rawget(_G, "UIPlayerPortraitFrameSettings") or {}
		local with_item = {}
		local items = rawget(_G, "ItemMasterList") or {}

		for key, item in pairs(items) do
			if type(item) == "table" and item.slot_type == "frame" then
				with_item[key] = true

				if type(item.temporary_template) == "string" then
					with_item[item.temporary_template] = true
				end
			end
		end

		local names = {}

		for name in pairs(settings) do
			if type(name) == "string" and name ~= "default" and name:sub(1, 4) ~= "fov_"
				and (not filter or filter == "" or name:find(filter, 1, true)) then
				names[#names + 1] = name
			end
		end

		table.sort(names)

		local unused = 0

		for _, name in ipairs(names) do
			local line = with_item[name] and name or (name .. " *")

			if not with_item[name] then
				unused = unused + 1
			end

			-- print() écrit directement dans le journal du jeu (console_logs).
			print("[frames_of_valour] frame: " .. line)

			if #names <= 30 then
				mod:echo("%s", line)
			end
		end

		mod:echo("%s", mod:localize("msg_list_frames", #names, unused))

		if #names > 30 then
			mod:echo("%s", mod:localize("msg_list_frames_log"))
		end
	end)
end

-- /valour_reset : remet TOUTE la progression à zéro (valeurs + paliers débloqués).
-- Seulement en mode test, pour ne pas exposer la commande aux joueurs.
if CONFIG.debug_test_targets then
	mod:command("valour_reset", mod:localize("reset_command_description"), function(confirm)
		if confirm ~= "confirm" then
			mod:echo("%s", mod:localize("msg_reset_confirm"))
			return
		end

		progress.values = {}
		progress.unlocked = {}
		progress.unlocked_at = {}
		progress.claimed = {}

		for key in pairs(run) do
			run[key] = nil
		end

		-- « Accueil valeureux » reste offert.
		local os_lib = rawget(_G, "os")

		for _, series in ipairs(SERIES_BY_KEY.welcome or {}) do
			for _, tier_id in ipairs(series.tier_ids) do
				progress.unlocked[tier_id] = true

				if os_lib and os_lib.time then
					progress.unlocked_at[tier_id] = os_lib.time()
				end
			end
		end

		save_progress()

		if refresh_inventory then
			refresh_inventory()
		end

		if broadcast_frame then
			broadcast_frame()
		end

		mod:echo("%s", mod:localize("msg_reset_done"))
	end)
end

-- /valour_debug_kills : active / désactive le diagnostic des kills (journal console_logs).
-- Test des succès Onslaught : /valour_map_win <mission> <ons|onsplus|onssquared>
-- coche une mission comme gagnée (ex : /valour_map_win military onsplus).
-- Sans argument : liste des missions. "/valour_map_win reset" efface tout.
if CONFIG.debug_commands then
	mod:command("valour_map_win", mod:localize("map_win_command_description"), function(level, variant)
		if level == "reset" then
			for key in pairs(progress.values) do
				if key:sub(1, 4) == "map:" then
					progress.values[key] = nil
				end
			end

			for _, series in ipairs(SERIES) do
				if series.book_category == "onslaught" then
					for _, tier_id in ipairs(series.tier_ids) do
						progress.unlocked[tier_id] = nil
						progress.unlocked_at[tier_id] = nil
						progress.claimed[tier_id] = nil
					end
				end
			end

			save_progress()
			refresh_inventory()
			mod:echo("Onslaught : progression effacée.")
			return
		end

		-- Missions connues : celles des actes + celles demandées en plus (Skittergate).
		local names, known = {}, false

		for _, series in ipairs(SERIES) do
			local maps = series.source.maps or series.source.extra_maps or {}

			for _, map in ipairs(maps) do
				names[#names + 1] = map
				known = known or map == level
			end
		end

		if not known or not VARIANT_RANK[variant or "ons"] then
			mod:echo("Usage : /valour_map_win <mission> <ons|onsplus|onssquared>")
			mod:echo("Missions : %s", table.concat(names, ", "))
			return
		end

		record_map_win(level, variant or "ons")
		mod:echo("%s : %s gagnée.", level_display_name(level), variant or "ons")
	end)
end

-- Sert à vérifier les noms internes des seigneurs pour « Tueur de seigneurs ».
if CONFIG.debug_commands then
	mod:command("valour_debug_kills", mod:localize("debug_kills_command_description"), function()
		debug_kills = not debug_kills
		mod:set("debug_kills", debug_kills)
		mod:echo("%s", mod:localize(debug_kills and "msg_debug_kills_on" or "msg_debug_kills_off"))
	end)
end

-- =====================================================================
-- 8. Activation / désactivation
-- =====================================================================

mod.on_enabled = function()
	inject_materials()
end

mod.on_disabled = function()
	save_progress()
	refresh_inventory()
	remove_materials()
end

mod.on_unload = function()
	save_progress()
	remove_materials()
end
