/* Test of ingame/ctx.c on a PC: the hook entries, the swap of ranges and nested calls. */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "../ingame/ctx.h"
#include "lauxlib.h"
#include "lualib.h"
static Arena *A; static HookSlot *slots; static int bad;
#define CHECK(c, ...) do { bool ok_ = (c); printf("%s ", ok_ ? "OK " : "FAIL"); printf(__VA_ARGS__); puts(""); bad += !ok_; } while (0)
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
/* like the jump the payload writes: r11 = slot; jmp [r11] */
static uint64_t call(HookSlot *s, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e, uint64_t f) {
    uint64_t r; register uint64_t r8 __asm__("r8") = e, r9 __asm__("r9") = f, r11 __asm__("r11") = (uintptr_t)s;
    __asm__ volatile("movq %%rsp,%%rbx\n andq $-16,%%rsp\n callq *(%%r11)\n movq %%rbx,%%rsp" : "=a"(r), "+D"(a), "+S"(b), "+d"(c), "+c"(d), "+r"(r8), "+r"(r9), "+r"(r11) : : "rbx", "r10", "memory", "cc",
                     "xmm0", "xmm1", "xmm2", "xmm3", "xmm4", "xmm5", "xmm6", "xmm7");
    return r;
}
static void run(lua_State *L, const char *s) { if (luaL_dostring(L, s)) { printf("FAIL lua: %s\n", lua_tostring(L, -1)); bad++; lua_pop(L, 1); } }
static Obj mine, other; static volatile int go_on;
static void *foreign(void *p) { (void)p; while (go_on == 1) call(&slots[0], 1, 2, (uintptr_t)&other, 4, 5, 6); return NULL; }
/* like the animation: both players at once, each on a thread, reading several times what player 2 has of their own */
static volatile int wrong; static uint64_t own_value; static HookSlot *third;
static uint64_t slow(uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e, uint64_t f) {
    uint64_t want = b == (uintptr_t)&mine ? own_value : 1; (void)d; (void)e; (void)f;
    for (int i = 0; i < 40; i++) if (*(volatile uint64_t *)&live[0] != want) wrong++;
    if (c == 9) call(third, a, (uintptr_t)&other, 3, 4, 5, 6);
    if (c == 8) { go_on = 4; while (go_on == 4) usleep(200); }
    return a + 7;
}
static void *stuck(void *p) { (void)p; call(third, 1, (uintptr_t)&other, 8, 4, 5, 6); return NULL; }      /* has the turn and does not finish */
static long stat(lua_State *L, int i) { lua_settop(L, 0); long n = luaL_dostring(L, "return __ctx.stats()") ? -1 : (long)lua_tointeger(L, i); lua_settop(L, 0); return n; }
static void *player1(void *p) { (void)p; while (go_on == 2) if (call(third, 1, (uintptr_t)&other, 3, 4, 5, 6) != 8) wrong++; return NULL; }
int main(void) {
    A = aligned_alloc(4096, A_HEAP); memset(A, 0, A_HEAP); A->base = 0x400000; slots = (HookSlot *)((uint8_t *)A + A_HOOKS);
    ctx_init(A);
    lua_State *L = luaL_newstate(); luaL_openlibs(L); ctx_lua(L);
    uint64_t gm = 0x7000001230, gn = 0x7000005230; mine.go = gm; other.go = gn; again_obj = &mine;
    char s[600];
    snprintf(s, sizeof s, "h0 = __ctx.hook(0x500000, 0) h1 = __ctx.hook(0x500100, 1) h2 = __ctx.hook(0x500200, 2) assert(h0 == 0 and h1 == 1 and h2 == 2) assert(__ctx.hook(0x500100, 1) == 1)"
        " sh = __ctx.range(%lld, 24)", (long long)(uintptr_t)live); run(L, s);
    CHECK(A->hooks == 3 && slots[0].fn == 0x500000 + 0x400000 - 0x400000 && slots[0].state == H_NEW, "three hooks requested (%u)", A->hooks);
    for (int i = 0; i < 3; i++) slots[i].tramp = (uintptr_t)target;
    again = &slots[0];
    uint64_t r = call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6);
    CHECK(r == 1001 && seen[0] == 1, "off: goes straight on");
    snprintf(s, sizeof s, "__ctx.owner(%lld, true) __ctx.set(sh, 'q', 101, 102, 103) __ctx.on(true)", (long long)gm); run(L, s);
    r = call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6);
    CHECK(r == 1001 && seen[0] == 101 && seen[2] == 103 && live[0] == 1 && live[2] == 3, "player 2's object in rdx: sees its own, and then it comes back");
    CHECK(args[0] == 1 && args[1] == 2 && args[2] == (uintptr_t)&mine && args[3] == 4 && args[4] == 5 && args[5] == 6, "arguments untouched");
    r = call(&slots[0], 1, 2, (uintptr_t)&other, 4, 5, 6);
    CHECK(r == 1001 && seen[0] == 1 && args[3] == 4 && args[4] == 5 && args[5] == 6, "somebody else's object: nothing changes");
    r = call(&slots[1], (uintptr_t)&mine, 2, 3, 4, 5, 6); CHECK(seen[0] == 101 && args[0] == (uintptr_t)&mine, "object in rdi");
    r = call(&slots[2], 9, (uintptr_t)&mine, 3, 4, 5, 6); CHECK(seen[0] == 101 && args[1] == (uintptr_t)&mine && args[2] == 3, "object in rsi");
    call(&slots[0], 1, 2, 0, 4, 5, 6); CHECK(seen[0] == 1, "no object: does not crash");
    Obj none = {0}; call(&slots[0], 1, 2, (uintptr_t)&none, 4, 5, 6); CHECK(seen[0] == 1, "no GameObject: does not crash");
    deep = 1; call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(seen[0] == 101 && live[0] == 1, "nested calls: a single swap");
    again_obj = &other; deep = 1; call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(live[0] == 1 && ctx_owns((uintptr_t)&mine) && !ctx_owns((uintptr_t)&other), "nested with another object");
    run(L, "local a, m, o, z, c = __ctx.stats() assert(a == 5 and m == 0 and o == 1 and z == 1 and c == 0, a .. ' ' .. m)");
    snprintf(s, sizeof s, "local v = __ctx.run(function(x) assert(__ctx.inside()) __ctx.set(%lld, 'q', 777) return __ctx.get(%lld, 'q') + x end, 1) assert(v == 778, v) assert(not __ctx.inside())"
        " assert(__ctx.get(sh, 'q') == 777) assert(not pcall(__ctx.run, function() error('x') end)) assert(__ctx.get(%lld, 'q') == 1)", (long long)(uintptr_t)live, (long long)(uintptr_t)live, (long long)(uintptr_t)live); run(L, s);
    CHECK(live[0] == 1, "run: what is written inside stays in the copy");
    snprintf(s, sizeof s, "__ctx.set(sh, 'f', 1.5, -2) assert(__ctx.get(sh + 4, 'f') == -2.0) __ctx.set(sh + 8, 'b', 255) assert(__ctx.get(sh + 8, 'b') == 255) __ctx.set(sh + 8, 'i', -7) assert(__ctx.get(sh + 8, 'i') == -7)"
        " for i = 1, 300 do __ctx.owner(0x7100000000 + i * 1024 * 16, true) end assert(__ctx.owner(0, false) == 301) for i = 1, 300 do __ctx.owner(0x7100000000 + i * 1024 * 16, false) end assert(__ctx.owner(0, false) == 1)"); run(L, s);
    call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(seen[1] != 2 && live[1] == 2, "still works after adding and removing 300");
    snprintf(s, sizeof s, "assert(__ctx.fresh(sh) == true and __ctx.get(sh, 'q') == 1 and __ctx.get(sh + 16, 'q') == 3) assert(__ctx.fresh(sh + 8) == nil)"
        " assert(not pcall(__ctx.run, function() __ctx.fresh(sh) end)) __ctx.set(sh, 'q', 101, 102, 103)"); run(L, s);
    CHECK(live[0] == 1 && live[2] == 3, "fresh: the copy starts again the same as the game's");
    pthread_t t; go_on = 1; pthread_create(&t, NULL, foreign, NULL);
    for (int k = 0; k < 8 && stat(L, 2) == 0; k++)       /* until both threads meet, which on a busy machine may take a while */
        for (int i = 0; i < 300000; i++) { call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); if (live[0] != 1) { bad++; puts("FAIL it stayed swapped"); break; } }
    go_on = 0; pthread_join(t, NULL);
    run(L, "local a, m = __ctx.stats() print('  entries ' .. a .. ', mixed with another thread ' .. m) assert(m > 0)");
    run(L, "h3 = __ctx.hook(0x500300, 3) assert(h3 == 3) __ctx.set(sh, 'q', 555) before = select(2, __ctx.stats())"); third = &slots[3]; third->tramp = (uintptr_t)slow; own_value = 555;
    const uint64_t usual = ctx_long; ctx_long = 20000000000ull;      /* a busy machine may stop either of them for a while: here nobody gives up */
    go_on = 2; pthread_create(&t, NULL, player1, NULL);
    for (int i = 0; i < 200000; i++) if (call(third, 1, (uintptr_t)&mine, 3, 4, 5, 6) != 8) wrong++;
    go_on = 0; pthread_join(t, NULL);
    CHECK(!wrong && live[0] == 1, "taking turns: neither player reads what is the other's (%d times wrong)", wrong);
    run(L, "local _, m, _, _, c, n, w, l = __ctx.stats() print('  turns ' .. n .. ', waited ' .. w .. ', given up ' .. l) assert(m == before and c == 0 and n == 200000 and l == 0)");
    r = call(third, 1, (uintptr_t)&mine, 9, 4, 5, 6); CHECK(r == 8 && live[0] == 1, "a turn inside another does not get stuck");
    ctx_long = usual;
    uint64_t took[7] = {0};
    pthread_create(&t, NULL, stuck, NULL); while (go_on != 4) usleep(100);
    for (int i = 0; i < 6; i++) { uint64_t t0 = __builtin_ia32_rdtsc(); call(third, 1, (uintptr_t)&mine, 3, 4, 5, 6); took[i] = __builtin_ia32_rdtsc() - t0; }
    CHECK(go_on == 4 && stat(L, 8) == 6 && live[0] == 1, "a turn that does not end: nobody waits for ever (%ld given up)", stat(L, 8));
    CHECK(took[0] > usual && took[4] > usual && took[5] > 3000000 && took[5] < took[4], "five long waits and then a short one (%.0f and %.0f million ticks)", took[4] / 1e6, took[5] / 1e6);
    go_on = 0; pthread_join(t, NULL);
    r = call(third, 1, (uintptr_t)&mine, 3, 4, 5, 6); CHECK(r == 8 && live[0] == 1 && stat(L, 8) == 6, "and once it ends there are turns again");
    ctx_long = 20000000000ull; long w0 = stat(L, 7), g0 = stat(L, 8);
    go_on = 2; pthread_create(&t, NULL, player1, NULL);
    for (int k = 0; k < 8 && stat(L, 7) - w0 < 1024; k++) for (int i = 0; i < 50000; i++) call(third, 1, (uintptr_t)&mine, 3, 4, 5, 6);
    go_on = 0; pthread_join(t, NULL);
    ctx_long = usual;
    if (stat(L, 7) - w0 >= 1024 && stat(L, 8) - g0 <= 1) {     /* only if there were enough of them, and on a machine that is not too busy */
        pthread_create(&t, NULL, stuck, NULL); while (go_on != 4) usleep(100);
        uint64_t t0 = __builtin_ia32_rdtsc(); call(third, 1, (uintptr_t)&mine, 3, 4, 5, 6); took[6] = __builtin_ia32_rdtsc() - t0;
        CHECK(took[6] > usual, "after enough turns that end well the wait is long again (%.0f million ticks)", took[6] / 1e6);
        go_on = 0; pthread_join(t, NULL);
    } else puts("  (this machine is too busy to see whether the wait is long again)");
    run(L, "__ctx.on(false)"); call(&slots[0], 1, 2, (uintptr_t)&mine, 4, 5, 6); CHECK(seen[0] == 1, "off again");
    CHECK(call(third, 1, (uintptr_t)&other, 3, 4, 5, 6) == 8, "off: no turns, it goes straight on");
    run(L, "__ctx.on(true)"); ctx_enter(); CHECK(live[0] != 1, "inside"); ctx_panic(); CHECK(live[0] == 1, "after a crash the game's data comes back"); ctx_leave(); CHECK(live[0] == 1, "and it is not swapped again");
    printf("%d failures\n", bad); return bad != 0;
}
