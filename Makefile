CC ?= gcc
ESPERA ?= 80
PS5_PAYLOAD_SDK ?= /opt/ps5-payload-sdk
CFLAGS ?= -O2 -g
CFLAGS += -std=c11 -D_GNU_SOURCE -Wall -Wextra -Icore -Ithird_party/lua -Ipayload
LUA := $(filter-out third_party/lua/lua.c third_party/lua/luac.c third_party/lua/onelua.c third_party/lua/ltests.c,$(wildcard third_party/lua/*.c))
OBJ := $(patsubst %.c,build/%.o,core/tdb.c core/recore.c host/image.c host/main.c $(LUA)) build/prelude.o

re3host: $(OBJ)
	$(CC) $(CFLAGS) -o $@ $^ -lm
build/%.o: %.c $(wildcard core/*.h host/*.h payload/*.h)
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c -o $@ $<
build/prelude.c: core/prelude.lua
	@mkdir -p build
	python3 -c "d=open('core/prelude.lua','rb').read();print('#include <stddef.h>\nconst char recore_prelude[]={'+','.join(map(str,d))+',0};\nconst size_t recore_prelude_len=%d;'%len(d))" > $@
build/prelude.o: build/prelude.c
	$(CC) $(CFLAGS) -c -o $@ $<
# Nucleo que va adentro del juego. Se compila siempre con el SDK de PS5 y sirve igual en el simulador.
IGF := -c -O2 -fPIC -march=x86-64-v2 -fvisibility=hidden -fno-stack-protector -Wall -Icore -Ithird_party/lua -Iingame -D_GNU_SOURCE -DNDEBUG
IGS := $(filter-out third_party/lua/liolib.c third_party/lua/loadlib.c third_party/lua/linit.c,$(LUA)) core/tdb.c core/recore.c ingame/ingame.c ingame/game.c ingame/hook.c ingame/ctx.c build/prelude.c
build/ingame.so: $(IGS) ingame/runtime.c $(wildcard core/*.h ingame/*.h)
	@mkdir -p build/ig
	for f in $(IGS); do $(PS5_PAYLOAD_SDK)/bin/prospero-clang $(IGF) $$f -o build/ig/$$(basename $$f .c).o || exit 1; done
	$(PS5_PAYLOAD_SDK)/bin/prospero-clang $(IGF) -fno-builtin ingame/runtime.c -o build/ig/runtime.o
	ld.lld -shared -Bsymbolic -z norelro -z now -e core_frame -o $@ build/ig/*.o
clean:
	rm -rf build re3host re3viva_pc re3hook_pc re3coop_pc
# --- RE3 ---
re3viva_pc: payload/viva3.c payload/plat_pc.c core/tdb.c host/image.c $(wildcard core/*.h host/*.h payload/*.h)
	$(CC) $(CFLAGS) -Ihost -o $@ $(filter %.c,$^)
re3viva.elf: payload/viva3.c payload/plat_ps5.c core/tdb.c $(wildcard core/*.h payload/*.h)
	$(PS5_PAYLOAD_SDK)/bin/prospero-clang -std=gnu11 -O2 -Wall -Wextra -DDIR_CONSOLA='"/data/re3core"' -Icore -Ipayload -o $@ $(filter %.c,$^)
	@llvm-objdump-18 -d $@ --no-show-raw-insn | grep -q '0x14230000' || { echo "ERROR: SDK sin soporte para 14.23"; rm -f $@; exit 1; }
test3: re3viva_pc
	python3 tests/test3.py
re3hook_pc: payload/prueba3.c tests/sim_hook3.c $(wildcard payload/*.h)
	$(CC) $(CFLAGS) -o $@ $(filter %.c,$^) -lpthread
re3hook.elf: payload/prueba3.c payload/plat_ps5.c $(wildcard payload/*.h)
	$(PS5_PAYLOAD_SDK)/bin/prospero-clang -std=gnu11 -O2 -Wall -Wextra -DDIR_CONSOLA='"/data/re3core"' -Icore -Ipayload -o $@ $(filter %.c,$^)
	@llvm-objdump-18 -d $@ --no-show-raw-insn | grep -q '0x14230000' || { echo "ERROR: SDK sin soporte para 14.23"; rm -f $@; exit 1; }
test-hook3: re3hook_pc
	python3 tests/test_hook3.py
RL3 := payload/lua3.c payload/blob3.S ingame/bridge.S
RD3 := build/ingame.so ingame/coop3.lua ingame/antes3.lua ingame/dibujo.lua ingame/piezas.lua ingame/jugador.lua ingame/menu.lua ingame/session.lua $(wildcard payload/*.h ingame/*.h)
re3coop_pc: $(RL3) tests/sim_lua3.c host/image.c core/tdb.c $(RD3)
	$(CC) $(CFLAGS) -DWAIT_S=$(ESPERA) -DDETACH=1 -DSIN_CAJA_NEGRA -Ihost -Iingame -o $@ $(RL3) tests/sim_lua3.c host/image.c core/tdb.c -lpthread -lm -ldl
re3coop.elf: $(RL3) payload/plat_ps5.c $(RD3)
	$(PS5_PAYLOAD_SDK)/bin/prospero-clang -std=gnu11 -O2 -Wall -Wextra -DDIR_CONSOLA='"/data/re3core"' -Icore -Ipayload -Iingame -o $@ $(RL3) payload/plat_ps5.c
	@llvm-objdump-18 -d $@ --no-show-raw-insn | grep -q '0x14230000' || { echo "ERROR: SDK sin soporte para 14.23"; rm -f $@; exit 1; }
test-coop3: re3coop_pc
	python3 tests/test_coop3.py
test-ctx: tests/test_ctx.c ingame/ctx.c $(wildcard ingame/*.h)
	@mkdir -p build
	$(CC) -O1 -g -std=gnu11 -Wall -Icore -Iingame -Ithird_party/lua -o build/test_ctx tests/test_ctx.c ingame/ctx.c $(LUA) -lm -lpthread -ldl
	build/test_ctx
LUA_BIN ?= lua
test-pieces:
	$(LUA_BIN) tests/test_pieces.lua
test-bag:
	$(LUA_BIN) tests/test_bag.lua
test-aim3:
	$(LUA_BIN) tests/test_aim3.lua ingame/coop3.lua
test-menu:
	$(LUA_BIN) tests/test_menu.lua
test-session:
	$(LUA_BIN) tests/test_session.lua
.PHONY: clean test3 test-hook3 test-coop3 test-ctx test-aim3 test-pieces test-bag test-menu test-session
