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

Construction completes immediately in this prototype. Hauling and the later milestones are outside the implemented scope.

