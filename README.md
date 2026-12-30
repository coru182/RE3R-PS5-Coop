<p align="center">
  <img src="docs/images/banner.jpg" alt="RE3R PS5 Co-op: two players, one couch, split screen">
</p>

<p align="center">
  <b>Local split-screen co-op for the Resident Evil 3 remake, running natively on PS5.</b><br>
  One console, two controllers, no PC in the middle.
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-b3262b"></a>
  <img alt="Platform: PS5" src="https://img.shields.io/badge/platform-PS5-2b2d33">
  <img alt="Firmware tested: 14.23" src="https://img.shields.io/badge/firmware%20tested-14.23-2b2d33">
  <img alt="Status: work in progress" src="https://img.shields.io/badge/status-work%20in%20progress-c98a1b">
</p>

<p align="center">
  <a href="#status">Status</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#controls">Controls</a> ·
  <a href="docs/development.md">How it works</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="README.es.md">Español</a>
</p>

---

Raccoon City is easier with backup. Player 1 plays the campaign as usual, player 2 picks up the second controller and joins as Carlos, with their own camera and weapon, and the screen splits in two.

<p align="center">
  <img src="docs/images/split-screen.webp" width="880" alt="Split-screen gameplay captured on PS5: Jill on the left, Carlos firing a rifle on the right">
  <br><sub>Captured on a PS5 Pro. Brightness raised for readability.</sub>
</p>

> [!WARNING]
> **Work in progress.** The opening streets run in co-op, but a full playthrough does not yet: some area changes, cutscenes and bosses are still being tested. The payload changes the memory of the running game, so it can crash the game or hang the console. **Use a save you can afford to lose.**

## Features

- **Real split screen**, with an independent camera per player and the full lighting of the game on both halves
- **Player 2 is a full character:** walks, jogs, aims, fires and switches weapons with the second controller
- **Enemies go after both players**, and can grab either of them
- **Down, not out:** when player 2 runs out of health, player 1 can walk over and help them up
- **The game's own interface**, kept in proportion in half a screen. Menus go back to full screen and split again on closing
- **Memory only:** no game file is modified; closing the game removes everything
- **Crash report:** if the game goes down, the log says where

<table>
  <tr>
    <td width="50%"><img src="docs/images/struggle-player2.jpg" alt="Jill aims at a zombie while Carlos fights off another one"></td>
    <td width="50%"><img src="docs/images/struggle-player1.jpg" alt="A zombie grabs Jill while Carlos struggles in the other half"></td>
  </tr>
</table>

## Status

Tested on the opening section of the game.

| Area | State |
|---|---|
| Split screen, cameras, lighting | Works on console, with ray tracing off |
| Player 2 moving, aiming, switching weapons | Works on console as a companion. Recoil: redone in 34, not yet confirmed. Crossing shutters: redone in 35, not yet confirmed |
| Player 2 as a playable character: dodge, quick turn, strafing | Experimental. In 34 it took player 2's place and then the game crashed. Fixed in 35, not yet confirmed. Off until asked for |
| Player 2 firing rifles, pistols and the shotgun | Works on console |
| Player 2's magnum | Fires on console. How it is carried while not aiming: redone in 35, not yet confirmed |
| Enemies chasing and grabbing player 2 | Works on console. Bosses and Nemesis stay with player 1. Full animation rate near player 2: added in 32 |
| Player 2 taking damage, breaking free, being helped up | Works on console, also freeing the other player by shooting. Freeing from a boss: added in 32, not yet confirmed |
| Interface and menus | Works on console |
| Player 2 opening doors | Works on console |
| Player 2's light bar, adaptive triggers and vibration | Works on console |
| Player 2 reloading, limited ammo | Works on console. Inventory built from the game's own interface |
| Player 2 picking up ammo and healing items | Works. Weapons and key items are left for player 1. Items are kept between sessions. Combining ammo with weapons and D-pad shortcuts work on console. Healing player 1 and combining plants are not yet confirmed |
| Players far apart | Lights are steady. The game unloads the area player 2 is left in, so they return to player 1 when that happens; works on console. Player 2 could stop walking after a story scene; fixed in 24, not yet confirmed |
| Cutscenes, bosses, long sessions | Lightly tested or untested |

