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
  <img alt="Status: alpha" src="https://img.shields.io/badge/status-alpha-c98a1b">
</p>

<p align="center">
  <a href="#getting-started">Getting started</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#settings">Settings</a> ·
  <a href="#status">Status</a> ·
  <a href="docs/development.md">How it works</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="README.es.md">Español</a>
</p>

---

Raccoon City is easier with backup. Player 1 plays the campaign as usual, player 2 picks up the second controller and joins as Carlos, the same one you play as in the campaign, with their own camera, weapons and inventory, and the screen splits in two. When player 2 leaves, the game goes back to normal.

<p align="center">
  <img src="docs/images/split-screen.webp" width="880" alt="Split-screen gameplay captured on PS5: Jill on the left, Carlos firing a rifle on the right">
  <br><sub>Captured on a PS5 Pro. Brightness raised for readability.</sub>
</p>

> [!WARNING]
> **This is an alpha.** The opening of the game has been played in co-op, a full playthrough has not: later areas, cutscenes and bosses are lightly tested or untested. The mod changes the memory of the running game, so it can crash the game or hang the console. **Use a save you can afford to lose.**

## Features

- **Drop in, drop out:** player 2 joins and leaves at any time with the second controller
- **Real split screen**, with an independent camera and reticle per player and the full lighting of the game on both halves
- **Player 2 is one of the game's playable characters**, with all their own moves: dodge, quick turn, strafe, recoil and the animations of every weapon
- **Their own inventory**, built from the game's own interface and sounds: combine items, equip weapons and set D-pad shortcuts while player 1 keeps playing
- **Share what you find:** *Give to Carlos* and *Give to Jill*, in both inventories, for ammo, healing items, weapons and grenades
- **Enemies go after both players**, wherever each one is, and can grab either of them
- **Down, not out:** when player 2 runs out of health, player 1 can walk over and help them up
- **Options menu in the game:** infinite ammo, damage, camera speed, vibration and more
- **DualSense for player 2:** light bar with their health, adaptive triggers and vibration
- **The game's own interface**, kept in proportion in half a screen. Menus go back to full screen and split again on closing
- **English and Spanish**, following the language of the game
- **Memory only:** no game file is modified; closing the game removes everything
- **Crash report:** if the game goes down, the log says where

<table>
  <tr>
    <td width="50%"><img src="docs/images/struggle-player2.jpg" alt="Jill aims at a zombie while Carlos fights off another one"></td>
    <td width="50%"><img src="docs/images/struggle-player1.jpg" alt="A zombie grabs Jill while Carlos struggles in the other half"></td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/shutter.webp" width="880" alt="Jill and Carlos in front of a half-open shutter, each one in their half of the screen">
  <br><sub>Captured on a PS5 Pro. Brightness raised for readability.</sub>
</p>

## Requirements

| | |
|---|---|
| **Console** | A PS5 that can already run ELF payloads. Tested on a PS5 Pro with firmware 14.23 |
| **Game** | Resident Evil 3, PS5 version, `PPSA03952`, in the exact supported build (see below) |
| **Controllers** | Two, each signed in to a different user (a guest is fine) |

The mod uses fixed addresses, so it only works with one build of the game: a decrypted executable whose type database has **87677 types**. It compares the installed `eboot.bin` with that build first, and exits without touching the game if it differs. No game files are included.

> [!CAUTION]
> Do not remove the build check. Reading the code of an encrypted copy through physical memory can hang the whole console.

## Getting started

