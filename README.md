# Valour Achievements

A Vermintide 2 mod (Modded Realm) that adds **21 new campaign achievements with 63 tiers**. Each tier unlocks an exclusive **portrait frame**.

Progress counts in campaign missions (deeds and events included) and in ranked Weaves (kills, time played, potions... but no win record or map achievement). Versus, Chaos Wastes and Quick Play Weaves are not covered.

## Features

- Two new tabs in Okri's Challenges, **Valour Achievements** and **Onslaught Vanquisher**, with progress bars and rewards to claim.
- The book's **Summary** page becomes a **Stats** page: melee and ranged kills, elites, specials, monsters, deaths, and wins, losses and win rate in Cataclysm 3, Cataclysm and Legend.
- Claimed frames appear in **Hero > Cosmetics > Portrait frames** and can be equipped like official frames (one frame per career).
- Your frame is shown on the HUD, in the Tab player list, in the lobby and on end-of-mission scoreboards (Weaves included). Players who also run the mod see it too.
- `/valour` in chat prints a progress summary.
- Nothing is sent to Fatshark's servers: progress is stored locally.

## Valour Achievements

| Achievement | Goal | Tiers |
|---|---|---|
| Valorous Welcome | Install the mod | 1 |
| Veteran of the Modded Realm | Hours in missions (Keep excluded) | 1 / 5 / 25 / 50 / 100 h |
| Sigmar's Hand | Kills (any weapon) | 5k to 250k (10 tiers) |
| Skull Collector | Headshots | 5k / 15k / 50k |
| Sharpshooter | Ranged kills | 5k / 10k / 15k / 25k |
| Elite Breaker | Elite kills | 2k / 10k / 25k |
| Special Hunter | Special kills | 500 / 2.5k / 5k |
| Monster Slayer | Monster killing blows | 5 / 25 / 50 |
| Warrior's Bane | Chaos Warrior kills | 50 / 100 / 250 |
| Shieldbreaker | Rotshield kills | 15 / 30 / 50 |
| Vermin Sweeper | Stormvermin kills (shielded included) | 100 / 250 / 500 |
| Frenzy Breaker | Savage and Plague Monk kills | 100 / 250 / 500 |
| Lord Slayer | Lords defeated with your team | 10 |
| Happy Hour | Strength, Speed or Concentration potions drunk | 15 / 35 / 75 |
| Touch Some Grass | Win a mission lasting over 60 minutes | 1 |
| Hall of Valour | Complete every other tier | 1 |

## Onslaught Vanquisher

Requires [Beastmen Loader](https://steamcommunity.com/sharedfiles/filedetails/?id=2170475262) and an Onslaught mod. Tiers: **C3DWONS** (Cataclysm 3 + Deathwish + Onslaught), **C3DWONS+** (with Onslaught+) and **C3DWDUTCH** (with Dutch Spice). A win also counts for the lower tiers; an Onslaught² win counts for C3DWONS+.

| Achievement | Goal | Tiers |
|---|---|---|
| Act I / Act II / Act III | Win the 4 missions of the act | C3DWONS / C3DWONS+ / C3DWDUTCH |
| Tryhard (DLC) | Win the 21 DLC and event missions (Fortunes of War excluded) | C3DWONS / C3DWONS+ / C3DWDUTCH |
| Tide-breaker | Every other Onslaught Vanquisher tier + Skittergate in C3DWONS or higher | 1 |

A win counts only after a real mission end (not `/win`), at least 9 minutes of mission and 1,000 enemies killed by the team. The difficulty is read from the OnslaughtPlus lobby key and from Beastmen Loader, so guests who join mid-mission get it too (they only count what they played; a crash and rejoin keeps the earlier part).

## Project layout

```
frames_of_valour/
├─ frames_of_valour.mod              entry point loaded by the game
├─ itemV2.cfg, item_preview.jpg      Steam Workshop data
├─ materials/, resource_packages/    resources compiled by VMB
├─ textures/frames_of_valour/        frame images (*_source.png) and icons
└─ scripts/mods/frames_of_valour/
   ├─ frames_of_valour_config.lua    achievements, tiers, frames, test options
   ├─ frames_of_valour_defs.lua      turns the config into tiers
   ├─ frames_of_valour.lua           game logic (hooks, counting, UI, network)
   ├─ frames_of_valour_data.lua      VMF mod data (F4 option)
   └─ frames_of_valour_localization.lua   English / French / Russian / Chinese texts
```

## Build

Requires the [Vermintide Mod Builder](https://github.com/Vermintide-Mod-Framework/Vermintide-Mod-Builder) and the Vermintide Mod Framework.

```
vmb build frames_of_valour
```

Before publishing, set `debug_unlock_all`, `debug_test_targets`, `debug_log_portraits` and `debug_commands` to `false`, `debug_target_scale` to `1` and empty `test_frames` in `frames_of_valour_config.lua`.
