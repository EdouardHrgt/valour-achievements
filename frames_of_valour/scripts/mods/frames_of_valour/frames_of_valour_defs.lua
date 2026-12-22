--[[
	Lit la config et la prépare pour le reste du mod (ne pas modifier).

	Pour chaque série :
	  series.key      : clé de la statistique suivie ("playtime", "run_time", "potions", "welcome", "meta", "stat:headshots", "kills:elites")
	  series.tier_ids : ids des paliers, dans l'ordre ("skulls_t01", "skulls_t02", ...)
	Et une liste plate defs.tiers où chaque palier a :
	  id, series (la série), index, target (seuil réel, en secondes pour le temps de jeu),
	  display_target (seuil affiché), name/desc (en + fr), frame (apparence du cadre)
]]
local mod = get_mod("frames_of_valour")
local config = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_config")

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
	"XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX" }

-- 12345 -> "12 345" (fr) ou "12,345" (en)
local function format_number(n, separator)
	if n ~= math.floor(n) then
		-- Seuil de test fractionnaire (ex : 0.33 h) : 2 décimales.
		local decimal = separator == "," and "." or ","
		return (string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", ""):gsub("%.", decimal))
	end

	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1" .. separator):reverse()
	return (formatted:gsub("^" .. separator, ""))
end

local scale = config.debug_target_scale or 1

-- Séparateur des milliers selon la langue (12,345 / 12 345).
local THOUSANDS = { en = ",", fr = " ", ru = " ", zh = "," }

-- { en = "...", fr = "..." } avec un suffixe ajouté à chaque langue.
local function per_language(texts, fn)
	local out = {}

	for lang, text in pairs(texts) do
		out[lang] = fn(lang, text)
	end

	return out
end
local tiers = {}

-- Succès Onslaught : catégorie à part dans le livre, ajoutés à la liste des séries.
for _, series in ipairs(config.onslaught_series or {}) do
	series.book_category = "onslaught"
	table.insert(config.series, series)
end

-- Libellé de chaque difficulté Onslaught (identique dans toutes les langues).
local VARIANT_LABEL = { ons = "C3 Onslaught", onsplus = "C3 Onslaught+", onssquared = "C3 Onslaught²" }

-- Une victoire en difficulté plus haute compte aussi pour les plus basses :
-- les descriptions le disent (« ... en C3 Onslaught ou plus »). Ons² est le maximum.
local OR_HIGHER = { en = " or higher", fr = " ou plus", ru = " или выше", zh = " 或更高" }

local function variant_text(variant, lang)
	local label = VARIANT_LABEL[variant] or tostring(variant)

	if variant ~= "onssquared" then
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
		series.key = "kills:" .. series.id -- kills de types d'ennemis précis
	elseif source.run_time then
		series.key = "run_time" -- durée de la mission en cours
	elseif source.potions then
		series.key = "potions" -- potions de vitesse, force et concentration bues
	elseif source.welcome then
		series.key = "welcome" -- offert dès l'installation
	elseif source.meta then
		series.key = "meta" -- succès final : tous les autres paliers
	elseif source.maps then
		series.key = "maps" -- toutes ces missions gagnées dans une difficulté Onslaught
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
			target = #source.maps -- toutes les cartes de la série
			display_target = target
		elseif test and source.playtime then
			target = test * 60 -- minutes -> secondes
			display_target = test / 60 -- affiché en heures (ex : 0.33)
		elseif test and source.run_time then
			target = test * 60
			display_target = test
		elseif test then
			target = test
			display_target = test
		elseif source.playtime then
			target = display_target * 3600 -- heures -> secondes (pas d'échelle de test)
		elseif source.run_time then
			target = display_target * 60 -- minutes -> secondes (pas d'échelle de test)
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
			-- Palier = une difficulté : "Acte I — C3 Onslaught+".
			name_fn = function(_, text)
				if single then
					return text -- un seul palier : toutes difficultés Onslaught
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
				-- Taille / position d'affichage de TA texture (sinon 126 x 138 standard).
				size = tier_config.size,
				offset = tier_config.offset,
				layers = tier_config.layers,
				layer_colors = tier_config.layer_colors,
				-- Couches ajoutées (ex : gemmes) : ce sont tes propres images,
				-- donc seulement si use_custom_textures = true.
				extra_layers = config.use_custom_textures and tier_config.extra_layers or nil,
			},
		}

		series.tier_ids[index] = id
	end
end

-- Succès final : son seuil = nombre de paliers de toutes les autres séries.
do
	-- Hall of Valour : tous les paliers hors Onslaught.
	-- Unbroken (meta = "onslaught") : tous les paliers des séries Onslaught.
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
			-- Missions à gagner en plus (Unbroken : Skittergate), 1 point chacune.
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

-- Liste de toutes tes images utilisées (à déclarer à VMF dans _data).
local texture_names, seen = {}, {}
local function add_texture(name)
	if name and not seen[name] then
		seen[name] = true
		texture_names[#texture_names + 1] = name
	end
end

for _, tier in ipairs(tiers) do
	add_texture(tier.frame.texture)

	-- Icône d'inventaire : même dessin, réduit avec une marge (sinon il paraît énorme).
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
