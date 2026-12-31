# RE3R-PS5-Coop
#
#   make test        PC build + test suite (no console, no game files)
#   make test-lua    the scripts against pretend objects (needs a Lua 5.4 interpreter)
#   make test-ctx    the context switch of the playable character (needs GCC)
#   make test-game   the mod inside the simulated game (needs the PS5 SDK and your own copy of the game)
#   make payloads    PS5 payloads (needs the PS5 SDK)

CC              ?= gcc
OBJDUMP         ?= llvm-objdump-18
LUA_BIN         ?= lua
PS5_PAYLOAD_SDK ?= /opt/ps5-payload-sdk
PS5_CC          := $(PS5_PAYLOAD_SDK)/bin/prospero-clang
PS5_HOST        ?= ps5
PS5_PORT        ?= 9021
WAIT            ?= 80

LUA_DIR := third_party/lua
CFLAGS  ?= -O2 -g
CFLAGS  += -std=c11 -D_GNU_SOURCE -Wall -Wextra -Icore -I$(LUA_DIR) -Ipayload
LUA     := $(filter-out $(addprefix $(LUA_DIR)/,lua.c luac.c onelua.c ltests.c),$(wildcard $(LUA_DIR)/*.c))
HEADERS := $(wildcard core/*.h host/*.h payload/*.h)
OBJ     := $(patsubst %.c,build/%.o,core/tdb.c core/recore.c host/image.c host/main.c $(LUA)) build/prelude.o

.PHONY: all test test-lua test-ctx test-hook test-game payloads send clean
.DELETE_ON_ERROR:
all: re3host

# ---- PC -------------------------------------------------------------------
re3host: $(OBJ)
	$(CC) $(CFLAGS) -o $@ $^ -lm
build/%.o: %.c $(HEADERS)
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c -o $@ $<
build/prelude.c: core/prelude.lua
	@mkdir -p build
	python3 -c "d=open('core/prelude.lua','rb').read();print('#include <stddef.h>\nconst char recore_prelude[]={'+','.join(map(str,d))+',0};\nconst size_t recore_prelude_len=%d;'%len(d))" > $@
build/prelude.o: build/prelude.c
	$(CC) $(CFLAGS) -c -o $@ $<

# The console programs, running against a simulated game.
build/re3dump_pc: payload/tdb_dump.c payload/plat_pc.c core/tdb.c host/image.c $(HEADERS)
	@mkdir -p build
	$(CC) $(CFLAGS) -Ihost -o $@ $(filter %.c,$^)
re3hook_pc: payload/hook_probe.c tests/sim_hook.c $(HEADERS)
	$(CC) $(CFLAGS) -o $@ $(filter %.c,$^) -lpthread

build/re3list: host/list.c core/tdb.c $(HEADERS)
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ $(filter %.c,$^)
# Where everything is in another build of RE3, written the way payload/game_version.h has it.
build/re3build: host/build.c core/tdb.c $(HEADERS)
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ $(filter %.c,$^)
build/relocate_pc: tests/relocate.c payload/relocate.h
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ $<

test: re3host build/re3dump_pc build/re3build
	python3 tests/test_core.py
	python3 tests/test_build.py
test-lua:
	$(LUA_BIN) tests/test_session.lua
	$(LUA_BIN) tests/test_menu.lua
	$(LUA_BIN) tests/test_parts.lua ingame/coop.lua
	$(LUA_BIN) tests/test_pieces.lua
	$(LUA_BIN) tests/test_bag.lua
	$(LUA_BIN) tests/test_give.lua
	$(LUA_BIN) tests/test_box.lua
	$(LUA_BIN) tests/test_camera.lua
	$(LUA_BIN) tests/test_names.lua
	$(LUA_BIN) tests/test_playable.lua
	$(LUA_BIN) tests/test_report.lua
test-ctx: tests/test_ctx.c ingame/ctx.c $(wildcard ingame/*.h)
	@mkdir -p build
	$(CC) -O1 -g -std=gnu11 -Wall -Icore -Iingame -I$(LUA_DIR) -o build/test_ctx tests/test_ctx.c ingame/ctx.c $(LUA) -lm -lpthread -ldl
	build/test_ctx
test-hook: re3hook_pc
	python3 tests/test_hook.py

# ---- core that runs inside the game ---------------------------------------
# Always built with the PS5 SDK; the simulator loads the very same binary.
CORE_FLAGS := -c -O2 -fPIC -march=x86-64-v2 -fvisibility=hidden -fno-stack-protector -Wall \
              -Icore -I$(LUA_DIR) -Iingame -D_GNU_SOURCE -DNDEBUG
CORE_SRC   := $(filter-out $(addprefix $(LUA_DIR)/,liolib.c loadlib.c linit.c),$(LUA)) \
              core/tdb.c core/recore.c ingame/ingame.c ingame/game.c ingame/hook.c ingame/ctx.c build/prelude.c
build/ingame.so: $(CORE_SRC) ingame/runtime.c $(wildcard core/*.h ingame/*.h)
	@mkdir -p build/ig
	@for f in $(CORE_SRC); do $(PS5_CC) $(CORE_FLAGS) $$f -o build/ig/$$(basename $$f .c).o || exit 1; done
	$(PS5_CC) $(CORE_FLAGS) -fno-builtin ingame/runtime.c -o build/ig/runtime.o
	ld.lld -shared -Bsymbolic -z norelro -z now -e core_frame -o $@ build/ig/*.o

LOADER_SRC := payload/loader.c core/tdb.c payload/blob.S ingame/bridge.S
LOADER_DEP := build/ingame.so $(wildcard ingame/*.lua payload/*.h ingame/*.h core/*.h)
SIM_FLAGS  := -DDETACH=1 -DNO_BLACK_BOX -Ihost -Iingame
re3coop_pc: tests/sim_lua.c tests/sim_types.h host/image.c $(LOADER_SRC) $(LOADER_DEP)
	$(CC) $(CFLAGS) -DWAIT_S=$(WAIT) $(SIM_FLAGS) -o $@ $(LOADER_SRC) tests/sim_lua.c host/image.c -lpthread -lm -ldl
# With an empty list of builds, to see what it does with a version of RE3 that is new to it.
build/re3coop_new_pc: tests/sim_lua.c tests/sim_types.h host/image.c $(LOADER_SRC) $(LOADER_DEP)
	$(CC) $(CFLAGS) -DWAIT_S=$(WAIT) -DNKNOWN=0 $(SIM_FLAGS) -o $@ $(LOADER_SRC) tests/sim_lua.c host/image.c -lpthread -lm -ldl
test-game: re3coop_pc build/re3coop_new_pc
	python3 tests/test_coop.py

# ---- PS5 payloads ---------------------------------------------------------
PS5_FLAGS := -std=gnu11 -O2 -Wall -Wextra -Icore -Ipayload -Iingame
# Older SDKs build fine but do not know this firmware: fail instead of shipping that payload.
CHECK_SDK = @$(OBJDUMP) -d $@ --no-show-raw-insn | grep -q '0x14230000' || { echo "ERROR: this SDK does not support firmware 14.23, use a newer one"; exit 1; }

payloads: re3coop.elf re3hook.elf re3dump.elf
re3coop.elf: $(LOADER_SRC) payload/plat_ps5.c $(LOADER_DEP)
	$(PS5_CC) $(PS5_FLAGS) -o $@ $(LOADER_SRC) payload/plat_ps5.c
	$(CHECK_SDK)
re3hook.elf: payload/hook_probe.c payload/plat_ps5.c $(HEADERS)
	$(PS5_CC) $(PS5_FLAGS) -o $@ $(filter %.c,$^)
	$(CHECK_SDK)
re3dump.elf: payload/tdb_dump.c payload/plat_ps5.c core/tdb.c $(HEADERS)
	$(PS5_CC) $(PS5_FLAGS) -o $@ $(filter %.c,$^)
	$(CHECK_SDK)

send: re3coop.elf
	nc -w 3 $(PS5_HOST) $(PS5_PORT) < re3coop.elf

clean:
	rm -rf build re3host re3viva_pc re3hook_pc re3coop_pc
