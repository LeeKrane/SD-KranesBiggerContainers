# SD-KranesBiggerContainers tests

Game 0.8.0, Linux Proton, mods enabled: SDCoop and the rest of the modpack.

| Case | Result |
|---|---|
| Pak only: save loads without "Corrupt data found" | passed |
| Pak only: fresh containers (debug menu) show the new grid and accept items in every cell | passed |
| Pak only: containers from an existing save show the new window, items in the old cells kept | passed |
| Pak only: containers from an existing save accept items in the new cells | failed, fixed by the Lua migration |
| Migration: old container in the inventory accepts items in the new cells, items kept | passed |
| Migration: container opened right after loading shows its items in the right cells after a few seconds | passed |
| Migration: old LunchBox and AmmoTin carried in the inventory, first load with the mod | passed: the load keeps the saved 6x4 and 6x5 grids, the migration grows them to 10x10, items keep their column and row |
| Pak removed: grown containers carried in the inventory | passed: they load at 10x10 with their items |
| Migration: container nested in a backpack or another container | not tested |
| Migration: container in a stash or vehicle | not tested |
| Migration: save, quit to the main menu, load that save: loads, nothing migrated again | passed |
| Migration: save, restart, sizes and items kept | passed: LunchBox item in row 8 and AmmoTin item in row 10 kept their cells, nothing migrated again |
| Co-op: client sees migrated containers | not tested |
| `debug = true` writes `debug:` lines to `UE4SS.log` | not tested |