1. **Get the payload.** Take `re3coop.elf` from [Releases](../../releases), or [build it](docs/development.md#building).
2. **Open the game** with both controllers on, and stay in the main menu.
3. **Send `re3coop.elf`** to your ELF loader (usually port 9021):
   ```sh
   nc -w 3 <console-ip> 9021 < re3coop.elf
   ```
4. **Wait for "Mod ready"** and load a save with player 1's controller. The other one is player 2's.
5. **Player 2 joins** by holding the **touchpad** and pressing **Options** on the second controller.

Repeat steps 2 to 5 each time you start the game. The screen cannot be split with ray tracing on, so the mod turns it off while player 2 is playing and back on afterwards. If the game is closed before player 2 leaves, check that option the next time: it may have stayed off.

## Controls

Player 1 plays with the game's normal controls.

| Action | Who | Buttons |
|---|---|---|
| Join / leave | Player 2 | Hold the **touchpad**, press **Options** |
| Options menu | Either | Hold **L3 + R3** for one second |
| Come back next to player 1 | Player 2 | Tap **L3 + R3** |
| Move / look | Player 2 | **Left stick** / **right stick** |
| Aim / fire / reload | Player 2 | **L2** / **R2** / **Square** |
| Pick up an item | Player 2 | **Cross** |
| Inventory | Player 2 | **Triangle**. The D-pad chooses, **Cross** opens the commands (equip, use, combine, give, shortcut), **Square** moves an item and **Circle** goes back. The game does not pause |
| Give to the other player | Either | In the inventory, **Cross** on the item, then *Give to Carlos* or *Give to Jill*. Left and right choose how many. The distance between them does not matter |
| Weapon and item shortcuts | Player 2 | **D-pad**. Assign them in the inventory |
| Next weapon / use a healing item | Player 2 | **L1 + D-pad up** / **L1 + D-pad left** |
| Break free from a grab | Player 2 | Tap **Cross** |
| Open a door | Player 2 | Walk into it |
| Cross a half-open shutter or a narrow gap | Player 2 | **Cross** next to it |
| Dodge / quick turn | Player 2 | **R1** / **left stick back + Circle**, the same as player 1. As in the campaign, Jill steps aside, while Carlos charges and, timed right, punches |
| Put the camera behind | Player 2 | **R3** |
| Help player 2 up | Player 1 | Stand next to them for a few seconds |

Games never receive the Create button, which is why joining uses the touchpad.

### Who player 2 is

Carlos while player 1 is Jill, and Jill while player 1 is Carlos. If the story has its own companion at that moment, they go on by themselves, so there can be two of the same person for a while.

### What can be given

Ammo, healing items, whatever can be mixed, grenades, and weapons the other one can use. What the story needs always stays with player 1. A weapon in player 2's hand is given after switching to another one, and they always keep at least one. Each of them has their own knife. Jill's first pistols and her grenade launcher have no animations on Carlos, so they stay with her.

## Settings

Everything is in the options menu, and is kept in `/data/re3core/data/coop_settings.json`:

| In the menu | Key | Values |
|---|---|---|
| Infinite ammo | `endless` | `0` off, `1` player 2, `2` both players |
| Damage taken | `damage` | `2` normal, `1` half, `0` none |
| Join automatically | `auto` | `true`, `false` |
| Camera speed, Aiming speed | `camera`, `aim` | `40` to `250`, in percent of the speeds chosen in the game's own options |
| Invert vertical axis | `invert` | `true`, `false` |
| Vibration, Trigger effect | `vibration`, `triggers` | `true`, `false` |

Player 2's ammo, healing items and shortcuts are in `player2.json`, in the same folder. All saves share it. Delete it, with the game closed, to start from scratch.

## Troubleshooting

Every run writes a log to `/data/re3core/re3coop.txt`. Start there. The one of the run before is `re3coop_prev.txt`, in the same folder.

| Message | What to do |
|---|---|
| *RE3 is not open* | Open the game, wait for the main menu and send the payload again |
| *this version of RE3 is not supported*, *the installed eboot.bin is not the supported one* | It is not the build described in [Requirements](#requirements) |
| *the installed RE3 is an encrypted copy* | The mod needs a decrypted executable |
| *the open game (...) is not the supported RE3* | Another game is open, or it is an RE3 release with a different ID |
| *the mod is already loaded* | Close the game, open it again and send the payload once |
| *Second controller missing* | Turn it on and sign in with another user |
| *There is no character for player 2 in this part of the game* | Keep playing. Player 2 joins as soon as the game has one |
| *Turn ray tracing off in Options, Graphics* | The mod could not turn it off by itself. Do it in the game's options |
| *the game crashed* | Open an issue and attach the log |

If player 2 gets stuck or stops moving, for example after a cutscene, leave and join again. They come back as a new character next to player 1.

If the console hangs, do not repeat the same steps: restart it, and open an issue with the log.

## Status

Tested on a PS5 Pro, mostly on the opening section of the game.

| Area | State |
|---|---|
| Split screen, cameras, lighting | Works on console |
| Player 2 moving, aiming, firing, switching weapons | Works on console |
| Player 2 reloading | Works on console |
| Carlos with Jill's shotgun and magnum | Works on console |
| Carlos's weapon pointing at the reticle | Works on console |
| Carlos's knife and grenades: using them, picking them up and sharing them | Works on console |
| Player 2's camera and reticle, the same as player 1's: distances, zoom, turning speed | Works on console |
| The turns that player 2's camera makes by itself: R3, quick turn, grabs, after a perfect dodge | New in build 44, not yet confirmed on console |
| Doors, picking up ammo and healing items | Works on console. Key items and weapons, other than grenades, are left for player 1 |
| Inventory, D-pad shortcuts, combining ammo with weapons | Works on console |
| Enemies chasing and grabbing player 2, breaking free, being helped up | Works on console. Bosses and Nemesis stay with player 1 |
| Freeing the other player from a grab by shooting | Works on console with zombies; not confirmed with bosses |
| Light bar, adaptive triggers and vibration | Works on console |
| Players far apart | Works on console. The game unloads the area player 2 is left in, so they come back to player 1 when that happens |
| Joining and leaving at any time, options menu, sounds of the menus | Works on console |
| Player 2 as a playable character, changing and firing every weapon | Works on console, in sessions of up to 18 minutes |
| Half-open shutters | Work on console |
| Giving things to the other player | Works on console |
| Enemies noticing player 2 far from player 1 | Redone in build 37, not yet confirmed on console |
| Saves without player 2's character, vibration kept apart between controllers | Not yet confirmed on console |
| Combining plants, healing player 1 from the inventory | Not yet confirmed on console |
| Unequip and Examine in player 2's inventory | Missing |
| Cutscenes, bosses, later areas, long sessions | Lightly tested or untested |

## Repository layout

| Path | Contents |
|---|---|
| `core/` | Type database reader and the REFramework-compatible Lua API |
| `ingame/` | Code that runs inside the game. `coop.lua` is the co-op itself, `playable.lua` player 2's character, `camera.lua` their camera and reticle, `give.lua` handing things over, `session.lua` joining, leaving and the options, `menu.lua` their menu |
| `payload/` | PS5 programs: the loader (`loader.c`) and two diagnostic tools |
| `host/` | Runs a Lua script against the type database on a PC |
| `tests/` | Tests and simulated game |
| `third_party/lua/` | Lua 5.4.7 |

The co-op is written from scratch for this game. It runs on a small PS5 runtime that embeds Lua and provides part of the REFramework scripting API, shared with [RE2R-PS5-COOP](https://github.com/coru182/RE2R-PS5-COOP). [Development notes](docs/development.md) explain the design, the build, the tests and the diagnostic tools.

## Credits

- **praydog** and contributors, for [REFramework](https://github.com/praydog/REFramework), whose API and data structures the runtime follows
- **John Törnblom** and contributors, for [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk)
- **Lua.org, PUC-Rio**, for [Lua](https://www.lua.org/)
- **Shopcreeper01**, whose split-screen mod for Resident Evil 2 set the example for joining with a button combination and for the options menu. None of its code or files is used here

## License

[GPL-3.0](LICENSE). Third-party components keep their own licenses, listed in [THIRD_PARTY.md](THIRD_PARTY.md).

Unofficial fan project, not affiliated with or endorsed by Capcom or Sony Interactive Entertainment. Resident Evil is a trademark of Capcom. Screenshots belong to their respective owners. Use at your own risk.
