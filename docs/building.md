# Building and testing

## The payload

Needs Linux (or WSL), clang 18, lld, `llvm-objdump-18`, Make, Python 3 and [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk). Firmware 14.23 needs SDK commit `dfcd88c` or newer; the build stops with an error if the SDK does not support it.

```sh
git clone https://github.com/ps5-payload-dev/sdk
make -C sdk DESTDIR=/opt/ps5-payload-sdk install

make payloads PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk
make send PS5_HOST=<console-ip>
```

| Payload | Source | Purpose |
|---|---|---|
| `re3coop.elf` | `payload/loader.c` | The co-op. Stays active until the game is closed |
| `re3dump.elf` | `payload/tdb_dump.c` | Read-only. Checks the build and saves its type database to `/data/re3core/tdb_live.bin` |
| `re3hook.elf` | `payload/hook_probe.c` | Hooks one harmless function for a few seconds, counts its calls and restores it |

On an untested firmware, run `re3dump.elf` first, then `re3hook.elf`, and only then `re3coop.elf`.

Extra scripts in `/data/re3core/mod/*.lua` on the console are loaded before the co-op, in alphabetical order. They can use `sdk`, `re`, `json`, `log`, `draw` and `imgui` as in REFramework.

## Tests without the game

```sh
make test                       # the type database reader. GCC, Make and Python 3
make test-lua LUA_BIN=lua5.4    # the scripts against pretend objects. A Lua 5.4 interpreter
make test-ctx                   # the context switch (ingame/ctx.c). GCC
```

These run on every push. No console, SDK or game files are needed.

## Tests with your own copy of the game

```sh
export EBOOT=/path/to/eboot.bin          # decrypted, supported build
make test-hook

export LIVE=/path/to/tdb_live.bin        # saved by re3dump.elf
export WRAPPERS=/path/to/wrappers.bin
make build/re3list && build/re3list $LIVE > listing.txt
export FIXED=$(python3 tests/sim_setup.py listing.txt)
export WEAPONS=$(python3 tests/sim_setup.py listing.txt weapons)
export PLAYABLE=$(python3 tests/sim_setup.py listing.txt playable)
make test-game WAIT=18
```

- `test-game` loads the same core binary that goes to the console into a simulated game. It cannot show what the real game draws or how a character reacts.
- `listing.txt` has every type, method and field of the game. `sim_setup.py` picks from it what the methods of the simulated game return.
- `wrappers.bin` holds the 6090 invocation wrapper pointers found at executable+0x6ca0010, relocated to base 0.
- `tests/test_relocate.py` compares relocated function starts with capstone's disassembly.

None of these files may be committed or attached to an issue: they are part of the game.

## Fixed addresses

They live in `payload/game_version.h`, `ingame/game.c` and `ingame/hook.c`. There is almost no free space next to the game's code, so hooks jump through a pointer (`FF 25`). The pointers sit in the zeroed tail of the data segment and the relocated function starts in the runtime's own memory. Sixteen nearby slots serve functions that cannot be moved far.

The payload never reads code from an encrypted game: it first checks the installed file, and stops if it is not the supported build. Never bypass that check: a wrong address crashes the game, and reading the code of an encrypted copy can hang the console.
