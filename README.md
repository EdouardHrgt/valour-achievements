# Valour Achievements

A Vermintide 2 mod (Modded Realm) that adds **12 new achievements with 36 tiers**. Each tier unlocks an exclusive **portrait frame**.

## Features

- New **Valour Achievements** tab in Okri's Challenges, with progress bars and rewards to claim.
- Claimed frames appear in **Hero > Cosmetics > Portrait frames** and can be equipped like official frames (one frame per career).
- Your frame is shown on the HUD, in the Tab player list, in the lobby and on end-of-mission scoreboards (Weaves included). Players who also run the mod see it too.
- `/valour` in chat prints a progress summary.
- Nothing is sent to Fatshark's servers: progress is stored locally.

## Achievements

| Achievement | Goal | Tiers |
|---|---|---|
| Valorous Welcome | Install the mod | 1 |
| Veteran of the Modded Realm | Hours in missions (Keep excluded) | 1 / 5 / 25 / 50 / 100 h |
| Sigmar's Hand | Melee kills | 5k to 500k (10 tiers) |
| Skull Collector | Headshots | 5k / 15k / 50k |
| Sharpshooter | Ranged kills | 5k / 10k |
| Elite Breakers | Elite kills | 2k / 10k / 25k |
| Special Hunters | Special kills | 500 / 2.5k / 5k |
| Monster Slayers | Monster killing blows | 5 / 25 / 50 |
| Lord Slayer | Lords defeated with your team | 10 |
| Guardian Angel | Health restored to allies | 1k / 5k / 10k |
| Touch Some Grass | Win a mission lasting over 60 minutes | 1 |
| Hall of Valour | Complete every other tier | 1 |

## Project layout

```
frames_of_valour/
├─ frames_of_valour.mod              entry point loaded by the game
├─ itemV2.cfg, item_preview.png      Steam Workshop data
├─ materials/, resource_packages/    resources compiled by VMB
├─ textures/frames_of_valour/        frame images (*_source.png) and icons
└─ scripts/mods/frames_of_valour/
   ├─ frames_of_valour_config.lua    achievements, tiers, frames, test options
   ├─ frames_of_valour_defs.lua      turns the config into tiers
   ├─ frames_of_valour.lua           game logic (hooks, counting, UI, network)
   ├─ frames_of_valour_data.lua      VMF mod data (F4 option)
   └─ frames_of_valour_localization.lua   English / French texts
```

## Build

Requires the [Vermintide Mod Builder](https://github.com/Vermintide-Mod-Framework/Vermintide-Mod-Builder) and the Vermintide Mod Framework.

```
vmb build frames_of_valour
```

Before publishing, set `debug_unlock_all`, `debug_test_targets` and `debug_log_portraits` to `false` in `frames_of_valour_config.lua`.
