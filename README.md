# Godot prototype

M1 through M4 of 『森のほとり、灯りの家』. The initial map is an 80 x 80 tile area. The player gives destinations and work orders; the settler moves and harvests automatically. The prototype includes resource harvesting, plank crafting, building placement, a day/night clock, simple needs, and a base/field mini window. Numeric resource, recipe, building, and simulation definitions live in JSON under `data`.

## Run (PowerShell, from the repository root)

    Set-Location .
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --path .

## Tests

    Set-Location .
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_navigation.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_resource_harvest.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_crafting_placement.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_life_simulation.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_stage1_regressions.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_work_orders.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_spec_data.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_save_system.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_title_screen.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_world_save.gd

Construction follows spec appendix Q: placing a recipe stands a blueprint
ghost (even when materials are short), the resident carries materials in
(5 per trip) and builds over time (furniture 30 / small building 60 game
minutes), and the object only functions once complete. Reserved tiles
(footprint plus work tile) reject overlaps with a one-line reason, and
cancelling a blueprint (click it, then Esc) refunds carried materials in
full (`data/construction.json`, `scripts/construction/construction_system.gd`,
`tests/test_construction_ghosts.gd`). The instruction panel's 工事 list shows
blueprints in work order with their state; 先に作る marks one to build first
(saved with the ghost), 取消 cancels it, and clicking a finished object offers
移動 for furniture (grass bed / storage box / bed, carried over 5 game
minutes, no materials) and 撤去 with a two-step confirmation refunding half
the materials rounded up. The occupied hut cannot be demolished
(`tests/test_construction_expansion.gd`).

## Specification data (spec v1.11)

The detailed specification lives in `docs/森のほとり、灯りの家_詳細仕様書_v1.11.md`.
Numbers decided in its appendices F-K are also stored as data definitions under `data/`,
ahead of the milestones that will use them (loading them does not change M1-M4 gameplay):

- `data/tools.json` — 15 tools: materials, shared-inventory rules, speed multipliers (Appendix F)
- `data/buildings_furniture.json` — building/furniture materials from the master table (Appendix I/E)
- `data/crops.json` — 6 crops: seasons, growth days, yields (Appendix J)
- `data/merchant_rita.json` — peddler Rita's buy/sell price tables (Appendix K)
- `data/immigrants.json` — 8 immigrants: request amounts and migration conditions (Appendix H)
- `data/areas.json` — area discovery and one-way travel times (Appendix G)

`scripts/data/spec_data.gd` loads these files, and `tests/test_spec_data.gd` checks them
against the master table and the existing `data/recipes.json`.

## Save format (spec v1.13, appendix M)

Stage 1 of the migration to the full version starts with saves:
`data/save_format.json` and `scripts/save/save_system.gd` (checked by
`tests/test_save_system.gd`) define the autosave slot + 3 manual slots,
versioned JSON (`schema_version`), atomic write via a temporary file keeping
one `.bak` generation, corrupt or unmigratable data reported and left in
place with backup restore, and global settings stored separately from saves.
The title screen and slot picker (`scripts/ui/title_screen.gd`, checked by
`tests/test_title_screen.gd`) now sit in front of the game: つづきから loads
the newest save, はじめから starts a new game and writes the autosave,
ロード picks a slot, 設定 edits the separate settings, and the HUD セーブ
button saves manually. The full world state is now saved and restored
(every `world_keys` entry in `data/save_format.json`: clock, weather,
residents, buildings, furniture, construction, inventory, reserve
settings, work orders, unlocks, areas, immigrants, crops, money, Rita,
travelers, records; sections whose systems arrive in later stages ride
along unchanged), the autosave fires every morning at 6:00 and on
important events with a small 保存中… indicator, and corrupt or
newer-format slots are shown in the picker without being deleted, with
前の保存に戻す restoring the `.bak` generation
(`tests/test_world_save.gd`). The current specification is
`docs/森のほとり、灯りの家_詳細仕様書_v1.22.md`.

