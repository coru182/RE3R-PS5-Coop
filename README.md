# RE3R PS5 Co-op

Local split-screen co-op for the Resident Evil 3 remake (2020), running natively on PS5. One console, two controllers.

> [!WARNING]
> **Work in progress, not playable yet.** The payload changes the memory of the running game and can crash the game or hang the console. Use a save you can afford to lose.

The co-op is written from scratch for this game: player 2 is one of the game's own companion characters, driven by the second controller. It runs on a small PS5 runtime that embeds Lua and provides part of the [REFramework](https://github.com/praydog/REFramework) scripting API, shared with [RE2R-PS5-COOP](https://github.com/coru182/RE2R-PS5-COOP).

## Status

| Area | State |
|---|---|
| Lua inside the game, function hooks, on-screen text | Works on console |
| Second controller detected and kept apart from player 1 | Works on console |
| Splitting the screen | Works on console, with ray tracing turned off |
| Player 2's half of the picture | Works on console with the lighting, fog, shadows, reflections and bloom of the main camera |
| Player 2's character | Appears on console, reacts only to the second controller, enters the game's own jog and aim states |
| Menus, labels and HUD | The screen goes back to a single view while a menu is open, and splits again after. The game's interface keeps its proportions in half a screen, on console |
| Camera and walls | Works on console |
| Player 2's weapons, damage, items and doors | The weapon follows player 2's camera and fires on console, with the barrel on the crosshair. Automatic fire works on console at the game's own rate. Gunshots now sound on console. Pistols are held correctly and enemies chase and grab player 2 on console. The shotgun fires once per press and is held correctly on console. Player 2 takes damage, falls, is raised by player 1, and breaks free from a grab by pressing Cross, on console. Not confirmed on console: player 1 can aim with player 2 in front; and the fix for feet that move oddly near small objects. Player 2 opens doors by walking into them; not confirmed on console. Items and reloading are not started |

## Requirements

- A PS5 that can already run ELF payloads. Tested on a PS5 Pro with firmware 14.23.
- Resident Evil 3, PS5 version, `PPSA03952`, in the one supported build: 87677 types in its type database. The payload compares the installed `eboot.bin` with that build and exits without touching the game if it differs.
- Two controllers.

No game files are included, and none are modified: closing the game removes everything. Ray tracing is switched off through the game's own option, so turn it back on in the options menu if you want it.

## Building

Needs clang 18, lld, `llvm-objdump-18` and [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk) (commit `dfcd88c` or newer for firmware 14.23).

```sh
make re3coop.elf PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk
nc -w 3 <console-ip> 9021 < re3coop.elf
```

Send it from the main menu, then load a save. The log is written to `/data/re3core/re3coop.txt`. See [docs/development.md](docs/development.md) for the tests and the diagnostic tools.

## Repository layout

| Path | Contents |
|---|---|
| `core/` | Type database reader and the REFramework-compatible Lua API |
| `ingame/` | Code that runs inside the game. `coop3.lua` is the co-op itself |
| `payload/` | PS5 programs: the loader (`lua3.c`) and two diagnostic tools |
| `host/` | Runs a Lua script against the type database on a PC |
| `tests/` | Tests and simulated game |
| `third_party/lua/` | Lua 5.4.7 |

Source comments and on-screen messages are in Spanish for now.

## License

[GPL-3.0](LICENSE). Third-party components keep their own licenses, listed in [THIRD_PARTY.md](THIRD_PARTY.md).

Unofficial fan project, not affiliated with or endorsed by Capcom or Sony Interactive Entertainment. Resident Evil is a trademark of Capcom. Use at your own risk.
