# Godot prototype

M1 through M4 of 『森のほとり、灯りの家』. The initial map is an 80 x 80 tile area. The player gives destinations and work orders; the settler moves and harvests automatically. The prototype includes resource harvesting, plank crafting, building placement, a day/night clock, simple needs, and a base/field mini window. Numeric resource, recipe, building, and simulation definitions live in JSON under `data`.

## Run (PowerShell, from project root)

    Set-Location .\game
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --path .

## Tests

    Set-Location .\game
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_navigation.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_resource_harvest.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_crafting_placement.gd
    & 'C:\Users\user\AppData\Local\Programs\Godot\4.8\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/test_life_simulation.gd

Construction completes immediately in this prototype. Hauling, work queues, and the later milestones are outside the M1-M4 scope.