## Requirements

| | |
|---|---|
| **Console** | A PS5 that can already run ELF payloads. Tested on a PS5 Pro with firmware 14.23 |
| **Game** | Resident Evil 3, PS5 version, `PPSA03952`, in the exact supported build (see below) |
| **Controllers** | Two |

The payload uses fixed addresses, so it only works with one build of the game: the one whose type database has **87677 types**. It compares the installed `eboot.bin` with that build first, and exits without touching the game if it differs. No game files are included.

## Getting started

There are no downloads yet, so you need to build it.

1. **Build the payload** with clang 18, lld, `llvm-objdump-18` and [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk), commit `dfcd88c` or newer for firmware 14.23:
   ```sh
   make re3coop.elf PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk
   ```
2. **Open the game** with both controllers on, and stay in the main menu.
3. **Send `re3coop.elf`** to your ELF loader (usually port 9021):
   ```sh
   nc -w 3 <console-ip> 9021 < re3coop.elf
   ```
4. **Wait for the on-screen notice** and load a save. Player 2 appears next to player 1 and the screen splits.

Repeat steps 2 to 4 each time you start the game. Ray tracing is switched off through the game's own option, so turn it back on in the options menu if you want it for single player.

## Controls

Player 1 plays with the game's normal controls. These are player 2's:

| Action | Buttons |
|---|---|
| Move / look | **Left stick** / **right stick** |
| Aim / fire | **L2** / **R2** |
| Reload | **Square** |
| Pick up an item | **Cross** |
| Weapon and item shortcuts | **D-pad**. Assign them from the inventory |
| Use a healing item | **L1 + D-pad left** |
| Next weapon | **L1 + D-pad up** |
| Inventory | **Triangle**. D-pad to choose, **Cross** for the commands (equip, use, combine, shortcut), **Circle** to go back, **Square** to move an item, **L3** to switch between the game's interface pieces and the mod's own drawing. The game does not pause |
| Come back next to player 1 | **L1 + D-pad down** |
| Break free from a grab | Tap **Cross** |
| Open a door | Walk into it |
| Go under a half-open shutter or through a narrow gap | **Cross** next to it |
| Switch between companion and playable character (experimental) | **L3 + R3** for two seconds |
| Dodge | **R1**, only as a playable character |

To help player 2 up, player 1 stands next to them for a few seconds.

## Troubleshooting

Every run writes a log to `/data/re3core/re3coop.txt`. Start there. On-screen messages and the log are in Spanish for now, and so are the comments in the code.

If the game crashes, open an issue and attach the log. If the console hangs, do not repeat the same steps.

## Repository layout

| Path | Contents |
|---|---|
| `core/` | Type database reader and the REFramework-compatible Lua API |
| `ingame/` | Code that runs inside the game. `coop3.lua` is the co-op itself |
| `payload/` | PS5 programs: the loader (`lua3.c`) and two diagnostic tools |
| `host/` | Runs a Lua script against the type database on a PC |
| `tests/` | Tests and simulated game |
| `third_party/lua/` | Lua 5.4.7 |

The co-op is written from scratch for this game. It runs on a small PS5 runtime that embeds Lua and provides part of the REFramework scripting API, shared with [RE2R-PS5-COOP](https://github.com/coru182/RE2R-PS5-COOP). [Development notes](docs/development.md) explain the design, the tests and the diagnostic tools.

## Credits

- **praydog** and contributors, for [REFramework](https://github.com/praydog/REFramework), whose API and data structures the runtime follows
- **John Törnblom** and contributors, for [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk)
- **Lua.org, PUC-Rio**, for [Lua](https://www.lua.org/)

## License

[GPL-3.0](LICENSE). Third-party components keep their own licenses, listed in [THIRD_PARTY.md](THIRD_PARTY.md).

Unofficial fan project, not affiliated with or endorsed by Capcom or Sony Interactive Entertainment. Resident Evil is a trademark of Capcom. Screenshots belong to their respective owners. Use at your own risk.
