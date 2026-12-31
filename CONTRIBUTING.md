# Contributing

## Reports

They are what this version needs the most. [Reporting a problem](README.md#reporting-a-problem) says how to mark the moment in which something goes wrong and which file to send. One issue for each problem, in English or in Spanish.

If the payload says that your version of the game is new to it, or that it is not supported, there is a form for that too: [New issue](../../issues/new/choose).

## Code

- [How it works](docs/how-it-works.md) is a short tour, [Building](docs/building.md) has the build and the tests, and the [design notes](docs/notes.md) say why each thing is done the way it is. Read the part you are going to touch: most of what looks odd is there because something else crashed.
- Before a pull request, run `make test test-ctx` and `make test-lua LUA_BIN=lua5.4`. They need neither a console nor the game. If you have your own copy of the game, `make test-game` too.
- Say what you tried on a console and what you did not, with the model and the firmware. A change that has never been on a console is welcome, as long as it says so.
- Everything the players read goes in English and in Spanish: `C.T("english", "castellano")`.
- Whatever player 2 gets should look and behave like what the game gives player 1. If the game already has an animation, a sound or a piece of interface for it, use that one.

## What cannot be in this repository

- Files of the game, or anything taken out of it: `eboot.bin`, memory snapshots, textures, sounds.
- Code or files of other mods, unless their author has allowed it in writing. Say where it is allowed.
- Anything that removes the build check.

By contributing you agree that your work is published under [GPL-3.0](LICENSE).
