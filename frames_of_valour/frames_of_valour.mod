return {
	run = function()
		fassert(rawget(_G, "new_mod"), "`Frames of Valour` mod must be lower than Vermintide Mod Framework in your launcher's load order.")

		new_mod("frames_of_valour", {
			mod_script       = "scripts/mods/frames_of_valour/frames_of_valour",
			mod_data         = "scripts/mods/frames_of_valour/frames_of_valour_data",
			mod_localization = "scripts/mods/frames_of_valour/frames_of_valour_localization",
		})
	end,
	packages = {
		"resource_packages/frames_of_valour/frames_of_valour",
	},
}
