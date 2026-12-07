# SD-KranesBiggerContainers

![Krane's Bigger Containers](showcase.jpg)

Bigger item containers for SurrounDead 0.8.0. A pak sets the new sizes, and a small UE4SS Lua part grows containers that already exist in your save.

## Container sizes

| Container | Vanilla | New |
|---|---|---|
| Ammo tin | 6x5 | 10x10 |
| Large toolbox | 7x5 | 10x10 |
| Lunch box | 6x4 | 10x10 |
| Med bag | 6x7 | 10x10 |
| Military secure container | 6x3 | 10x20 |
| Weapons case | 10x4 | 10x20 |

The sizes come from [BigContainersss](https://www.nexusmods.com/surroundead/mods/131). Its own pak was cooked for an older game version and shows "Corrupt data found" on 0.8.0, so this mod patches the current 0.8.0 assets instead.

## Requirements

SurrounDead 0.8.0 and UE4SS 4.0.0 (the copy bundled with SDCoop works). In co-op every player needs the same version.

## Install

Close the game and back up `Saved/SaveGames`. The release zip holds two parts:

1. `KranesBiggerContainers_P.pak`: copy it to `SurrounDead/Content/Paks/mods/` (create the folder if needed).
2. `SD-KranesBiggerContainers/`: extract it into `SurrounDead/Binaries/Win64/ue4ss/Mods/`, keeping the folder name and `enabled.txt` inside.

Remove `BigContainersss_P.pak` if you have it.

## Containers in an existing save

Containers from before the install keep their old server grid: the window shows the new size, but items cannot go into the new cells. The Lua part fixes this. A few seconds after a save loads, the host grows every vanilla-sized container in the player inventory, including ones nested inside other containers or backpacks. Containers in stashes, vehicles, storage and bodies follow within about 30 seconds of being loaded. Until a container is grown, its open window can show items in the wrong cells; this corrects itself once the container is grown. Items keep their cells. A container lying on the ground is grown once it is picked up. `UE4SS.log` shows one `[SD-KranesBiggerContainers] migrate ...` line per container.

Removing the mod after containers have grown is not supported: empty these containers first.

## Settings

| Setting | Default | Meaning |
|---|---|---|
| `debug` | `false` | Log every migration step to `UE4SS.log` with the prefix `[SD-KranesBiggerContainers] debug:`. Turn on only when reporting a problem; it writes several lines per second while containers load. |

Edit `Mods/SD-KranesBiggerContainers/Scripts/config.lua`. Restart the game after a change. Installing a new version replaces `config.lua`, so set it again after an update.

## Build

The pak is built from your own game files; nothing from the game is stored in this repo. Needs Python 3 and [repak](https://github.com/trumank/repak) 0.2.3, taken from `$REPAK`, else from `PATH`.

```
python3 build.py [--game DIR] [--out DIR] [--install] [--zip TAG]
```

- `--game` defaults to `~/.local/share/Steam/steamapps/common/SurrounDead`.
- `--out` defaults to `build`; the pak is `build/KranesBiggerContainers_P.pak`.
- `--install` copies the pak to `<game>/SurrounDead/Content/Paks/mods/` and the Lua part to `<game>/SurrounDead/Binaries/Win64/ue4ss/Mods/SD-KranesBiggerContainers/`.
- `--zip v0.1` also writes the release zip `build/SD-KranesBiggerContainers-v0.1.zip`.

If any of the 36 source files differs from the pinned 0.8.0 version, the build aborts and writes no pak. After a game update the patch table has to be redone.

NixOS: repak downloads the Oodle library next to its binary, so the binary must sit in a writable directory. It also needs `libstdc++` on `LD_LIBRARY_PATH`, for example the `lib` directory of the `gcc` lib output.

## Tests

- `python3 -I -m unittest discover -s . -p test_build.py`
- `cd mods/SD-KranesBiggerContainers/Scripts && lua selftest.lua`

In-game results: `TESTING.md`.

## License

MIT, see `LICENSE`.
