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
  <a href="#status">What works</a> ·
  <a href="#reporting-a-problem">Report a problem</a> ·
  <a href="docs/how-it-works.md">How it works</a> ·
  <a href="docs/building.md">Building</a> ·
  <a href="README.es.md">Español</a>
</p>

---

Raccoon City is easier with backup. Player 1 plays the campaign as usual, player 2 picks up the second controller and joins as Carlos, the same one you play as in the campaign, with their own camera, weapons and inventory, and the screen splits in two. When player 2 leaves, the game goes back to normal.

<p align="center">
  <img src="docs/images/split-screen.webp" width="880" alt="Player 2 joins: the screen splits in two and Carlos fights next to Jill">
  <br><sub>Captured on a PS5 Pro. Brightness raised for readability.</sub>
</p>

> [!WARNING]
> **This is an alpha.** Two people have played the opening of the game with it, nobody has played the whole campaign yet. It changes the memory of the running game, so it can crash the game or hang the console. **Use a save you can afford to lose**, and if something goes wrong, [send a report](#reporting-a-problem): that is what this version is for.

## What this is

A runtime that loads into the running game, embeds Lua 5.4 and offers a scripting API modelled on [REFramework](https://github.com/praydog/REFramework), which does not exist on PS5. The co-op is an original script written for this game on top of it. Nothing is installed and no game file is modified: closing the game removes everything.

## Features

- **Drop in, drop out:** player 2 joins and leaves at any moment with the second controller
- **Real split screen**, with a camera and a reticle for each player, the full lighting of the game on both halves, and 60 fps in every session measured so far
- **A full second player:** one of the game's own playable characters, with all their moves: dodge, quick turn, strafe, recoil and the animations of every weapon
- **Their own inventory**, made of the game's own interface and sounds: combine, equip and set D-pad shortcuts while player 1 keeps playing
- **Share what you find:** *Give to Carlos* and *Give to Jill*, in both inventories, for ammo, healing items, weapons and grenades, and one item box for the two of you
- **Enemies go after both players**, wherever each one is, and can grab either of them
- **Down, not out:** when player 2 runs out of health, player 1 can help them up, or they get up alone after a while
- **Co-op menu in the game:** infinite ammo, damage, tougher enemies, starting weapons, camera speed, aim assist, vibration, and player 2's buttons at a glance
- **DualSense for player 2:** light bar with their health, adaptive triggers and vibration
- **English and Spanish**, following the language of the game
- **Made to be reported:** mark the moment in which something looks wrong, and the report tells what was going on

<table>
  <tr>
    <td width="50%"><img src="docs/images/inventory.jpg" alt="Player 2's inventory, with Combine, Shortcut and Give to Jill"></td>
    <td width="50%"><img src="docs/images/menu.jpg" alt="The co-op menu, on the page with player 2's buttons"></td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/item-box.jpg" width="880" alt="Jill and Carlos at the item box: what is inside is listed on Carlos's half, next to his inventory">
</p>

<p align="center">
  <img src="docs/images/exploring.webp" width="880" alt="Carlos runs down an alley to a half-open shutter, where Jill sees him arrive">
</p>

## Status

Seen on a PS5 Pro, mostly in the opening of the game. The [changelog](CHANGELOG.md) tells what was confirmed with each build.

| Area | State |
|---|---|
| Split screen, cameras, reticle, lighting, icons | Works |
| Joining and leaving, co-op menu | Works. That saves are left without player 2's character has not been confirmed |
| Moving, aiming, firing, reloading, changing weapons | Works |
| Carlos with Jill's shotgun and magnum, knife and grenades | Works. Rocket launchers and the Hot Dogger have not been tried |
| Inventory, shortcuts, loading weapons from the inventory | Works. *Unequip* and *Examine* are missing. Combining plants and healing player 1 have not been confirmed |
| Giving things to the other player | Works |
| The item box, the same one for both | Works. That player 2 can leave all of their weapons but one, and that they stay still while it is open, is new and not confirmed |
| Picking things up | Works. Key items, and weapons other than grenades, are left for player 1 |
| Doors, gates, half-open shutters, narrow gaps | Work, and weigh the same for both. On ladders, fences and ledges player 2 follows the way player 1 took, which has hardly been tried |
| Enemies chasing and grabbing player 2, also far from player 1, breaking free, being helped up | Works. Bosses and Nemesis stay with player 1 |
| Far enemies moving as smoothly as near ones, also while they die | Works |
| Light bar, adaptive triggers, vibration | Works. That each controller only shakes with its own player has not been confirmed |
| Players far apart | Works. When the game unloads the area where player 2 was left, they go with player 1. That what is around each of them stays loaded, up to 60 m apart, is new and not confirmed |
| Putting the camera behind with R3, quick turn, pausing with the second controller, marking a moment for the report | Works |
| Player 2's camera turning by itself when something grabs them and after a perfect dodge | Not confirmed |
| Tougher enemies, getting up alone after the time chosen, aim assist for player 2 | Not confirmed |
| Cutscenes, bosses, later areas, long sessions | Hardly tried |
| Jill as player 2, in the chapters where player 1 is Carlos | Not tried yet |

## Requirements

| | |
|---|---|
| **Console** | A PS5 that can already run ELF payloads. Tested on a PS5 Pro with firmware 14.23 |
| **Game** | Resident Evil 3 for PS5, any region (`PPSA03952` to `PPSA03956`), with a decrypted executable. Tested with version 1.000.004 from America |
| **Controllers** | Two, each signed in to a different user (a guest is fine) |

What the mod needs is in a different place in each version of the game. There is no need to find out which one you have, the payload looks before touching anything:

| Your copy | What the payload does |
|---|---|
| The one it was made with: `PPSA03952` (America), version 1.000.004, **87677 types** | Starts. Everything under [Status](#status) comes from this one |
| Another region or package with the same program inside | Starts too. Not tried yet |
| Another version | Looks for everything it needs in the installed executable. If it is all there, it says that this version is new to it, and tries it only when you **send the payload again**. Not tried yet: [tell us how it went](../../issues/new/choose), also if it works |
| A version where something is missing | Says that it is not supported and leaves the game alone. [Tell us which one it is](../../issues/new/choose) |

No game files are included.

> [!CAUTION]
> Do not remove these checks. Reading the code of an encrypted copy through physical memory can hang the whole console.

## Getting started

1. **Get the payload.** Take `re3coop.elf` from [Releases](../../releases), or [build it](docs/building.md).
2. **Open the game** with both controllers on, and stay in the main menu.
3. **Send `re3coop.elf`** to your ELF loader (usually port 9021):
   ```sh
   nc -w 3 <console-ip> 9021 < re3coop.elf
   ```
4. **Wait for "Mod ready"** and load a save with player 1's controller. The other one is player 2's. The number after `re3coop` in each message is the build that is running.
5. **Player 2 joins** by holding the **touchpad** and pressing **Options** on the second controller.

Repeat steps 2 to 5 each time you start the game.

The screen cannot be split with ray tracing on, so the mod turns it off while player 2 is playing and back on afterwards. If the game is closed before player 2 leaves, check that option the next time: it may have stayed off.

## Controls

Player 1 plays with the game's normal controls. Player 2's are also in the co-op menu, on the page *Help*.

| Action | Who | Buttons |
|---|---|---|
| Join / leave | Player&nbsp;2 | Hold the **touchpad**, press **Options** |
| Co-op menu | Either | Hold **L3 + R3** for one second. **L1 / R1** change the page, **Circle** closes it |
| Come back next to player 1 | Player&nbsp;2 | Tap **L3 + R3** |
| Move / look | Player&nbsp;2 | **Left stick** / **right stick** |
| Aim / fire / reload | Player&nbsp;2 | **L2** / **R2** / **Square** |
| Pick up an item | Player&nbsp;2 | **Cross** |
| Inventory | Player&nbsp;2 | **Triangle**. The D-pad chooses, **Cross** opens the commands (equip, use, combine, give, shortcut), **Square** moves an item and **Circle** goes back. The game does not pause |
| Give to the other player | Either | In the inventory, **Cross** on the item, then *Give to Carlos* or *Give to Jill*. Left and right choose how many. The distance between them does not matter |
| Item box | Player&nbsp;2 | **Cross** next to it. The **D-pad** or the **left stick** go along the slots and along the list of the box, and from one to the other. **Cross** takes out or stores, left and right choose how many, and **Circle** closes it. The game does not pause |
| Weapon and item shortcuts | Player&nbsp;2 | **D-pad**. Assign them in the inventory |
| Next weapon / use a healing item | Player&nbsp;2 | **L1 + D-pad up** / **L1 + D-pad left** |
| Dodge / quick turn | Player&nbsp;2 | **R1** / **left stick back + Circle**, the same as player 1. As in the campaign, Jill steps aside, while Carlos charges and, timed right, punches |
| Put the camera behind | Player&nbsp;2 | **R3** |
| Break free from a grab | Player&nbsp;2 | Tap **Cross** |
| Open a door | Player&nbsp;2 | Walk into it, and push |
| Cross a half-open shutter or a narrow gap | Player&nbsp;2 | **Cross** next to it |
| Help player 2 up | Player&nbsp;1 | Stand next to them for a few seconds |
| Pause | Either | **Options**. The same button goes on with the game |

Games never receive the Create button, which is why joining uses the touchpad.

### Who player 2 is

Carlos while player 1 is Jill, and Jill while player 1 is Carlos. If the story has its own companion at that moment, they go on by themselves, so there can be two of the same person for a while.

### What can be given

Ammo, healing items, whatever can be mixed, grenades, and weapons the other one can use. What the story needs always stays with player 1. A weapon in player 2's hand is given after switching to another one, and they always keep at least one. Each of them has their own knife. Jill's first pistols and her grenade launcher have no animations on Carlos, so they stay with her.

The same goes for the item box. It is player 1's: both find the same things in it, whoever left them there, and it is kept in the save. What the story needs has to be taken out by player 1. Player 2 can leave all of their weapons but one. The ones that player 1 cannot use, or has already, are there for player 2 alone, and are kept with the rest of their things. If player 1 opens the box while player 2 is looking inside, player 2's closes.

## Settings

Everything is in the co-op menu, and is kept in `/data/re3core/data/coop_settings.json`:

| In the menu | Key | Values |
|---|---|---|
| Enemies with two players | `enemies` | `100` normal, `150` tougher, `200` twice as tough: how much it takes to bring them down while player 2 is playing |
| Getting up alone | `alone` | Seconds until player 2 gets up without help: `30`, `60`, or `0` for never |
| Infinite ammo | `endless` | `0` off, `1` player 2, `2` both players |
| Damage taken | `damage` | `2` normal, `1` half, `0` none |
| Weapons on joining | `start` | `0` all, `1` only their own: a rifle, a pistol, knife and grenades for Carlos |
| Join automatically | `auto` | `true`, `false` |
| Camera speed, Aiming speed | `camera`, `aim` | `40` to `250`, in percent of the speeds chosen in the game's own options |
| Aim assist | `assist` | How much the stick slows down over an enemy: `-1` like player 1, `0` off, `50` half, `100` full |
| Invert vertical axis | `invert` | `true`, `false` |
| Vibration, Trigger effect | `vibration`, `triggers` | `true`, `false` |
| Debug messages | `messages` | `true`, `false`: the notices of the mod at the top of the screen. Problems are always shown |

What player 2 carries is in `player2.json`, in the same folder, and is the same for all saves. *Start over with their things*, in the menu, puts it back as it was the first time.

## Troubleshooting

| Message | What to do |
|---|---|
| *RE3 is not open* | Open the game, wait for the main menu and send the payload again |
| *this version of RE3 (...) is new to the mod and nobody has tried it yet* | The payload found what it needs, but on a version nobody has played with it. To try it, send it again, with a save you can afford to lose, and then [send the report](../../issues/new/choose) |
| *this version of RE3 is not supported*, *the installed eboot.bin is not the supported one* | Something it needs was not found in [your version](#requirements). [Tell us which one it is](../../issues/new/choose) |
| *the installed RE3 is an encrypted copy* | The mod needs a decrypted executable |
| *the open game (...) is not RE3 for PS5* | Another game is open |
| *the mod is already loaded* | Close the game, open it again and send the payload once |
| *Second controller missing* | Turn it on and sign in with another user |
| *There is no character for player 2 in this part of the game* | Keep playing. Player 2 joins as soon as the game has one |
| *Turn ray tracing off in Options, Graphics* | The mod could not turn it off by itself. Do it in the game's options |
| *the last run ended in a crash*, *the last run was cut short* | [Send its report](#reporting-a-problem). It is `re3coop_crash.txt` |

- **Player 2 is stuck** or stops moving, for example after a cutscene: leave and join again. They come back as a new character next to player 1. The mod notices it by itself after five seconds of pushing the stick, says it on their half and writes it in the report.
- **The console hangs:** restart it, do not repeat the same steps, and send the report.
- **To start from nothing**, delete `/data/re3core/data` with the game closed. It has the options and player 2's things, never your saves.

## Reporting a problem

The mod writes a report while you play, and with it most problems can be found without having seen them.

1. **Mark the moment.** If the game is still running, hold **L3 + R3**, go to the page *Report* and choose *Mark this moment* as soon as something looks wrong. The report will say where both players were, what they were doing and which enemies were near.
2. **Close the game.** Until then the report is not complete.
3. **Copy the report** from the console by FTP:

   | File in `/data/re3core` | |
   |---|---|
   | `re3coop.txt` | The last run |
   | `re3coop_prev.txt` | The one before it |
   | `re3coop_crash.txt` | The last one that ended in a crash or was cut short |

4. **[Open an issue](../../issues/new/choose)**, say what you were doing, and drag the file into it.

The report has the firmware, the version of the game, the options, the kind of controllers, and what the players and the mod were doing. It has no names, accounts, addresses or console identifiers. Screenshots and videos can have them, in the notifications of the console: have a look before posting one.

## Repository layout

| Path | Contents |
|---|---|
| `core/` | Type database reader and the REFramework-compatible Lua API |
| `ingame/` | Code that runs inside the game: calls, hooks, drawing, C runtime, and the co-op itself |
| `payload/` | PS5 programs: the loader and two diagnostic tools |
| `host/` | PC tools: run a Lua script against the type database, list it, and find where everything is in another build of the game |
| `tests/` | Tests and simulated game |
| `third_party/lua/` | Lua 5.4.7 |

[How it works](docs/how-it-works.md) is a short tour, [Building](docs/building.md) has the build and the tests, and the [design notes](docs/notes.md) go into every detail of the game that was needed. To help with the code, see [Contributing](CONTRIBUTING.md).

## Credits

- **praydog** and contributors, for [REFramework](https://github.com/praydog/REFramework), whose API and data structures the runtime follows
- **John Törnblom** and contributors, for [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk)
- **Lua.org, PUC-Rio**, for [Lua](https://www.lua.org/)
- **Shopcreeper01**, whose split-screen mod for Resident Evil 2 set the example for joining with a button combination and for the options menu. None of its code or files is used here

The runtime is shared with [RE2R-PS5-COOP](https://github.com/coru182/RE2R-PS5-COOP).

## License

[GPL-3.0](LICENSE). Third-party components keep their own licenses, listed in [THIRD_PARTY.md](THIRD_PARTY.md).

Unofficial fan project, not affiliated with or endorsed by Capcom or Sony Interactive Entertainment. Resident Evil is a trademark of Capcom. Screenshots belong to their respective owners. Use at your own risk.
