--[[
	Reads the config and prepares it for the rest of the mod (do not edit).

	For each series:
	  series.key      : key of the tracked statistic ("playtime", "run_time", "potions", "welcome", "meta", "maps", "stat:headshots", "kills:elites")
	  series.tier_ids : tier ids, in order ("skulls_t01", "skulls_t02", ...)
	And a flat list defs.tiers where each tier has:
	  id, series (the series), index, target (real threshold, in seconds for playtime),
	  display_target (displayed threshold), name/desc (en + fr), frame (frame appearance)
]]
local mod = get_mod("frames_of_valour")
local config = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_config")

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
	"XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX" }

-- 12345 -> "12 345" (fr) or "12,345" (en)
local function format_number(n, separator)
	if n ~= math.floor(n) then
		-- Fractional test threshold (e.g. 0.33 h): 2 decimals.
		local decimal = separator == "," and "." or ","
		return (string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", ""):gsub("%.", decimal))
	end

	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1" .. separator):reverse()
	return (formatted:gsub("^" .. separator, ""))
end

local scale = config.debug_target_scale or 1

-- Thousands separator by language (12,345 / 12 345).
local THOUSANDS = { en = ",", fr = " ", ru = " ", zh = "," }

-- { en = "...", fr = "..." } with a suffix added to each language.
local function per_language(texts, fn)
	local out = {}

	for lang, text in pairs(texts) do
		out[lang] = fn(lang, text)
	end

	return out
end
local tiers = {}

-- Onslaught achievements: separate category in the book, added to the series list.
for _, series in ipairs(config.onslaught_series or {}) do
	series.book_category = "onslaught"
	table.insert(config.series, series)
end

-- Label of each Onslaught difficulty (same in every language).
local VARIANT_LABEL = { ons = "C3DWONS", onsplus = "C3DWONS+", onssquared = "C3DWONS²", dutch = "C3DWDUTCH" }

-- A win in a higher difficulty also counts for the lower ones:
-- the descriptions say so ("... in C3DWONS or higher"). Dutch Spice is the maximum.
local OR_HIGHER = { en = " or higher", fr = " ou plus", ru = " или выше", zh = " 或更高" }

local function variant_text(variant, lang)
	local label = VARIANT_LABEL[variant] or tostring(variant)

	if variant ~= "dutch" then
		label = label .. (OR_HIGHER[lang] or OR_HIGHER.en)
	end

	return label
end

for _, series in ipairs(config.series) do
	local source = series.source

	if source.playtime then
		series.key = "playtime"
	elseif source.stat then
		series.key = "stat:" .. source.stat
	elseif source.kills then
		series.key = "kills:" .. source.kills
	elseif source.breeds then
		series.key = "kills:" .. series.id -- kills of specific enemy types
	elseif source.run_time then
		series.key = "run_time" -- duration of the current mission
	elseif source.potions then
		series.key = "potions" -- speed, strength and concentration potions drunk
	elseif source.welcome then
		series.key = "welcome" -- given on install
	elseif source.meta then
		series.key = "meta" -- final achievement: all other tiers
	elseif source.maps then
		series.key = "maps" -- all these missions won in an Onslaught difficulty
	else
		error("Frames of Valour : série '" .. tostring(series.id) .. "' sans source valide")
	end

	series.tier_ids = {}
	local single = #series.tiers == 1

	for index, tier_config in ipairs(series.tiers) do
		local id = string.format("%s_t%02d", series.id, index)
		local display_target = tier_config.target
		local target
		local test = config.debug_test_targets and config.test_targets
			and config.test_targets[series.id] and config.test_targets[series.id][index]

		if source.maps then
			target = #source.maps -- all the maps of the series
			display_target = target
		elseif test and source.playtime then
			target = test * 60 -- minutes -> seconds
			display_target = test / 60 -- shown in hours (e.g. 0.33)
		elseif test and source.run_time then
			target = test * 60
			display_target = test
		elseif test then
			target = test
			display_target = test
		elseif source.playtime then
			target = display_target * 3600 -- hours -> seconds (no test scaling)
		elseif source.run_time then
			target = display_target * 60 -- minutes -> seconds (no test scaling)
		elseif display_target == 0 then
			target = 0
		else
			display_target = math.max(1, math.floor(display_target * scale + 0.5))
			target = display_target
		end

		local suffix = single and "" or (" " .. (ROMAN[index] or tostring(index)))
		local variant = tier_config.variant
		local name_fn = function(_, text)
			return text .. suffix
		end
		local desc_fn = function(lang, text)
			return string.format(text, format_number(display_target, THOUSANDS[lang] or ","))
		end

		if source.maps then
			-- Tier = one difficulty: "Act I — C3 Onslaught+".
			name_fn = function(_, text)
				if single then
					return text -- single tier: all Onslaught difficulties
				end
				return text .. " — " .. (VARIANT_LABEL[variant] or tostring(variant))
			end
			desc_fn = function(lang, text)
				return string.format(text, variant_text(variant, lang))
			end
		end

		tiers[#tiers + 1] = {
			id = id,
			series = series,
			index = index,
			target = target,
			display_target = display_target,
			variant = variant,
			name = per_language(series.name, name_fn),
			desc = per_language(series.desc, desc_fn),
			frame = {
				frame = tier_config.frame,
				texture = config.use_custom_textures and tier_config.texture or nil,
				color = tier_config.color,
				-- Display size / position of YOUR texture (otherwise standard 126 x 138).
				size = tier_config.size,
				offset = tier_config.offset,
				-- Level text moved up (+) or down (-) to fall in the frame's plaque.
				level_offset = tier_config.level_offset,
				layers = tier_config.layers,
				layer_colors = tier_config.layer_colors,
				-- Added layers (e.g. gems): these are your own images,
				-- so only if use_custom_textures = true.
				extra_layers = config.use_custom_textures and tier_config.extra_layers or nil,
			},
		}

		series.tier_ids[index] = id
	end
end

-- Final achievement: its threshold = number of tiers of all the other series.
do
	-- Hall of Valour: all tiers except Onslaught.
	-- Unbroken (meta = "onslaught"): all tiers of the Onslaught series.
	local others = { main = 0, onslaught = 0 }

	for _, tier in ipairs(tiers) do
		if not tier.series.source.meta then
			local group = tier.series.source.maps and "onslaught" or "main"

			others[group] = others[group] + 1
		end
	end

	for _, tier in ipairs(tiers) do
		local meta = tier.series.source.meta

		if meta then
			local count = others[meta == "onslaught" and "onslaught" or "main"]
			-- Extra missions to win (Unbroken: Skittergate), 1 point each.
			local extra = tier.series.source.extra_maps and #tier.series.source.extra_maps or 0

			tier.target = count + extra
			tier.display_target = count + extra
			tier.desc = per_language(tier.series.desc, function(_, text)
				return string.format(text, count)
			end)
		end
	end
end

config.tiers = tiers

-- List of all your images in use (to declare to VMF in _data).
local texture_names, seen = {}, {}
local function add_texture(name)
	if name and not seen[name] then
		seen[name] = true
		texture_names[#texture_names + 1] = name
	end
end

for _, tier in ipairs(tiers) do
	add_texture(tier.frame.texture)

	-- Inventory icon: same drawing, shrunk with a margin (otherwise it looks huge).
	if tier.frame.texture then
		add_texture(tier.frame.texture .. "_icon")
	end

	for _, extra in ipairs(tier.frame.extra_layers or {}) do
		add_texture(extra.texture)
	end
end

if config.use_custom_textures then
	for _, test in ipairs(config.test_frames or {}) do
		add_texture(test.texture)
	end
end

config.custom_texture_names = texture_names

return config
