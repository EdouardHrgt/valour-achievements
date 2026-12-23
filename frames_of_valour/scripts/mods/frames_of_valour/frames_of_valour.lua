--[[
	=====================================================================
	  FRAMES OF VALOUR - main script
	=====================================================================
	How it works overall:
	  1. One frame per tier is declared in the game table UIPlayerPortraitFrameSettings.
	  2. Progress is counted by hooking the game's statistics
	     functions (the ones that feed the scoreboard).
	  3. When a threshold is reached, the tier is unlocked and saved.
	  4. CosmeticSystem.get_equipped_frame is hooked so the HUD shows
	     our frame instead of the game's.
	  5. Players who have the mod exchange their frame over the VMF network.

	VMF docs: https://vmf-docs.verminti.de
	Game code: https://github.com/Aussiemon/Vermintide-2-Source-Code

	Lua reminder: "local" = variable only visible in this file,
	"~=" means "not equal", ".." concatenates strings, and
	tables start at index 1.
]]

local mod = get_mod("frames_of_valour")

-- =====================================================================
-- 0. "When ready" hooks
-- =====================================================================
-- Many game screens (HUD, Tab, achievements book...) are only loaded
-- during a game. We only hook a game class once it really
-- exists: we retry regularly until it is there.
-- kind = "hook" (can change the result) or "hook_safe" (only observes).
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

-- Default size and position of a textured frame (like the official frames).
local TEXTURE_SIZE = { 126, 138 }
local TEXTURE_OFFSET = { 0, -60, 0 }

-- Indexes to quickly find a series or a tier by its id.
local SERIES_BY_ID, TIER_BY_ID = {}, {}
for _, series in ipairs(SERIES) do SERIES_BY_ID[series.id] = series end
for _, tier in ipairs(TIERS) do TIER_BY_ID[tier.id] = tier end

-- Series grouped by tracked statistic: { ["stat:headshots"] = { series, ... } }
local SERIES_BY_KEY = {}
for _, series in ipairs(SERIES) do
	SERIES_BY_KEY[series.key] = SERIES_BY_KEY[series.key] or {}
	table.insert(SERIES_BY_KEY[series.key], series)
end

-- Game statistics to watch (everything else is ignored right away).
local WATCHED_STATS = { kills_per_breed = true, revives = true, kills_melee = true, kills_ranged = true, headshots = true }
for _, series in ipairs(SERIES) do
	if series.source.stat then
		WATCHED_STATS[series.source.stat] = true
	end
end

-- Name under which a tier is registered in the game table.
-- The "fov_" prefix avoids any conflict with the official frames.
local function frame_settings_name(tier_id)
	return "fov_" .. tier_id
end

-- =====================================================================
-- 1. Frame declarations
-- =====================================================================

-- Vertical shift of the level text (in frame units, + = up) for frames whose
-- level plaque is not where the game draws the level (config: level_offset).
local LEVEL_OFFSET_BY_FRAME = {}

