-- Description du mod pour VMF : nom affiché, options du menu F4, textures.
-- Le choix du cadre se fait uniquement dans l'inventaire du héros (Cosmétiques >
-- Portraits) : le menu F4 ne garde que la langue du mod et l'option du niveau.
local mod = get_mod("frames_of_valour")
local config = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_defs")

-- Textures personnalisées : le jeu plante s'il affiche une texture qu'il ne
-- trouve dans aucun de ses atlas. On les déclare donc à VMF comme textures
-- "hors atlas" (une image = un matériau). Seulement si use_custom_textures = true.
local custom_textures = config.custom_texture_names

return {
	name = "Valour Achievements",
	description = mod:localize("mod_description"),
	is_togglable = true,
	custom_gui_textures = {
		textures = custom_textures,
	},
	options = {
		widgets = {
			{
				setting_id = "language",
				type = "dropdown",
				default_value = "en",
				options = {
					{ text = "language_en", value = "en" },
					{ text = "language_fr", value = "fr" },
					{ text = "language_ru", value = "ru" },
					{ text = "language_zh", value = "zh" },
					{ text = "language_auto", value = "auto" },
				},
			},
			{
				setting_id = "hide_level",
				type = "checkbox",
				default_value = true,
			},
		},
	},
}