HUD panels （指示／時計／小窓／通知） toggle from the top row or keys
1-4 / Tab, with a notification list (max 5 shown / 20 kept, same text
once per day, important ones kept) and 1280x720 integer-scaled stretch
(spec v1.15 appendix N, `data/ui.json`, `tests/test_hud_visibility.gd`).
Tutorial goals and help (spec v1.16 appendix O, `data/tutorial.json`,
`scripts/ui/goal_tracker.gd`, `tests/test_tutorial_goals.gd`): six early
goals （焚き火→草の寝床→屋根修理→貯蔵箱→かまど→空き家） shown one at a
time on a goal card with material counts, judged from the world state so
building ahead counts as done, a guiding bubble at most once per goal
per day, and a help panel (？ button / H key) that does not stop time.

## Art assets (user-generated)

Character, tree, and hut sprites under `assets/` were generated by the project
owner and processed (white background removed, trimmed, sheet-aligned) before
being committed:

- `assets/characters/gard.png` — protagonist Gard, 4 directions x 4 frames (48x64 cells)
- `assets/characters/mira.png` — craftsman Mira, same layout (in game since appendix S)
- `assets/trees/tree_broadleaf.png` / `tree_pine.png` / `tree_dead.png`
- `assets/buildings/hut_broken.png` / `hut_repaired.png` — hunter hut before/after roof repair

Ground, river, campfire, day/night tinting, and UI remain procedural drawing.

Work-order kinds (spec v1.17 appendix P, `data/orders.json`,
`tests/test_order_kinds.gd`): harvest orders are normal (collect N
more), target-count (collect until the inventory holds N, judged from
the inventory), or urgent (jumps to the front); priority is
urgent > normal > target, a met target is not queued, and exhausted /
no-route orders report by bubble and notification. Range-drag orders
(drag over same-material spots to queue them as one order, Esc or
right-click cancels) and the shortage notification's per-material
"採取指示を出す" button (queues a target order for the deficit plus
stock, only when pressed) are implemented too (P.4.2,
`tests/test_range_and_shortage.gd`).

Resident autonomy (spec v1.22 appendix R.5 step 1, `data/autonomy.json`,
`scripts/simulation/autonomy_system.gd`, `tests/test_autonomy.gd`): the
resident walks to their bed / food place / campfire before recovering
(sleep quality by bed, meal +35 on arrival, warming until body
temperature 70), interrupted harvest orders and construction keep
their progress and resume, idle time auto-crafts torches up to a stock
of 3 and planks only for a waiting ghost's deficit (reserved materials
are never used; the global on/off switch is a global setting), no new
non-urgent work starts after 18:00, and the current life action is
saved and resumed on load.

Autonomy expansion (spec v1.23 appendix R.5 step 2,
`tests/test_autonomy_expansion.gd`): idle time becomes leisure chosen
from the furniture present (gather at the campfire, nap on a bed when
tired, boil water at the stove, tidy the storage box, or a walk),
30-60 game minutes each after walking there, with speech bubbles at
most once a minute; the instruction panel gains reserve (locked
material) settings for wood / branch / grass (0-99, saved per slot,
never used by auto-craft) and a per-resident auto-craft switch beside
the global one. Conversation bubbles (within 3 tiles, at most once
per 120 game minutes) are implemented and will show once a second
resident arrives in stage 3.

First immigrant Mira (spec v1.24 appendix S.5 step 1, `data/mira.json`,
`scripts/simulation/mira_system.gd`, `scripts/actors/mira.gd`,
`tests/test_mira_scenario.gd`): she appears at the beast-trail entrance
(tile 39,75) at 9:00 the morning after the stove is finished or on
spring day 5, whichever comes first, with a one-time notification and a
marker in the main view and mini window. Clicking her opens the
candidate panel (name / job / specialty / state / next step); 会いに行く
and 渡す are ordinary queued orders Gard walks to (evening orders carry
to the next morning), the request is wood x3 + old nails x3 shown
excluding reserved materials with per-material gather buttons, and
nothing is consumed until he arrives. Six old nails lie around the hut
from the start and the deficit is replenished the next morning while
the request is open. Her state is saved in the immigrants section
(old saves read as not appeared) and meeting / request completion
autosave. The one-day stay, axe sharpening and migration (S.3/S.4)
come in step 2.