local function register_frame(tier)
	local layers

	if tier.frame.texture then
		-- Your own image: a single layer.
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
		-- Placeholder frame: copy of a game frame (otherwise we would modify the original!).
		local base = UIPlayerPortraitFrameSettings[tier.frame.frame]

		if not base then
			mod:warning("Cadre introuvable : '%s' (palier %s). Utilisation de 'default'.",
				tostring(tier.frame.frame), tier.id)
			base = UIPlayerPortraitFrameSettings.default
		end

		layers = table.clone(base)

		-- Keep only some layers of the game frame (e.g. { 1, 4 }).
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

	-- Tint of all layers...
	if tier.frame.color then
		for _, layer in ipairs(layers) do
			layer.color = table.clone(tier.frame.color)
		end
	end

	-- ...or layer by layer. Numbers are those of the ORIGINAL frame
	-- (before the `layers` filter).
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

	-- Layers added on top (e.g. gems).
	for _, extra in ipairs(tier.frame.extra_layers or {}) do
		local layer = table.clone(extra)
		layer.layer = layer.layer or 12
		layer.color = layer.color or { 255, 255, 255, 255 }
		layers[#layers + 1] = layer
	end

	UIPlayerPortraitFrameSettings[frame_settings_name(tier.id)] = layers
	LEVEL_OFFSET_BY_FRAME[frame_settings_name(tier.id)] = tier.frame.level_offset
end

for _, tier in ipairs(TIERS) do
	register_frame(tier)
end

-- Test frames (config.test_frames): registered as "fov_test_<id>",
-- only visible with /valour_preview test_<id>.
if CONFIG.use_custom_textures then
	for _, test in ipairs(CONFIG.test_frames or {}) do
		register_frame({
			id = "test_" .. test.id,
			frame = { texture = test.texture, size = test.size, offset = test.offset, level_offset = test.level_offset },
		})
	end
end

-- Custom textures: we add our materials to the list the game
-- injects into every UI it creates (UIRenderer._injected_material_sets).
-- The mod package (which contains these materials) is loaded before this script.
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
-- 2. Saved progress
-- =====================================================================
-- mod:get / mod:set read and write the game config file
-- (%AppData%\Fatshark\Vermintide 2\user_settings.config). VMF writes to
-- disk on every game state change (mission loading, etc.).
--
-- progress.values[series_id]   = personal total (seconds for playtime)
-- progress.unlocked[tier_id]   = true

--
-- SIGNATURE: every saved value comes with a fingerprint computed
-- with a key specific to the mod. A value edited by hand in the file no longer
-- has the right fingerprint: it is ignored on load (reset to zero).
-- It is not tamper-proof (the mod's code is readable), but it prevents
-- cheating in two clicks with Notepad.

local SIGNATURE_KEY = "fov|v1|9c2e7a41"

-- Fingerprint of a string: two simple 32-bit hashes, in hexadecimal.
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
		-- Old format without signature (before this version): accepted once.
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

	-- Rewards "claimed" in the book (click on the achievement, like the official ones).
	for key in pairs(saved.claimed or {}) do
		if progress.unlocked[key] and sigs and sigs["c:" .. key] == sign("c", key, true) then
			progress.claimed[key] = true
		end
	end

	-- Unlock date (seconds since 1970), also signed.
	for key, timestamp in pairs(saved.unlocked_at or {}) do
		if progress.unlocked[key] and sigs and sigs["t:" .. key] == sign("t", key, timestamp) then
			progress.unlocked_at[key] = timestamp
		end
	end
end

-- Happy Hour (formerly Guardian Angel) used to count health given to allies; it now counts
-- potions drunk. The old value is cleared once (tiers already earned are kept).
if progress.values["migration:guardian_potions"] == nil then
	progress.values.guardian_angel = nil
	progress.values["stats:heal_given"] = nil
	progress.values["migration:guardian_potions"] = 1
end

if tampered then
	mod:warning("Progression modifiée hors du jeu détectée : les valeurs concernées ont été ignorées.")
end

local function save_progress()
	-- Values are saved as integers, so that the signature
	-- stays identical after going through the config file.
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

-- "Owned" frame: achievement unlocked AND reward claimed in the book.
-- Only these frames are in the inventory and can be displayed.
local function is_owned(tier_id)
	return CONFIG.debug_unlock_all or (progress.unlocked[tier_id] == true and progress.claimed[tier_id] == true)
end

-- Counters of the current mission, for the whole team: { ["kills:elites"] = 12, ... }
-- Reset on every level load.
local run = {}

-- Current value of a series (personal total or team total for the mission).
-- Number of tiers earned that count towards a final achievement:
-- "Hall of Valour" = all except Onslaught, "Unbroken" = those of the Onslaught series.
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

	-- Extra missions to win (Unbroken: Skittergate, any Onslaught).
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
-- 3. Unlocking
-- =====================================================================

local broadcast_frame -- defined below (section 6)
local refresh_inventory -- defined below (section 6 ter)
local check_meta -- defined right after check_series

local function unlock(tier)
	if progress.unlocked[tier.id] then
		return
	end

	progress.unlocked[tier.id] = true

	-- The "os" module is not always available in the game: we check.
	local os_lib = rawget(_G, "os")

	if os_lib and os_lib.time then
		progress.unlocked_at[tier.id] = os_lib.time()
	end

	save_progress()

	mod:echo("%s", mod:localize("msg_unlocked", mod:localize("ach_name_" .. tier.id)))

	-- New item (or upgraded item) in the portrait inventory.
	if refresh_inventory then
		refresh_inventory()
	end

	-- If the player displays this series, their frame just changed: we tell the others.
	if broadcast_frame and mod:get("equipped_frame") == "series_" .. tier.series.id then
		broadcast_frame()
	end

	-- One more tier: the final achievement may be reached.
	if tier.series.key ~= "meta" and check_meta then
		check_meta()
	end
end

-- Onslaught achievements: a map won in a difficulty = progress.values["map:<difficulty>:<map>"] = 1.
-- Onslaught² still counts for the lower tiers, but has no tier of its own
-- (dedicated achievements planned). Dutch Spice is the top tier.
local VARIANT_RANK = { ons = 1, onsplus = 2, onssquared = 3, dutch = 4 }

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

-- Checks the tiers of a series.
-- `at_victory` = true when called at the end of a won mission.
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

	-- "at most" only makes sense at the end of a mission: we only check on victory.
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

-- Map won in an Onslaught difficulty: also counts for the lower difficulties.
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

	check_meta() -- Unbroken also counts Skittergate, which has no tier of its own

	save_progress()

	return true
end

mod._record_map_win = record_map_win -- for the tests
mod._maps_done = maps_done

-- Adds `amount` to a tracked statistic.
-- `is_local` = the stat concerns the local player (for personal series).
-- Statistics ("Valour Stats" tab of the book): totals saved in
-- progress.values as "stats:<name>". Personal, except lords (team).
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
		add_stat("lords", amount) -- lords: whole team, like Lord Slayer
	end

	local series_list = SERIES_BY_KEY[key]

	if not series_list then
		return
	end

	for _, series in ipairs(series_list) do
		if series.scope == "personal" then
			-- team = true: the team's kills count too (player's mission).
			if is_local or series.source.team then
				progress.values[series.id] = (progress.values[series.id] or 0) + amount
				check_series(series)
			end
		else
			check_series(series)
		end
	end
end

-- Achievements given on install ("Valorous Welcome"): unlocked on load.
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

	-- Final achievement already earned (e.g. tiers earned before it was added).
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
-- 4. Context (in a mission? Versus?) and enemy categories
-- =====================================================================

local function in_mission()
	-- Managers.state.game_mode only exists during a game,
	-- and DamageUtils.is_in_inn is true in the Keep.
	return Managers.state ~= nil
		and Managers.state.game_mode ~= nil
		and not (rawget(_G, "DamageUtils") and DamageUtils.is_in_inn)
end

local function is_versus()
	local mechanism = Managers.mechanism
	return mechanism ~= nil and mechanism:current_mechanism_name() == "versus"
end

-- Achievements only count in the campaign (regular missions, including
-- events and deeds): not Versus, Chaos Wastes or Weaves.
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

-- Elites and specials: lists from the end-of-game scoreboard (ScoreboardHelper),
-- to count exactly like the game. Monsters: list from the config.
local CATEGORY_BREEDS = { elites = {}, specials = {}, monsters = {}, lords = {} }

-- Achievements on specific enemies (source.breeds): one category per achievement,
-- counted as "kills:<achievement id>".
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

-- /valour_debug_kills diagnostic: writes to the log (console_logs), prefix [fov_debug]:
--   - at mission start (on the 1st kill): host or not, map, mode, players (you / human / bot);
--   - each enemy type killed (once per mission), and each monster / lord / boss every time,
--     with the player who got the kill (source 1: kills_per_breed statistic);
--   - in parallel, monster / lord / boss deaths seen by StatisticsUtil.register_kill
--     (source 2), to find out which one works when not hosting.
-- The setting is remembered: it stays on at the next launch until turned off.
-- Only with the development commands (debug_commands in the config).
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

-- Who is behind a stats_id: "you", "human:<name>", "bot:<name>" or "unknown".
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

-- Source 2: unit death seen by StatisticsUtil.register_kill (if the function exists).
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
-- 5. Counting
-- =====================================================================

-- Playtime: VMF calls mod.update every frame (dt = frame duration).
local SAVE_INTERVAL = 60 -- seconds
local time_since_save = 0
local PLAYTIME_SERIES = SERIES_BY_KEY.playtime or {}

local time_since_hook_retry = 0

local safe_difficulty

-- Game difficulty ("hardest" = Legend, "cataclysm", "cataclysm_2", "cataclysm_3"...).
safe_difficulty = function()
	local ok, difficulty = pcall(function()
		return Managers.state.difficulty:get_difficulty()
	end)

	return ok and type(difficulty) == "string" and difficulty or "unknown"
end


-- End of a campaign mission. Win: declared by the game (/win included).
-- Loss: defeat screen (team wiped) or /restart. Leaving the game
-- or disconnecting does NOT count (common in modded play to test something).
local function finish_mission_stats(won)
	if not run.stats_mission or run.stats_done then
		return
	end

	run.stats_done = true
	add_stat((won and "won:" or "lost:") .. (run.difficulty or safe_difficulty()), 1)
	save_progress()
end

-- =====================================================================
-- Onslaught achievements: difficulty and real victory detection
-- =====================================================================
-- Onslaught and Onslaught Plus add their tag to the game name
-- ("||Onslaught|| Bobely") for a few seconds, at launch from the Keep:
-- we watch it in the Keep and remember it for the mission.
-- OnslaughtPlus & OnslaughtSquared (recent versions) also set a lobby data key
-- "onslaught_mode" ("onslaughtplus", "onslaughtsquared" or "none"), kept for the
-- whole game: it is the only way to tell Onslaught² apart, and it also works for
-- players joining mid-mission. When present, it takes priority over the tag.
-- Beastmen Loader (used by most modded players, required for Onslaught
-- Vanquisher) syncs its mutator state to every player who has it:
-- mod_mutator_state.onslaught holds one of its ONSLAUGHT values.
local ONS = CONFIG.onslaught or {}
local LOBBY_ONS_MODE = { onslaughtplus = "onsplus", onslaughtsquared = "onssquared" }
local BEASTMEN_LOADER = "Beastmen Loader"
-- Dutch Spice is above Onslaught² (top tier: C3DWDUTCH).
local BL_ONS_MODE = { Onslaught = "ons", OnslaughtPlus = "onsplus", OnslaughtSquared = "onssquared", DutchSpice = "dutch" }
local ons_seen_tag = nil
local ons_watch_timer = 0
-- Time since the tag disappeared while we are still in the Keep. The tag
-- vanishes ~2 s before the level loads; if we are still in the Keep a few
-- seconds later, the launch was cancelled or Onslaught was turned off.
local ons_tag_gone_time = 0
local ONS_TAG_FORGET_DELAY = 5

local function lobby_name()
	local ok, name = pcall(function()
		return Managers.state.network:lobby():lobby_data("unique_server_name")
	end)

	return ok and type(name) == "string" and name or ""
end

-- Variant given by the "onslaught_mode" lobby key (nil if absent or "none").
local function lobby_ons_mode()
	local ok, value = pcall(function()
		return Managers.state.network:lobby():lobby_data("onslaught_mode")
	end)

	return ok and LOBBY_ONS_MODE[value] or nil
end

-- Variant given by Beastmen Loader (nil if absent, off or another mode).
local function beastmen_loader_mode()
	local ok, variant = pcall(function()
		local bl = get_mod(BEASTMEN_LOADER)
		local value = bl and bl.mod_mutator_state and bl.mod_mutator_state.onslaught

		if value == nil then
			return nil
		end

		-- Compare with its ONSLAUGHT table ({ Onslaught = ..., OnslaughtPlus = ... }).
		for name, enum_value in pairs(bl.ONSLAUGHT or {}) do
			if enum_value == value then
				return BL_ONS_MODE[name]
			end
		end

		return BL_ONS_MODE[tostring(value)]
	end)

	return ok and variant or nil
end

-- Deathwish, read from Beastmen Loader ("On" when active, "Off" otherwise).
-- Required for every Onslaught Vanquisher win.
local function beastmen_loader_deathwish()
	local ok, active = pcall(function()
		local bl = get_mod(BEASTMEN_LOADER)
		local value = bl and bl.mod_mutator_state and bl.mod_mutator_state.deathwish

		return value == true or value == "On"
	end)

	return ok and active or false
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
			ons_tag_gone_time = 0
		elseif ons_seen_tag then
			ons_tag_gone_time = ons_tag_gone_time + 0.2

			if ons_tag_gone_time >= ONS_TAG_FORGET_DELAY then
				ons_seen_tag = nil
				ons_tag_gone_time = 0
			end
		end
	end
end

local function is_server()
	local ok, server = pcall(function()
		return Managers.player.is_server
	end)

	return ok and server == true
end

-- Client: the end of the mission is decided by the host. Real end = an activated end zone.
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

-- Campaign victory: counts for the Onslaught achievements if everything is met.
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

	local deathwish = run.deathwish or beastmen_loader_deathwish()

	if legit and deathwish and minutes >= (ONS.min_minutes or 9) and kills >= (ONS.min_team_kills or 1000) then
		record_map_win(current_level_key(), variant)
	end
end

-- Guests joining mid-mission: the tag in the game name has
-- already disappeared. The host's mod (if it also has Valour Achievements) sends them
-- the Onslaught difficulty it saw at launch.
local ons_received = nil -- { level = ..., variant = ... } received from the host
local ONS_SHARE_INTERVAL = 15
local ons_lobby_timer = 0
local ons_share_timer = 0

mod:network_register("fov_ons_mode", function(sender_peer_id, level, variant)
	if is_server() or type(level) ~= "string" or not VARIANT_RANK[variant] then
		return
	end

	ons_received = { level = level, variant = variant }

	-- Mission already started on our side without a tag seen: we use the host's.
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

	-- Duration of the current mission (reset on every level load).
	run.run_time = (run.run_time or 0) + dt
	add_stat("playtime", dt)

	-- Current campaign mission: its difficulty is used for the win / loss record.
	if not run.stats_mission then
		run.stats_mission = true
		run.difficulty = safe_difficulty()

		if run.difficulty == "cataclysm_3" then
			run.deathwish = beastmen_loader_deathwish()
			run.ons_variant = lobby_ons_mode()
				or beastmen_loader_mode()
				or ons_seen_tag
				or (ons_received and ons_received.level == current_level_key() and ons_received.variant)
				or nil
		end
	end

	-- The "onslaught_mode" lobby key and Beastmen Loader's state stay during the
	-- whole game: re-read them regularly (late joiners, data arriving after the
	-- level load).
	if run.difficulty == "cataclysm_3" then
		ons_lobby_timer = ons_lobby_timer + dt

		if ons_lobby_timer >= 1 then
			ons_lobby_timer = 0

			local mode = lobby_ons_mode() or beastmen_loader_mode()

			if mode then
				run.ons_variant = mode
			end

			run.deathwish = run.deathwish or beastmen_loader_deathwish()
		end
	end

	-- Host: regular reminder of the difficulty to guests (a message sent right
	-- when a player joins can leave before VMF is ready on their side).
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

-- New level loaded -> mission counters reset.
mod.on_game_state_changed = function(status, state_name)
	apply_pending_hooks()

	if state_name == "StateIngame" and status == "enter" then
		run = {}

		if current_level_key() == "inn_level" then
			ons_seen_tag = nil -- back to the Keep: waiting for the next launch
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

-- All game statistics go through increment_stat (+1) or
-- modify_stat_by_amount (+amount, e.g. damage). This is what feeds the
-- end-of-game scoreboard, for ALL players of the team.
local function on_stat(stats_id, stat_name, sub_name, amount)
	if not WATCHED_STATS[stat_name] or not in_mission() or not is_campaign() then
		return
	end

	local local_player = Managers.player:local_player()
	local is_local = local_player ~= nil and local_player:stats_id() == stats_id

	if stat_name == "kills_per_breed" then
		-- sub_name = enemy type killed (e.g. "skaven_storm_vermin")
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

-- hook_safe = our function is called AFTER the original one, without being able to break it.
-- Names in quotes let VMF apply the hook even if the
-- class is not loaded yet at startup.
local probe_on_stat, probe_on_victory -- PROBE (test), defined below

hook_when_ready("hook_safe", "StatisticsDatabase", "increment_stat", function(self, stats_id, stat_name, sub_name)
	on_stat(stats_id, stat_name, sub_name, 1)
	if probe_on_stat then
		probe_on_stat(stats_id, stat_name, sub_name)
	end
end)

hook_when_ready("hook_safe", "StatisticsDatabase", "modify_stat_by_amount", function(self, stats_id, stat_name, ...)
	-- The amount is the LAST argument (e.g. stats_id, "damage_taken", 25).
	local n = select("#", ...)
	local amount = n > 0 and select(n, ...) or 0
	local sub_name = n > 1 and select(1, ...) or nil

	if type(amount) == "number" and amount > 0 then
		on_stat(stats_id, stat_name, sub_name, amount)
	end
end)

-- Potions drunk (Happy Hour): speed, strength and concentration, not healing potions.
-- The end of the drinking action runs on the player's machine, host or client.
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

-- Deaths of the local player (switch to the "dead" state, not knockdowns).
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

-- Mission lost: game_lost answers "true" only when the game
-- ended in a defeat (defeat screen), on the host as on the clients.
-- The game also asks it elsewhere (music...): we only look at the answer.
hook_when_ready("hook", "GameModeManager", "game_lost", function(func, self, ...)
	local lost = func(self, ...)

	if lost and is_campaign() then
		finish_mission_stats(false)
	end

	return lost
end)

-- /restart: restart of the current mission (host side) = loss.
hook_when_ready("hook_safe", "GameModeManager", "retry_level", function()
	if is_campaign() then
		finish_mission_stats(false)
	end
end)

-- Mission won: the game calls register_complete_level in its "victory" branch.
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
-- 6. Frame display + network sync between modded players
-- =====================================================================

-- Frames of other players who have the mod: { [peer_id] = tier_id }
local remote_frames = {}

-- Preview forced by the /valour_preview command (frame name, or nil).
local preview_frame = nil

-- Highest unlocked tier of a series (nil if none).
local function highest_tier(series)
	for index = #series.tier_ids, 1, -1 do
		if is_owned(series.tier_ids[index]) then
			return index, series.tier_ids[index]
		end
	end

	return nil
end

-- Possible values of a frame choice:
--   "none"              -> game frame
--   "series_skulls"     -> skulls series, highest unlocked tier (upgrades by itself)
--   "tier_skulls_t01"   -> a specific tier, chosen in the inventory
local function tier_from_setting(value)
	if type(value) == "string" and value:sub(1, 5) == "tier_" then
		return TIER_BY_ID[value:sub(6)]
	end

	return nil
end

-- "series_skulls" (or "tier_skulls_t01") -> the "skulls" series
local function series_from_setting(value)
	if type(value) == "string" and value:sub(1, 7) == "series_" then
		return SERIES_BY_ID[value:sub(8)]
	end

	local tier = tier_from_setting(value)
	return tier and tier.series or nil
end

-- Id of the tier displayed for a choice (nil = game frame).
local function frame_id_for_setting(value)
	local tier = tier_from_setting(value)

	-- Specific tier: displayed if unlocked, otherwise the highest of the series.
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

-- The choice of the career being played. "equipped_frame" (the F4 option) holds the
-- series; if a specific tier was chosen in the inventory, it is stored
-- in "frames_by_career" and takes over (see below).
local current_choice

-- Id of the tier displayed by the local player (nil = game frame).
local function local_frame_id()
	return frame_id_for_setting(current_choice())
end

-- ---------------------------------------------------------------------
-- One frame per career
-- ---------------------------------------------------------------------
-- Choices are saved in the "frames_by_career" option:
--   { es_mercenary = "series_skulls", we_shade = "none", ... }
-- On every career change, we copy the new career's choice
-- into "equipped_frame" (the option visible in the F4 menu).

-- "es_mercenary" from the game's hero and career numbers.
local function career_name_of(profile_index, career_index)
	local profiles = rawget(_G, "SPProfiles")
	local profile = profiles and type(profile_index) == "number" and profiles[profile_index]
	local career = profile and profile.careers and type(career_index) == "number" and profile.careers[career_index]

	return career and career.name or nil
end

-- Career currently played (nil if not known yet, e.g. while loading).
local function current_career()
	-- At game start, local_player() crashes until the network is ready.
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

-- Choice saved for a career ("none" if nothing).
local function setting_for_career(career)
	local map = frames_by_career()
	return map and map[career] or "none"
end

-- Saves the choice for a career.
local function save_career_choice(career, value)
	local map = frames_by_career() or {}
	map[career] = value
	mod:set("frames_by_career", map)
end

-- Value of the F4 option matching a choice: the specific tier if it has its
-- own entry in the list (series with several tiers), otherwise the series.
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

	-- Specific tier of the same series as the F4 option: that is the one that counts.
	if tier_from_setting(saved) and series_from_setting(saved) == series_from_setting(equipped) then
		return saved
	end

	return equipped
end

-- Network calls must be declared when the mod loads.
mod:network_register("fov_frame", function(sender_peer_id, tier_id)
	-- Only known ids are accepted, to avoid a crash if versions differ.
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

-- Change in the F4 menu.
mod.on_setting_changed = function(setting_id)
	if setting_id == "language" then
		-- Texts change right away (chat, book, inventory); the F4
		-- menu itself updates the next time it is opened.
		if mod._apply_language then
			mod._apply_language(mod:get("language") or "en")
		end

		return
	end

	if setting_id ~= "equipped_frame" then
		return
	end

	-- Choosing a frame (F4 or inventory) cancels the /valour_preview preview.
	preview_frame = nil

	-- The choice only applies to the career being played.
	local career = current_career()

	if career then
		save_career_choice(career, mod:get("equipped_frame"))
	end

	local equipped = mod:get("equipped_frame")
	local series = series_from_setting(equipped)
	local chosen_tier = tier_from_setting(equipped)

	if chosen_tier and not is_owned(chosen_tier.id) then
		-- Specific tier not earned yet: we show the highest of the series.
		mod:echo("%s", mod:localize("msg_locked", mod:localize("ach_name_" .. chosen_tier.id)))
	elseif series and not highest_tier(series) then
		mod:echo("%s", mod:localize("msg_locked", mod:localize("ach_name_" .. series.tier_ids[1])))
	end

	broadcast_frame()
end

-- Watches the career being played and applies its frame when it changes.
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

	-- First time with this version: the frame chosen before stays on the
	-- current career; the other careers keep their game frame.
	if not frames_by_career() then
		save_career_choice(career, mod:get("equipped_frame") or "none")
	end

	local value = setting_for_career(career)
	local tier = tier_from_setting(value)
	local option = option_for(value)

	if mod:get("equipped_frame") ~= option then
		-- on_setting_changed would only save the series: we put the specific tier back afterwards.
		mod:set("equipped_frame", option, true) -- also tells the other players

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

-- ===================== PROBE (TEST, to be removed) =====================
-- Goal: validate "real" victories (not /win) in C3 Onslaught /
-- Onslaught Plus, on the host and on clients. Only writes to the log.
-- Beastmen Loader state, for the log: "onslaught=<value> (<ONSLAUGHT name>), deathwish=..., ...".
local function probe_beastmen_loader()
	local ok, text = pcall(function()
		local bl = get_mod(BEASTMEN_LOADER)

		if not bl then
			return "absent"
		end

		local parts = {}

		for key, value in pairs(bl.mod_mutator_state or {}) do
			local name = ""

			for enum_name, enum_value in pairs(bl.ONSLAUGHT or {}) do
				if enum_value == value and type(value) ~= "boolean" then
					name = " (" .. tostring(enum_name) .. ")"
				end
			end

			parts[#parts + 1] = tostring(key) .. "=" .. tostring(value) .. name
		end

		local enum = {}

		for enum_name, enum_value in pairs(bl.ONSLAUGHT or {}) do
			enum[#enum + 1] = tostring(enum_name) .. "=" .. tostring(enum_value)
		end

		return "state{" .. table.concat(parts, ", ") .. "} ONSLAUGHT{" .. table.concat(enum, ", ") .. "}"
	end)

	return ok and text or ("erreur : " .. tostring(text))
end

-- Raw value of the "onslaught_mode" lobby key (OnslaughtPlus & OnslaughtSquared).
local function probe_lobby_mode()
	local ok, value = pcall(function()
		return Managers.state.network:lobby():lobby_data("onslaught_mode")
	end)

	return ok and tostring(value) or "?"
end

local function probe_log(fmt, ...)
	print("[frames_of_valour][probe] " .. string.format(fmt, ...))
end

local probe_tag = nil      -- Onslaught tag seen in the Keep
local probe_last_name = nil
local probe_timer = 0
local probe_mission_time = 0   -- seconds spent in the level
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
		-- Each enemy type killed, once per mission (looking for Onslaught²'s own elite).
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
		probe_log("===== entrée niveau %s, difficulté %s, marque retenue=%s, serveur=%s, onslaught_mode=%s", level,
			tostring(safe_difficulty()), tostring(probe_tag), tostring(probe_is_server()), probe_lobby_mode())
		probe_log("Beastmen Loader : %s", probe_beastmen_loader())
		if level == "inn_level" then
			probe_tag = nil
		end
		probe_mission_time = 0
		probe_my_kills = 0
		probe_team_kills = 0
		probe_breeds_seen = {}
		-- Everything mentioning "squared" / "champion" in the game (global variables, enemy types).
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

-- Host: where does the mission end come from? End zone or level script = real
-- victory; anything else (e.g. /win from the GoToLevel mod) = does not count.
-- WARNING: this hook is used by the Onslaught achievements, it STAYS when the probe is removed
-- (only the "if CONFIG.debug_difficulty_probe" block must be removed).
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

-- Everyone: victory declared by the game
probe_on_victory = function()
	if not CONFIG.debug_difficulty_probe then
		return
	end
	probe_log("VICTOIRE niveau %s, difficulté %s, marque=%s, onslaught_mode=%s, retenu=%s, serveur=%s, durée=%dmin%02ds, kills moi=%d équipe=%d, zones de fin : %s",
		probe_level_key(), tostring(safe_difficulty()), tostring(probe_tag), probe_lobby_mode(), tostring(run.ons_variant), tostring(probe_is_server()),
		math.floor(probe_mission_time / 60), math.floor(probe_mission_time % 60), probe_my_kills, probe_team_kills, probe_end_zones())
	probe_log("Beastmen Loader : %s", probe_beastmen_loader())
end



-- Name of the mod frame to display for a player (nil = keep the game frame).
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

-- HUD (portraits at the bottom left): it asks for each player's frame here.
-- hook (not hook_safe): we can replace the returned value.
hook_when_ready("hook", "CosmeticSystem", "get_equipped_frame", function(func, self, unit)
	local original_frame = func(self, unit)

	if not Unit.alive(unit) then
		return original_frame
	end

	local player = Managers.player:owner(unit)

	return player and mod_frame_for_player(player) or original_frame
end)

-- Player list (Tab): for humans, it directly reads the equipped
-- official frame (CosmeticUtils.get_cosmetic_slot). We replace this
-- answer ONLY while the list is updating, so nothing else is touched.
local in_player_list = false

hook_when_ready("hook", "IngamePlayerListUI", "_update_player_information", function(func, self, ...)
	in_player_list = true
	local results = { pcall(func, self, ...) }
	in_player_list = false

	if not results[1] then
		error(results[2], 0) -- we pass on the game's original error
	end

	return unpack(results, 2)
end)

hook_when_ready("hook", "CosmeticUtils", "get_cosmetic_slot", function(func, player, slot, ...)
	local result = func(player, slot, ...)

	if in_player_list and slot == "slot_frame" and player then
		local frame_name = mod_frame_for_player(player)

		if frame_name then
			-- The list only uses item_name (= name of the frame to draw).
			return { item_name = frame_name }
		end
	end

	return result
end)

-- Screens that ONLY show your own heroes (character selection,
-- main menu, hero "character" and "options" windows): they read
-- the frame equipped on the career. We replace it with your mod frame.
-- (Not in Versus: its team parade also shows the other players.)
-- When the screen specifies the career (character selection: one portrait
-- per career), we show the frame chosen for THAT career.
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

-- End-of-game scoreboards (regular missions AND Weaves): each
-- player has their official frame there. We work on a COPY of the data so
-- nothing else is modified.
local function scores_with_our_frames(players_session_scores)
	-- At the end of the game, the local player may already be leaving:
	-- we take their network id directly, and their frame from the settings.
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

-- Weaves end screen: same data, different screen.
hook_when_ready("hook", "EndViewStateWeave", "_setup_team_results", function(func, self, players_session_scores)
	return func(self, scores_with_our_frames(players_session_scores))
end)

-- Every portrait goes through UIWidgets.create_portrait_frame.
--  * level_offset: moves the level text into the frame's plaque;
--  * diagnostic (debug_log_portraits): logs WHO creates each portrait
--    (once per screen), to find the screens that do not show our frames yet.
local logged_portraits = {}

hook_when_ready("hook", "UIWidgets", "create_portrait_frame", function(func, scenegraph_id, frame_settings_name, level_text, scale, ...)
	if CONFIG.debug_log_portraits then
		local dbg = rawget(_G, "debug")
		local trace = dbg and dbg.traceback and dbg.traceback("", 2) or "?"
		local key = tostring(scenegraph_id) .. "|" .. trace:sub(1, 300)

		if not logged_portraits[key] then
			logged_portraits[key] = true
			print("[frames_of_valour] portrait: scenegraph=" .. tostring(scenegraph_id)
				.. " frame=" .. tostring(frame_settings_name) .. " pile=" .. trace:gsub("\n", " <- "))
		end
	end

	local widget = func(scenegraph_id, frame_settings_name, level_text, scale, ...)
	local level_offset = frame_settings_name and LEVEL_OFFSET_BY_FRAME[frame_settings_name]
	local level_style = level_offset and widget and widget.style and widget.style.level

	if level_style and level_style.offset then
		level_style.offset[2] = level_style.offset[2] + level_offset * (scale or 1)
	end

	return widget
end)

-- Player level: the HUD and the Tab list create each portrait with a
-- level text. If the option is checked, we pass them an empty text.
hook_when_ready("hook", "UnitFrameUI", "set_portrait_frame", function(func, self, frame_settings_name, level_text)
	if mod:get("hide_level") then
		level_text = ""
	end

	return func(self, frame_settings_name, level_text)
end)

-- Tab list: portraits of the players in the list...
hook_when_ready("hook", "IngamePlayerListUI", "_create_portrait_frame_widget", function(func, self, frame_settings_name, portrait_texture, level_text)
	if mod:get("hide_level") then
		level_text = ""
	end

	return func(self, frame_settings_name, portrait_texture, level_text)
end)

-- ...and big portrait of the selected player.
hook_when_ready("hook", "IngamePlayerListUI", "_create_player_portrait", function(func, self, frame_settings_name, portrait_texture, level_text)
	if mod:get("hide_level") then
		level_text = ""
	end

	return func(self, frame_settings_name, portrait_texture, level_text)
end)

-- =====================================================================
-- 6 bis. Achievements book (in the Keep)
-- =====================================================================
-- The book shows categories of official achievements. We add a tab
-- "Frames of Valour" to it, ONLY in this screen: the game's official list
-- (also used to sync with Fatshark's servers) is not touched.
-- Our achievements are marked "claimed": no reward button becomes active.

local BOOK_CATEGORY_KEY = "fov_book_category"
local BOOK_ONS_CATEGORY_KEY = "fov_book_onslaught"
local BOOK_SERIES_PREFIX = "fov_book_series_"
local BOOK_MAX_SUBCATEGORIES = 11 -- display limit of a book tab

-- Texts shown by the book: it looks them up through the game's localization system.
local function book_text(text_id)
	if text_id == BOOK_CATEGORY_KEY then
		return mod:localize("book_category")
	end

	if text_id == BOOK_ONS_CATEGORY_KEY then
		return mod:localize("book_onslaught")
	end

	-- Name / description of our inventory items: those of the tier reached.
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

		local series = SERIES_BY_ID[series_id]

		if series then
			return mod:localize(series.book_name and ("series_book_name_" .. series_id) or ("series_name_" .. series_id))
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

-- Our category: one subcategory per series, or per group (book_group in the config:
-- several series then share a subcategory). Too many groups -> one per type.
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
				type = "achievements", -- the book requires this field on every category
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
-- Onslaught achievements tab (Acts I, II, III and Unbroken).
local BOOK_ONS_CATEGORY = build_book_category(BOOK_ONS_CATEGORY_KEY, "onslaught")

-- "Valour Stats" tab: one line per statistic (name + value), with no
-- bar or reward. The "fovstat_..." ids are only known to the mod.
local STATS_LAYOUT = {
	-- combat: shown in pairs on the page (2 stats per line, short labels).
	{ group = "combat", pairs = true, stats = { "melee", "ranged", "elites", "specials", "monsters", "deaths" } },
	{ group = "missions", stats = { "diff_cataclysm_3", "diff_cataclysm", "diff_hardest" } },
}
local STAT_PREFIX = "fovstat_"

local function is_stat_id(id)
	return type(id) == "string" and id:sub(1, #STAT_PREFIX) == STAT_PREFIX
end

-- Onslaught Vanquisher tab: a "How it works" entry at the top,
-- with no reward (same mechanism as the lines of the Stats page).
local ONS_INFO_ID = STAT_PREFIX .. "ons_info"
local ONS_INFO_LINES = 5

if #BOOK_ONS_CATEGORY.categories > 0 then
	table.insert(BOOK_ONS_CATEGORY.categories, 1, {
		name = BOOK_SERIES_PREFIX .. "ons_info",
		type = "achievements",
		entries = { ONS_INFO_ID },
	})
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

	-- Copy of the official outline, with our tab AT THE TOP of the list
	-- (above "Missions"); cached.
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

-- The category column computes its scroll height a bit too tightly:
-- the last category (ours, under "Versus") went past the end and could not be scrolled
-- to. We add the height of one tab + a margin in the achievements screen.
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

-- "How it works" entry: the game splits the lines into 2 narrow columns and
-- shrinks each long line on its own (different text sizes). We put all the
-- lines in ONE wide column, with the same fixed text size.
local ONS_INFO_FONT_SIZE = 20
local ONS_INFO_TEXT_WIDTH = 740

hook_when_ready("hook", "HeroViewStateAchievements", "_set_requirements", function(func, self, widget, requirements, ...)
	local content = widget and widget.content
	local style = widget and widget.style

	if not (content and style and content.id == ONS_INFO_ID) then
		return func(self, widget, requirements, ...)
	end

	local checklist_content = content.checklist_1
	local checklist_style = style.checklist_1
	local entry_height = 30

	if style.checklist_2 then
		style.checklist_2.num_draws = 0
	end

	checklist_style.num_draws = 0

	for index, entry in ipairs(requirements or {}) do
		local entry_content = checklist_content[index]
		local entry_style = checklist_style.item_styles[index]

		if not (entry_content and entry_style) then
			break
		end

		checklist_style.num_draws = index
		entry_content.text = entry.name

		if entry_style.size and entry_style.size[2] then
			entry_height = entry_style.size[2]
		end

		for _, text_style in ipairs({ entry_style.text, entry_style.text_shadow }) do
			if text_style then
				text_style.dynamic_font_size = false
				text_style.font_size = ONS_INFO_FONT_SIZE
				text_style.word_wrap = false
				-- Keep the game's height (vertical placement unchanged), widen only.
				local height = text_style.size and text_style.size[2] or entry_height
				text_style.size = { ONS_INFO_TEXT_WIDTH, height }
			end
		end

		if entry_style.checkbox_marker and entry_style.checkbox_marker.color then
			entry_style.checkbox_marker.color[1] = entry.completed and 255 or 0
		end
	end

	return entry_height + checklist_style.num_draws * entry_height
end)

-- Icon of a tier: the one from the config, otherwise a trophy by rank.
local DEFAULT_TIER_ICONS = {
	"achievement_trophy_victor_level_1",
	"achievement_trophy_victor_level_2",
	"achievement_trophy_victor_level_3",
}

local function tier_icon(tier)
	return tier.series.icon or DEFAULT_TIER_ICONS[math.min(tier.index, #DEFAULT_TIER_ICONS)]
end

-- Data of one of our tiers, in the format expected by the book.
local book_reward -- defined below (inventory items section)

-- Localized name of a mission ("military" -> "Righteous Stand").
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
		-- List of missions, checked when won in this difficulty.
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
		-- Unbroken: each act (tiers earned / total) + the extra missions.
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
		-- No unlock date shown (design choice).
	elseif series.scope == "personal" then
		-- Progress bar (team achievements are played in a single mission: no bar).
		local current = series_value(series)
		local target = tier.target

		if series.key == "playtime" then
			-- In minutes: the bar really moves (the text is turned back into hours
			-- and minutes by the _set_widget_bar_progress hook below).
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
		claimed = completed and progress.claimed[tier.id] == true, -- claimed with one click, like the official ones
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

mod._stat_value, mod._short_number = stat_value, short_number -- for the tests

local function stat_entry_data(stat_id)
	local name = stat_id:sub(#STAT_PREFIX + 1)

	if stat_id == ONS_INFO_ID then
		local requirements = {}

		for i = 1, ONS_INFO_LINES do
			requirements[i] = { name = mod:localize("ons_info_req_" .. i), completed = true }
		end

		return {
			id = stat_id,
			name = mod:localize("ons_info_title"),
			desc = mod:localize("ons_info_desc"),
			icon = "achievement_trophy_victor_level_3",
			completed = true,
			claimed = true,
			requirements = requirements,
		}
	end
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
		claimed = true, -- no "claim" button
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

-- Claiming a reward: for our achievements, everything happens on your PC (the
-- frame is already in the inventory since it was unlocked); we just mark the
-- achievement as claimed and update the book like the game does.
-- Claims the reward of an unlocked tier: the frame becomes "owned".
local function claim_tier(tier_id)
	local tier = TIER_BY_ID[tier_id]

	if not tier or not is_unlocked(tier.id) or progress.claimed[tier.id] then
		return false
	end

	progress.claimed[tier.id] = true
	save_progress()

	-- The frame arrives in the inventory; if the series is displayed, it switches to the new tier.
	if refresh_inventory then
		refresh_inventory()
	end

	if broadcast_frame then
		broadcast_frame()
	end

	return true
end

mod._claim_tier = claim_tier -- for the tests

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

local present_claim_reward -- defined below (inventory items section)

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

			-- Reward window in the middle of the screen, like for official achievements.
			if present_claim_reward then
				pcall(present_claim_reward, self, content.id)
			end
		end

		return
	end

	return func(self, widget, ...)
end)

-- "Claim all": our achievements are claimed here, the official ones by the game.
hook_when_ready("hook", "HeroViewStateAchievements", "_claim_multiple_rewards", function(func, self, challenge_widgets, ...)
	local others, claimed_ids = {}, {}

	-- Copy: the game passes its own list (_claimable_challenge_widgets), from which
	-- claim_book_widget removes each claimed achievement. Going through it directly
	-- skipped every other one.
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

	-- A single window that chains all the rewards, like the game.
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

-- Playtime: the bar is in minutes, the text in hours and minutes.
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

-- Our reward icons are images outside the atlas: the game cannot
-- "mask" them when the list scrolls, they overflowed below the book. We
-- hide them as soon as they leave (even partly) the visible area of the list.
-- Book home page: the "Summary" button becomes "Stats" and Lohner's
-- letter in the middle is replaced by our statistics.
local STATS_TEXT_SIZE = 24
local STATS_TITLE_SIZE = 30
local STATS_TITLE_COLOR = { 125, 25, 15 }
local STATS_VALUE_COLOR = { 25, 60, 150 } -- values in blue, the rest in black

local function blue(text)
	return string.format("{#color(%d,%d,%d)}%s{#reset()}", STATS_VALUE_COLOR[1], STATS_VALUE_COLOR[2], STATS_VALUE_COLOR[3], text)
end

-- Wins / losses: numbers in bright green and bright red, to stand out from
-- the rest of the page (the game's font has no ✔ / ✘ symbols).
local STATS_WON_COLOR = { 0, 120, 20 }
local STATS_LOST_COLOR = { 180, 0, 0 }

local function colored(color, text)
	return string.format("{#color(%d,%d,%d)}%s{#reset()}", color[1], color[2], color[3], text)
end

local function won_lost_text(won, lost, rate)
	return string.format("%s / %s (%s)",
		colored(STATS_WON_COLOR, short_number(won)), colored(STATS_LOST_COLOR, short_number(lost)), rate)
end

-- Uppercase (accented Latin letters and Cyrillic included; Chinese has no case).
local UPPER_EXTRA = {
	["é"] = "É", ["è"] = "È", ["ê"] = "Ê", ["à"] = "À", ["â"] = "Â", ["ç"] = "Ç", ["ô"] = "Ô", ["î"] = "Î", ["û"] = "Û", ["ù"] = "Ù",
}

local function utf8_upper(text)
	text = text:upper()

	for lower, upper in pairs(UPPER_EXTRA) do
		text = text:gsub(lower, upper)
	end

	-- Cyrillic: а..п (D0 B0..BF) -> А..П (D0 90..9F), р..я (D1 80..8F) -> Р..Я (D0 A0..AF), ё -> Ё
	text = text:gsub("\208([\176-\191])", function(b) return "\208" .. string.char(b:byte() - 32) end)
	text = text:gsub("\209([\128-\143])", function(b) return "\208" .. string.char(b:byte() + 32) end)
	text = text:gsub("\209\145", "\208\129")

	return text
end

mod._utf8_upper = utf8_upper -- for the tests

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

		-- Section title: bigger, uppercase and dark red (game text directives).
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

mod._stats_page_text = stats_page_text -- for the tests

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

-- Stats lines: no reward or "claimed" mention to show.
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

-- The book asks the game again to "prepare" the achievements of the open tab.
-- We remove our ids from this list: the game does not know them.
hook_when_ready("hook", "AchievementManager", "setup_achievement_data_from_list", function(func, self, achievement_ids, ...)
	local filtered = {}

	for _, achievement_id in ipairs(achievement_ids or {}) do
		if not TIER_BY_ID[achievement_id] and not is_stat_id(achievement_id) then
			filtered[#filtered + 1] = achievement_id
		end
	end

	return func(self, filtered, ...)
end)

-- For safety: never any reward claim for our achievements.
hook_when_ready("hook", "AchievementManager", "can_claim_achievement_rewards", function(func, self, achievement_id, ...)
	if TIER_BY_ID[achievement_id] or is_stat_id(achievement_id) then
		return false
	end

	return func(self, achievement_id, ...)
end)

-- =====================================================================
-- 6 ter. Portrait inventory (Hero > Cosmetics > Portraits)
-- =====================================================================
-- Each series with at least one unlocked tier becomes a
-- "portrait" item in the inventory. These items ONLY exist on your machine:
-- nothing is sent to Fatshark's servers.
-- Equipping one simply changes the mod's "Equipped frame" option. The
-- official frame saved on the server does not change: players without the mod
-- never receive a frame name they do not know (that would crash).
-- Approach inspired by More Items Library (Aussiemon), without depending on it.

local INVENTORY_PREFIX = "frames_of_valour_" -- backend_id of our items
local ITEM_NAME_PREFIX = "fov_item_"         -- name of our items (ItemMasterList)

-- Our frames are always offered in the inventory (no F4 option anymore).
local function inventory_enabled()
	return true
end

-- One item per unlocked tier (not only the highest).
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

-- Icon in the grid: your texture, otherwise the icon of the original game frame.
local function tier_inventory_icon(tier)
	if tier.frame.texture then
		return tier.frame.texture .. "_icon"
	end

	local base = rawget(ItemMasterList, tier.frame.frame)
	local fallback = rawget(ItemMasterList, "frame_0000")

	return base and base.inventory_icon or fallback and fallback.inventory_icon or "icons_placeholder"
end

-- Icon background in the inventory (rarity color) by tier:
-- first tier blue (rare), middle tiers orange (exotic), last red (unique).
-- Single-tier achievements: Valorous Welcome blue, Hall of Valour red, the others orange.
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

mod._tier_rarity = tier_rarity -- for the tests
mod._all_tiers = CONFIG.tiers -- for the tests
mod._progress_value = function(key) return progress.values[key] end -- for the tests

-- The ItemMasterList entry of one of our items (created once, reused).
local function item_master_data(tier)
	local name = ITEM_NAME_PREFIX .. tier.id
	local data = rawget(ItemMasterList, name) or {}

	-- The item entry.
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

	-- Some windows read the entry from ItemMasterList again: we store it there
	-- (but NOT in NetworkLookup: this item must never go over the network).
	rawset(ItemMasterList, name, data)

	return data
end

-- Reward shown in the achievements book: the icon of the tier's frame
-- (on hover, the item's entry). Nothing is ever claimed or sent to the server.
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

-- The game rebuilds its item list; we add ours to it. We work
-- on a copy so we never modify the data received from the server.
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

-- Safety: even if another window (or another mod) tries to save
-- one of our items on the server, we refuse.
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

-- "Reward received" window of the book (same display as the game: name of the
-- frame + its icon). Windows chain if several are claimed.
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

-- Asks the game to rebuild its item list (on next access).
refresh_inventory = function()
	local interface = item_interface()

	if interface and interface.make_dirty then
		interface:make_dirty()
	end
end

-- Our item currently "equipped" (nil = game frame).
local function equipped_mod_item()
	if not inventory_enabled() then
		return nil
	end

	local tier_id = local_frame_id()
	local interface = tier_id and item_interface()

	return interface and interface:get_item_from_id(tier_backend_id(tier_id)) or nil
end

-- Equipping from the inventory.
hook_when_ready("hook", "HeroViewStateOverview", "_set_loadout_item", function(func, self, item, ...)
	local tier = is_mod_item(item) and tier_from_backend_id(item.backend_id)
	local item_data = type(item) == "table" and item.data

	-- Equipping a frame from the inventory cancels the /valour_preview preview.
	if item_data and item_data.slot_type == "frame" then
		preview_frame = nil
	end

	if tier then
		-- One of our frames: we change the mod's option (the series), then remember
		-- the specific tier for the career being played. Nothing is sent to the server.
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

		-- An official frame: we go back to the game frame.
		local data = type(item) == "table" and item.data

		if data and data.slot_type == "frame" and mod:get("equipped_frame") ~= "none" then
			mod:set("equipped_frame", "none", true)
		end

		return
	end

	-- Refreshes the inventory display ("equipped" checkmark).
	self.loadout_sync_id = (self.loadout_sync_id or 0) + 1
	self.inventory_sync_id = (self.inventory_sync_id or 0) + 1

	if Managers.state and Managers.state.event then
		Managers.state.event:trigger("event_set_loadout_items")
	end
end)

-- Inventory grid: the "equipped" checkmark goes on our item.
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

-- "Portrait" slot of the cosmetic equipment: show our item.
hook_when_ready("hook", "HeroWindowCosmeticsLoadout", "_equip_item_presentation", function(func, self, item, slot, ...)
	local data = type(item) == "table" and item.data

	if data and data.slot_type == "frame" then
		item = equipped_mod_item() or item
	end

	return func(self, item, slot, ...)
end)

-- =====================================================================
-- 7. /valour chat command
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

-- /valour_preview <name>  : temporarily shows any frame on your portrait.
--   Examples: /valour_preview frame_season_04_tier_2   (a game frame)
--              /valour_preview skulls_t03                 (a mod tier)
-- /valour_preview         : back to the normal frame.
-- Handy to find the name of an official frame or check a tier.
-- Only for you: nothing is sent to the other players.
-- Development tools: absent from the public version (debug_commands = false).
if CONFIG.debug_commands then
	mod:command("valour_preview", mod:localize("preview_command_description"), function(name)
		if not name or name == "" then
			preview_frame = nil
			mod:echo("%s", mod:localize("msg_preview_off"))
			return
		end

		if TIER_BY_ID[name] or UIPlayerPortraitFrameSettings[frame_settings_name(name)] then
			name = frame_settings_name(name) -- mod tier or test frame (test_...)
		end

		if UIPlayerPortraitFrameSettings[name] then
			preview_frame = name
			mod:echo("%s", mod:localize("msg_preview_on", name))
		else
			mod:echo("%s", mod:localize("msg_preview_unknown", name))
		end
	end)

	-- /valour_list_frames [filter] : lists the game frames.
	--   Examples: /valour_list_frames            (all, written to the log)
	--              /valour_list_frames geheim     (only those containing "geheim")
	-- Frames marked * have no inventory item: probably unused
	-- or impossible to get. Try them with /valour_preview <name>.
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

			-- print() writes directly to the game's log (console_logs).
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

-- /valour_reset : resets ALL progress (values + unlocked tiers).
-- Only in test mode, so the command is not exposed to players.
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

		-- "Valorous Welcome" stays given.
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

-- /valour_debug_kills : turns the kills diagnostic on / off (console_logs log).
-- Onslaught achievements test: /valour_map_win <mission> <ons|onsplus|onssquared|dutch>
-- marks a mission as won (e.g. /valour_map_win military onsplus).
-- Without arguments: list of missions. "/valour_map_win reset" clears everything.
-- "/valour_map_win all <variant>" marks every mission of the acts as won.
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

		-- "/valour_map_win all <variant>": every mission of the series
		-- (not the extra ones like Skittergate), to test Unbroken quickly.
		if level == "all" then
			if not VARIANT_RANK[variant or "ons"] then
				mod:echo("Usage : /valour_map_win all <ons|onsplus|onssquared|dutch>")
				return
			end

			local count = 0

			for _, series in ipairs(SERIES) do
				for _, map in ipairs(series.source.maps or {}) do
					record_map_win(map, variant or "ons")
					count = count + 1
				end
			end

			mod:echo("%d missions : %s gagnées.", count, variant or "ons")
			return
		end

		-- Known missions: those of the acts + the extra ones (Skittergate).
		local names, known = {}, false

		for _, series in ipairs(SERIES) do
			local maps = series.source.maps or series.source.extra_maps or {}

			for _, map in ipairs(maps) do
				names[#names + 1] = map
				known = known or map == level
			end
		end

		if not known or not VARIANT_RANK[variant or "ons"] then
			mod:echo("Usage : /valour_map_win <mission> <ons|onsplus|onssquared|dutch>")
			mod:echo("Missions : %s", table.concat(names, ", "))
			return
		end

		record_map_win(level, variant or "ons")
		mod:echo("%s : %s gagnée.", level_display_name(level), variant or "ons")
	end)
end

-- /valour_list_maps : writes every campaign mission of the game in the log
-- (internal name, act, display name, DLC), to build mission lists.
if CONFIG.debug_commands then
	mod:command("valour_list_maps", "List every campaign mission in the log", function()
		local count = 0

		for act, levels in pairs(rawget(_G, "GameActs") or {}) do
			for _, level in ipairs(levels) do
				local settings = LevelSettings[level] or {}

				print(string.format("[frames_of_valour][maps] act=%s level=%s name=%s dlc=%s game_mode=%s mechanism=%s",
					tostring(act), tostring(level), tostring(level_display_name(level)), tostring(settings.dlc_name),
					tostring(settings.game_mode), tostring(settings.mechanism)))
				count = count + 1
			end
		end

		mod:echo("%d missions écrites dans le journal.", count)
	end)
end

-- Used to check the internal names of lords for "Lord Slayer".
if CONFIG.debug_commands then
	mod:command("valour_debug_kills", mod:localize("debug_kills_command_description"), function()
		debug_kills = not debug_kills
		mod:set("debug_kills", debug_kills)
		mod:echo("%s", mod:localize(debug_kills and "msg_debug_kills_on" or "msg_debug_kills_off"))
	end)
end

-- =====================================================================
-- 8. Enable / disable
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
