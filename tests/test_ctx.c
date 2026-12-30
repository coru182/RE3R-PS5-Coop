/* Prueba de ingame/ctx.c en la PC: las entradas de los hooks, el intercambio de zonas y las llamadas anidadas. */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../ingame/ctx.h"
#include "lauxlib.h"
#include "lualib.h"
static Arena *A; static HookSlot *slots; static int bad;
#define CHECK(c, ...) do { bool ok_ = (c); printf("%s ", ok_ ? "OK " : "MAL"); printf(__VA_ARGS__); puts(""); bad += !ok_; } while (0)
typedef struct { uint64_t vt, rc, go, data; } Obj;
static uint64_t live[4] __attribute__((aligned(16))) = {1, 2, 3, 4};
static uint64_t seen[4], args[6]; static int deep; static HookSlot *again; static Obj *again_obj;
static uint64_t call(HookSlot *s, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e, uint64_t f);
static uint64_t target(uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e, uint64_t f) {
    uint64_t v[6] = {a, b, c, d, e, f}; memcpy(args, v, sizeof v); memcpy(seen, live, sizeof seen);
    if (deep) { deep--; call(again, 11, 22, (uint64_t)(uintptr_t)again_obj, 44, 55, 66); memcpy(seen, live, sizeof seen); }
    live[3]++;
    return a + 1000;
}
/* como el salto que pone el payload: r11 = casilla; jmp [r11] */
static uint64_t call(HookSlot *s, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e, uint64_t f) {
    uint64_t r; register uint64_t r8 __asm__("r8") = e, r9 __asm__("r9") = f, r11 __asm__("r11") = (uintptr_t)s;
    __asm__ volatile("movq %%rsp,%%rbx\n andq $-16,%%rsp\n callq *(%%r11)\n movq %%rbx,%%rsp" : "=a"(r), "+D"(a), "+S"(b), "+d"(c), "+c"(d), "+r"(r8), "+r"(r9), "+r"(r11) : : "rbx", "r10", "memory", "cc",
                     "xmm0", "xmm1", "xmm2", "xmm3", "xmm4", "xmm5", "xmm6", "xmm7");
    return r;
}
static void run(lua_State *L, const char *s) { if (luaL_dostring(L, s)) { printf("MAL lua: %s\n", lua_tostring(L, -1)); bad++; lua_pop(L, 1); } }
static Obj mine, other; static volatile int go_on;
static void *foreign(void *p) { (void)p; while (go_on == 1) call(&slots[0], 1, 2, (uintptr_t)&other, 4, 5, 6); return NULL; }
int main(void) {
    A = aligned_alloc(4096, A_HEAP); memset(A, 0, A_HEAP); A->base = 0x400000; slots = (HookSlot *)((uint8_t *)A + A_HOOKS);
    ctx_init(A);
    lua_State *L = luaL_newstate(); luaL_openlibs(L); ctx_lua(L);
    uint64_t gm = 0x7000001230, gn = 0x7000005230; mine.go = gm; other.go = gn; again_obj = &mine;
    char s[600];
    snprintf(s, sizeof s, "h0 = __ctx.hook(0x500000, 0) h1 = __ctx.hook(0x500100, 1) h2 = __ctx.hook(0x500200, 2) assert(h0 == 0 and h1 == 1 and h2 == 2) assert(__ctx.hook(0x500100, 1) == 1)"
        " sh = __ctx.range(%lld, 24)", (long long)(uintptr_t)live); run(L, s);
    CHECK(A->hooks == 3 && slots[0].fn == 0x500000 + 0x400000 - 0x400000 && slots[0].state == H_NEW, "tres hooks pedidos (%u)", A->hooks);
    for (int i = 0; i < 3; i++) slots[i].tramp = (uintptr_t)target;
    again = &slots[0];
    uint64_t r = call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6);
    CHECK(r == 1001 && seen[0] == 1, "apagado: pasa de largo");
    snprintf(s, sizeof s, "__ctx.owner(%lld, true) __ctx.set(sh, 'q', 101, 102, 103) __ctx.on(true)", (long long)gm); run(L, s);
    r = call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6);
    CHECK(r == 1001 && seen[0] == 101 && seen[2] == 103 && live[0] == 1 && live[2] == 3, "objeto del jugador 2 en rdx: ve lo suyo y despues vuelve");
    CHECK(args[0] == 1 && args[1] == 2 && args[2] == (uintptr_t)&mine && args[3] == 4 && args[4] == 5 && args[5] == 6, "argumentos intactos");
    r = call(&slots[0], 1, 2, (uintptr_t)&other, 4, 5, 6);
    CHECK(r == 1001 && seen[0] == 1 && args[3] == 4 && args[4] == 5 && args[5] == 6, "objeto de otro: nada cambia");
    r = call(&slots[1], (uintptr_t)&mine, 2, 3, 4, 5, 6); CHECK(seen[0] == 101 && args[0] == (uintptr_t)&mine, "objeto en rdi");
    r = call(&slots[2], 9, (uintptr_t)&mine, 3, 4, 5, 6); CHECK(seen[0] == 101 && args[1] == (uintptr_t)&mine && args[2] == 3, "objeto en rsi");
    call(&slots[0], 1, 2, 0, 4, 5, 6); CHECK(seen[0] == 1, "sin objeto no se cae");
    Obj none = {0}; call(&slots[0], 1, 2, (uintptr_t)&none, 4, 5, 6); CHECK(seen[0] == 1, "sin GameObject no se cae");
    deep = 1; call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(seen[0] == 101 && live[0] == 1, "llamadas anidadas: un solo cambio");
    again_obj = &other; deep = 1; call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(live[0] == 1 && ctx_owns((uintptr_t)&mine) && !ctx_owns((uintptr_t)&other), "anidada con otro objeto");
    run(L, "local a, m, o, z, c = __ctx.stats() assert(a == 5 and m == 0 and o == 1 and z == 1 and c == 0, a .. ' ' .. m)");
    snprintf(s, sizeof s, "local v = __ctx.run(function(x) assert(__ctx.inside()) __ctx.set(%lld, 'q', 777) return __ctx.get(%lld, 'q') + x end, 1) assert(v == 778, v) assert(not __ctx.inside())"
        " assert(__ctx.get(sh, 'q') == 777) assert(not pcall(__ctx.run, function() error('x') end)) assert(__ctx.get(%lld, 'q') == 1)", (long long)(uintptr_t)live, (long long)(uintptr_t)live, (long long)(uintptr_t)live); run(L, s);
    CHECK(live[0] == 1, "run: lo que se escribe adentro queda en la copia");
    snprintf(s, sizeof s, "__ctx.set(sh, 'f', 1.5, -2) assert(__ctx.get(sh + 4, 'f') == -2.0) __ctx.set(sh + 8, 'b', 255) assert(__ctx.get(sh + 8, 'b') == 255) __ctx.set(sh + 8, 'i', -7) assert(__ctx.get(sh + 8, 'i') == -7)"
        " for i = 1, 300 do __ctx.owner(0x7100000000 + i * 1024 * 16, true) end assert(__ctx.owner(0, false) == 301) for i = 1, 300 do __ctx.owner(0x7100000000 + i * 1024 * 16, false) end assert(__ctx.owner(0, false) == 1)"); run(L, s);
    call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(seen[1] != 2 && live[1] == 2, "sigue andando despues de 300 altas y bajas");
    snprintf(s, sizeof s, "assert(__ctx.fresh(sh) == true and __ctx.get(sh, 'q') == 1 and __ctx.get(sh + 16, 'q') == 3) assert(__ctx.fresh(sh + 8) == nil)"
        " assert(not pcall(__ctx.run, function() __ctx.fresh(sh) end)) __ctx.set(sh, 'q', 101, 102, 103)"); run(L, s);
    CHECK(live[0] == 1 && live[2] == 3, "fresh: la copia vuelve a empezar igual a la del juego");
    pthread_t t; go_on = 1; pthread_create(&t, NULL, foreign, NULL);
    for (int i = 0; i < 300000; i++) { call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); if (live[0] != 1) { bad++; puts("MAL quedo cambiado"); break; } }
    go_on = 0; pthread_join(t, NULL);
    run(L, "local a, m = __ctx.stats() print('    entradas ' .. a .. ', cruces con otro hilo ' .. m) assert(m > 0)");
    run(L, "__ctx.on(false)"); call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(seen[0] == 1, "apagado otra vez");
    run(L, "__ctx.on(true)"); ctx_enter(); CHECK(live[0] != 1, "adentro"); ctx_panic(); CHECK(live[0] == 1, "ante una falla vuelve lo del juego"); ctx_leave(); CHECK(live[0] == 1, "y no se vuelve a cambiar");
    printf("%d fallas\n", bad); return bad != 0;
}
