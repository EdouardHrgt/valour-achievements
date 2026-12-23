-- Mod description for VMF: displayed name, F4 menu options, textures.
-- The frame is chosen only in the hero's inventory (Cosmetics >
-- Portraits): the F4 menu only keeps the mod's language and the level option.
local mod = get_mod("frames_of_valour")
local config = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_defs")

-- Custom textures: the game crashes if it displays a texture it cannot
-- find in any of its atlases. So we declare them to VMF as textures
-- "outside the atlas" (one image = one material). Only if use_custom_textures = true.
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
