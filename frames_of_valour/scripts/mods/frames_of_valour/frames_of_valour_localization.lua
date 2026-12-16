-- Textes du mod (anglais + français). VMF choisit la langue du jeu, et
-- retombe sur l'anglais si une traduction manque.
local mod = get_mod("frames_of_valour")
local config = mod:dofile("scripts/mods/frames_of_valour/frames_of_valour_defs")

local localization = {
	mod_description = {
		en = "12 new achievements (36 tiers), each tier unlocks an exclusive portrait frame. See the Valour Achievements tab of the Achievements book, or type /valour in chat.",
		fr = "12 nouveaux succès (36 paliers), chaque palier débloque un cadre de portrait exclusif. Voir l'onglet Valour Achievements du livre des succès, ou tapez /valour dans le chat.",
	},
	hide_level = {
		en = "Hide player level on portraits (recommended)",
		fr = "Masquer le niveau des joueurs sur les portraits (recommandé)",
	},
	hide_level_description = {
		en = "Removes the level number shown at the bottom of every portrait in the HUD and the Tab player list, so it does not cover the frames.",
		fr = "Retire le chiffre de niveau affiché en bas des portraits du HUD et de la liste des joueurs (Tab), pour qu'il ne cache pas les cadres.",
	},
	frame_none = {
		en = "None (game frame)",
		fr = "Aucun (cadre du jeu)",
	},
	command_description = {
		en = "Show Valour Achievements and your progress.",
		fr = "Affiche les succès Valour et leur progression.",
	},
	msg_unlocked = {
		en = "Achievement unlocked: %s! Claim your new portrait frame in the Achievements book (Okri's Challenges > Valour Achievements).",
		fr = "Succès débloqué : %s ! Réclamez votre nouveau cadre dans le livre des succès (Défis d'Okri > Valour Achievements).",
	},
	msg_locked = {
		en = "This frame is still locked: %s",
		fr = "Ce cadre n'est pas encore débloqué : %s",
	},
	msg_header = {
		en = "Valour Achievements:",
		fr = "Valour Achievements - succès :",
	},
	msg_this_mission = {
		en = "this mission",
		fr = "cette mission",
	},
	msg_series_line = {
		en = "%s - tier %d/%d - %s",
		fr = "%s - palier %d/%d - %s",
	},
	msg_series_next = {
		en = "next: %s (%s)",
		fr = "prochain : %s (%s)",
	},
	msg_series_done = {
		en = "complete!",
		fr = "terminée !",
	},
	msg_debug_scale = {
		en = "TEST MODE: targets multiplied by %s (debug_target_scale).",
		fr = "MODE TEST : seuils multipliés par %s (debug_target_scale).",
	},
	list_command_description = {
		en = "List the game's portrait frames (optional filter). * = no inventory item, probably unused.",
		fr = "Liste les cadres de portrait du jeu (filtre facultatif). * = aucun objet d'inventaire, probablement inutilisé.",
	},
	msg_list_frames = {
		en = "%d frames found, %d marked * (no inventory item). Try one with /valour_preview <name>.",
		fr = "%d cadres trouvés, dont %d marqués * (aucun objet d'inventaire). Essaie-en un avec /valour_preview <nom>.",
	},
	msg_list_frames_log = {
		en = "Too many to show here: the full list is in the console log (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs). Add a filter, e.g. /valour_list_frames event",
		fr = "Trop nombreux pour le chat : la liste complète est dans le journal (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs). Ajoute un filtre, ex. /valour_list_frames event",
	},
	debug_kills_command_description = {
		en = "Toggle the kill diagnostic: every enemy type killed is written to the console log.",
		fr = "Active / désactive le diagnostic des kills : chaque type d'ennemi tué est écrit dans le journal.",
	},
	msg_debug_kills_on = {
		en = "Kill diagnostic ON: enemy types are written to the console log (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs).",
		fr = "Diagnostic des kills ACTIVÉ : les types d'ennemis sont écrits dans le journal (%%AppData%%\\Fatshark\\Vermintide 2\\console_logs).",
	},
	msg_debug_kills_off = {
		en = "Kill diagnostic OFF.",
		fr = "Diagnostic des kills DÉSACTIVÉ.",
	},
	msg_debug_kill = {
		en = "[diagnostic] big enemy killed: %s (by %s)",
		fr = "[diagnostic] gros ennemi tué : %s (par %s)",
	},
	preview_command_description = {
		en = "Preview any portrait frame on yourself. No argument = back to normal.",
		fr = "Affiche n'importe quel cadre sur ton portrait. Sans argument = retour à la normale.",
	},
	msg_preview_on = {
		en = "Preview: %s (type /valour_preview to stop).",
		fr = "Aperçu : %s (tape /valour_preview pour arrêter).",
	},
	msg_preview_off = {
		en = "Preview stopped.",
		fr = "Aperçu arrêté.",
	},
	msg_preview_unknown = {
		en = "Unknown frame: %s",
		fr = "Cadre inconnu : %s",
	},
	book_category = {
		en = "Valour Achievements",
		fr = "Valour Achievements",
	},
	book_group_personal = {
		en = "Personal",
		fr = "Personnels",
	},
	book_group_valour = {
		en = "Valour",
		fr = "Vaillance",
	},
	book_group_team_run = {
		en = "Team (one mission)",
		fr = "Équipe (une mission)",
	},
	msg_debug_test = {
		en = "TEST MODE: lowered thresholds (debug_test_targets = true). /valour_reset confirm resets all progress.",
		fr = "MODE TEST : seuils réduits (debug_test_targets = true). /valour_reset confirm remet toute la progression à zéro.",
	},
	reset_command_description = {
		en = "TEST: reset all Valour Achievements progress (type /valour_reset confirm).",
		fr = "TEST : remet toute la progression Valour Achievements à zéro (taper /valour_reset confirm).",
	},
	msg_reset_confirm = {
		en = "This erases ALL Valour Achievements progress. Type /valour_reset confirm to do it.",
		fr = "Ceci efface TOUTE la progression Valour Achievements. Tape /valour_reset confirm pour le faire.",
	},
	msg_reset_done = {
		en = "Valour Achievements progress reset (Valorous Welcome kept).",
		fr = "Progression Valour Achievements remise à zéro (Accueil valeureux conservé).",
	},
	msg_debug = {
		en = "DEBUG MODE: all frames unlocked (debug_unlock_all = true).",
		fr = "MODE DEBUG : tous les cadres sont débloqués (debug_unlock_all = true).",
	},
}

-- Les noms et descriptions des succès viennent directement du fichier de config.
for _, tier in ipairs(config.tiers) do
	localization["ach_name_" .. tier.id] = tier.name

	localization["ach_desc_" .. tier.id] = tier.desc
end

for _, series in ipairs(config.series) do
	localization["series_name_" .. series.id] = series.name
end

return localization
