# How it works

On a PC a mod like this one relies on REFramework. On PS5 there is no REFramework, no DLL injection and no writable code. This page explains what takes their place, and how a game made for one player ends up with two.

```mermaid
flowchart LR
  subgraph P["Payload process (payload/)"]
    L["loader.c"]
  end
  subgraph G["Game process"]
    B["bridge.S<br/>called once per frame"] --> C["Core (ingame/, core/)<br/>Lua 5.4 + API"]
    C --> M["Co-op<br/>(ingame/*.lua)"]
    C <--> E["RE Engine"]
  end
  L -- "writes bridge, core and hooks" --> G
  C -- "report, hook requests, files to save" --> L
  L <--> D["/data/re3core"]
```

Two sides cooperate through one shared block of memory (`ingame/arena.h`):

- The **core** runs inside the game. It never touches files or the system.
- The **payload** stays in its own process until the game is closed. It patches code, writes the report and does all the file work.

## 1. Loading

`payload/loader.c` runs in this order:

1. **Identify the build.** The header of the type database, its counts, the addresses of three functions, and the size and header of the installed executable must all match one of the builds in `payload/game_version.h`. Only data is read for this, never code. With any other build it looks for everything in the installed executable (`payload/find_build.h`, [explained here](building.md#another-build-of-the-game)). If it is encrypted, or something is missing, it exits before writing.
2. **Attach the bridge.** A small assembly stub (`ingame/bridge.S`) goes into unused space at the end of the game's code, and the first 8 bytes of `InputSystem:update`, which runs once per frame, are replaced with a jump to it.
3. **Get memory.** The bridge makes the *game* call its own `mmap`. It asks for 64 MB and falls back to 40 and 16.
4. **Copy the core.** The core is a shared ELF relocated on the payload side, copied over, read back and compared. Only then is it made executable.
5. **Run.** From here on, the bridge calls the core once per frame.

Code pages are execute-only, so reads and writes to them go through the kernel's direct mapping of physical memory. Each patch is a single aligned 8 byte write, so no thread can ever see half of a jump.

## 2. The game's own reflection

RE Engine ships its reflection data, the *TDB*: every type, method and field, with names, signatures and function addresses. `core/tdb.c` reads it, from a file on a PC or from the live game. This is what makes a name such as `offline.PlayerManager` usable from a script.

Methods are called through the game's own invocation wrappers, the ones the engine uses for its scripts. Each wrapper knows where its arguments go and how its result returns, so nothing has to be guessed.

## 3. Hooks

A script can hook any method with a *pre* and a *post* function, as in REFramework: look at the arguments or change them, skip the call, or replace the result.

- The core files a request in a table. The payload picks it up, relocates the start of the function (`payload/relocate.h`) and writes the jump. The relocator only accepts instructions it knows and refuses anything else.
- There is almost no free space next to the code, so a hook is a 6 byte jump through a pointer. The pointers live in the zeroed tail of the last data page.
- The compiler merges identical functions, so one address may belong to many methods. The core counts how many share it, and leaves alone an empty function shared by thousands.
- Lua is single threaded and the game is not. A lock lets one game thread in at a time, with a time limit, so that a busy thread skips its turn instead of freezing the game. Between the *pre* and the *post* of a hook the lock is free, and the game updates several objects of a kind at once: what one leaves for the other goes in `thread.get_hook_storage()`, or in something that says which thread it is of, and never in a shared variable.

The scripts also run at fixed moments of a frame (before the behaviours, after the motions, before drawing...). The engine keeps a table with a function pointer for each stage, and the core replaces six of them.

## 4. Two playable characters

The game was written for one. Its managers keep *the* player, *the* camera, *the* inventory and *the* controller, and the code of every action asks them.

Player 2 is a second playable character, made by the game itself from its list of prefabs. `ingame/ctx.c` keeps another copy of the parts of those managers that say who the player is. When the engine runs something that belongs to player 2, the copies are swapped in, and swapped back when it returns, so the same code moves both without knowing that there are two. This is why Carlos dodges, reloads and recoils as he does in his own chapters: it is the game's code, not an imitation.

What the game only works out for player 1 is worked out again for player 2:

| | |
|---|---|
| `playable.lua` | Creates the character, runs it with its own controller, and keeps its weapons in step with the inventory |
| `camera.lua` | Camera 2 and its reticle, with the game's own settings for each character, weapon and situation |
| `coop.lua` | The split, enemies, damage and being helped up, doors and shutters, items, inventory and sound |
| `pieces.lua`, `draw.lua` | Copies of the game's own interface for the other half of the screen, and shapes and texts made of its elements |
| `give.lua` | Handing things over, in both inventories |
| `box.lua` | The item box, the same one for both players |

## 5. Splitting the screen

A second camera with its own render output gets the right half. Output 1 defines the main camera of the game and carries its interface, so it stays with player 1. The engine fits every interface to its whole output and not to the part that is drawn, so its scale tables are corrected while the screen is split. Menus, maps and scenes go back to the full screen.

Ray tracing has to be off: with two cameras, its two passes update the same skinned meshes at the same time and the game crashes.

## 6. Joining, leaving and saving

`session.lua` decides when there is a player 2, and waits for whatever cannot be interrupted, such as a grab or a door. The game stores its companions in every save, so it is asked to leave the one made by the mod out of them: a save made while playing together is one like any other.

Scripts read and write their files in memory. When a `.json` file changes, the core offers it to the payload, which writes a temporary file, keeps the previous version as `.bak` and puts the new one in place. A damaged file is replaced by its backup on the next start.

## 7. The report

Everything the scripts log ends up in `/data/re3core/re3coop.txt`, each line with the time since the payload was sent. `report.lua` adds the part of the story and the place, every time they change, and a picture of what is going on when a player marks a moment in the menu: both characters, their motions, cameras, weapons, and the enemies nearby, and again once a second for five seconds.

If the game goes down, handlers installed by the core record the registers, part of the stack, and which method, hook and stage were active, and wait for a moment so that the payload can copy it. Addresses are written relative to the executable or to the core. On the next start the payload looks at how the last run ended: the report of a crash, or of a run that just stops because the console hung, is kept apart as `re3coop_crash.txt`.

## Cost

Measured on a PS5 Pro in split screen, in sessions of up to 30 minutes: 60 fps, with 1 to 2.4 ms of each frame spent in the co-op on average, and isolated frames of up to 27 ms. About 110 hooks and 14 MB of Lua heap.

The [design notes](notes.md) go into every part of this.