The first immigrant Mira's scenario (spec appendix S) is complete: she appears at the beast-trail entrance, asks for wood x3 and old nails x3, stays one day at the base (sharpening the shared axe to felling speed x1.2), and moves in once a vacant house with a bed and a stove are ready (`data/mira.json`, `tests/test_mira_scenario.gd`, spec v1.26 in `docs/`). Turning off "accept immigrants" freezes the scenario for the alone path.

Seasons and unlocks (spec v1.35 appendix V.5 step 1,
`data/seasons.json`, `scripts/simulation/season_system.gd`,
`tests/test_seasons_unlocks.gd`): the clock shows the calendar
(28 days per season, 112 per year) and today's weather, with
tomorrow's forecast from 18:00. Weather is deterministic from the
saved world seed (clear / cloudy / rain / snow / storm at the
appendix V.1 rates; the first 14 days stay storm-free) and scales
outdoor work (rain x0.8, snow x0.7 and movement x0.8, storm stops
outdoor orders until tomorrow, darkness x0.7 away from light).
Seasonal gather multipliers (summer berries and herbs, autumn
mushrooms, winter x0.7), seasonal events at 18:00 (summer and
harvest festivals, lantern night, new year), and the unlock table
(merchant spring 3, traveler and simple handwork spring 7, summer
crops, autumn preserved food with a drying rack, winter handwork
and winter clothes, new crops, village festival at 3 residents,
shortcut at 5 buildings) are implemented; locked recipes show
their reason in the instruction panel. Weather and unlock flags
are saved in the world state; old saves read as clear today with
day-based unlocks re-judged.

Raids (spec v1.36 appendix V.5 step 2, `data/raids.json`,
`scripts/simulation/raid_system.gd`, `tests/test_raids.gd`): no
raids in year 1 spring; the first raid lands in summer at threat
1, later raids follow the season interval with the next day and
threat saved so a reload never re-rolls them. An omen notification
the evening before opens the defence panel (fence enclosure with
a walkable gate, all-night campfire burning 2 wood, ward lamps
capped at +2, watchtower, residents, solo-path equipment x1.5).
Damage is limited to broken fences and stock beyond the reserve;
a full defence leaves monster material, broken fences are
repaired automatically from the next morning when materials are
at hand, and raids can be switched OFF in the global settings.
Storm days, the lantern night and Rita / traveler visit days
shift a raid to a later day. Fence, gate and watchtower recipes
and the charcoal / iron ingot / lantern / ward lamp crafting
chain are connected (the ward lamp needs Elma's teaching or
winter handwork).

Exploration (spec v1.37 appendix V.5 step 3,
`data/exploration.json`, `scripts/simulation/exploration_system.gd`,
`tests/test_exploration.gd`): visited danger areas (dark forest,
cave, marsh, ruined village, rocky mountain) can be explored from
the map. Preparation (one meal, light, rope, herbs, reserve
excluded) is checked when ordering and missing items are shown
without blocking departure; a meal and a torch are consumed on
departure (lantern / ward lamp reusable, rope and herbs return).
Trips take the appendix G travel time plus 120 minutes on site and
must return by 18:00; storm and raid-omen days defer them.
Discoveries are deterministic, capped at a carry of 5, and fall
back to entrance-only finds when required preparation is missing
or danger 3 lacks a companion or full equipment. The first deep
trip to a place adds a gallery record and a new gathering spot.
Exploration records and queued trips are saved; old saves read as
no trips yet. This completes stage 3 of the migration plan.
