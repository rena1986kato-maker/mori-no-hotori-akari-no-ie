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

Construction completes immediately in this prototype. Hauling and the later milestones are outside the implemented scope.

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
