/* The game's code for a player always asks for "the" controller, "the" camera and "the" character.
 * While a component of player 2 (or a mechanism they are using) runs, that data is changed for their own;
 * when it ends, player 1's comes back. It is only a few bytes: each range has its copy for player 2, and
 * the two are swapped.
 * Components are recognised by their GameObject (field +0x10), which has to be in the table of owners. */
#include "ctx.h"
#include <stdint.h>
#include <string.h>
#include "lauxlib.h"

enum { OWN = 1024, RANGES = 48, SHADOW = 8192 };
static Arena *A;
static bool can_read(uint64_t a, size_t n) { return a >= 0x10000 && a + n < 0x800000000000ull; }
static uint64_t tab[2][OWN]; static int which;           /* the table not in use is built again, and then they are switched */
__attribute__((used)) static uint64_t *volatile ctx_owners;    /* NULL: apagado */
static uint64_t list[OWN / 2]; static uint32_t nlist;
static struct { uint64_t *at; uint32_t words, off; } rg[RANGES];
static uint64_t shadow[SHADOW / 8] __attribute__((aligned(64)));
static uint32_t nrg, used;
static volatile uint32_t lock, count;
__attribute__((used)) static volatile uint64_t ctx_thread;
__attribute__((used)) static volatile uint32_t ctx_mixed;
static volatile uint64_t entered;
static bool on;

static uint64_t self(void) { uint64_t v; __asm__("movq %%fs:0, %0" : "=r"(v)); return v; }
static void hold(void) { while (__atomic_exchange_n(&lock, 1, __ATOMIC_ACQUIRE)) __builtin_ia32_pause(); }
static void drop(void) { __atomic_store_n(&lock, 0, __ATOMIC_RELEASE); }
static void swap(void) {
    for (uint32_t i = 0; i < nrg; i++) {
        uint64_t *a = rg[i].at, *b = shadow + rg[i].off;
        for (uint32_t k = 0; k < rg[i].words; k++) { uint64_t v = a[k]; a[k] = b[k]; b[k] = v; }
    }
}
__attribute__((used)) void ctx_enter(void) {
    hold();
    if (!count++) { swap(); ctx_thread = self(); entered++; }
    drop();
}
__attribute__((used)) void ctx_leave(void) {
    hold();
    if (count && !--count) { ctx_thread = 0; swap(); }
    drop();
}
static volatile uint64_t turn; static volatile uint32_t turns, waits, late;
void ctx_panic(void) {
    hold();
    ctx_owners = NULL; on = false;
    if (count) { count = 0; ctx_thread = 0; swap(); }
    nrg = 0;
    __atomic_store_n(&turn, 0, __ATOMIC_RELEASE);
    drop();
}
static bool owns(const uint64_t *t, uint64_t go) {
    if (!t || !go) return false;
    for (uint32_t i = (uint32_t)(go >> 4) & (OWN - 1); t[i]; i = (i + 1) & (OWN - 1)) if (t[i] == go) return true;
    return false;
}
bool ctx_owns(uint64_t obj) {
    uint64_t go;
    if (!ctx_owners || !obj) return false;
    memcpy(&go, (void *)(uintptr_t)(obj + 0x10), 8);
    return owns(ctx_owners, go);
}

/* What the engine calls from its animation threads may run for both players at the same time. They take turns: otherwise player 1 could
 * read player 2's camera while it is in place. A turn lasts microseconds, but the system may stop whoever has it halfway, so the
 * wait is long (~40 ms). If it runs out five times something else is wrong, and then it is short (~2 ms), or it would show on every frame;
 * every 512 waits that end well one of those times is forgotten. */
enum { MINE = 1, TURN = 2, PATIENT = 5, SHORT = 3000000, FORGET = 512 };
uint64_t ctx_long = 64000000;
static volatile uint32_t spent;
__attribute__((used)) uint32_t ctx_turn(uint64_t obj) {
    uint64_t me = self(), t0 = __builtin_ia32_rdtsc(), z = 0; uint32_t r = 0;
    if (__atomic_load_n(&turn, __ATOMIC_ACQUIRE) != me) {
        bool waited = false; const uint64_t most = __atomic_load_n(&spent, __ATOMIC_RELAXED) < PATIENT ? ctx_long : SHORT;
        r = TURN;
        while (!__atomic_compare_exchange_n(&turn, &z, me, false, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED)) {
            z = 0; waited = true;
            __builtin_ia32_pause();
            if (__builtin_ia32_rdtsc() - t0 > most) { r = 0; __atomic_add_fetch(&late, 1, __ATOMIC_RELAXED); __atomic_add_fetch(&spent, 1, __ATOMIC_RELAXED); break; }
        }
        if (waited && !(__atomic_add_fetch(&waits, 1, __ATOMIC_RELAXED) % FORGET) && r && spent) __atomic_sub_fetch(&spent, 1, __ATOMIC_RELAXED);      /* only whoever has the turn takes away */
    }
    if (ctx_owns(obj)) { ctx_enter(); __atomic_add_fetch(&turns, 1, __ATOMIC_RELAXED); return r | MINE; }
    uint64_t in = ctx_thread;
    if (in && in != me) __atomic_add_fetch(&ctx_mixed, 1, __ATOMIC_RELAXED);
    return r;
}
__attribute__((used)) void ctx_done(uint32_t r) {
    if (r & MINE) ctx_leave();
    if (r & TURN) __atomic_store_n(&turn, 0, __ATOMIC_RELEASE);
}

/* Entries of the hooks. r11 = slot (+8: the original function). The object comes in rdx, rdi or rsi depending on the function.
 * If it is not player 2's, it goes straight on with the registers untouched. */
#define BODY \
    "testq %rax,%rax\n jz 9f\n movq 0x10(%rax),%rax\n testq %rax,%rax\n jz 9f\n" \
    "pushq %rcx\n movq %rax,%rcx\n shrq $4,%rcx\n" \
    "1: andl $1023,%ecx\n cmpq %rax,(%r10,%rcx,8)\n je 3f\n cmpq $0,(%r10,%rcx,8)\n je 2f\n incl %ecx\n jmp 1b\n" \
    "2: popq %rcx\n movq ctx_thread(%rip),%rax\n testq %rax,%rax\n jz 9f\n cmpq %fs:0,%rax\n je 9f\n lock incl ctx_mixed(%rip)\n" \
    "9: jmpq *8(%r11)\n" \
    "3: popq %rcx\n pushq %rbp\n movq %rsp,%rbp\n subq $96,%rsp\n" \
    "movq %rdi,(%rsp)\n movq %rsi,8(%rsp)\n movq %rdx,16(%rsp)\n movq %rcx,24(%rsp)\n movq %r8,32(%rsp)\n movq %r9,40(%rsp)\n movq %r11,48(%rsp)\n movups %xmm0,64(%rsp)\n movups %xmm1,80(%rsp)\n cld\n" \
    "callq ctx_enter\n" \
    "movq (%rsp),%rdi\n movq 8(%rsp),%rsi\n movq 16(%rsp),%rdx\n movq 24(%rsp),%rcx\n movq 32(%rsp),%r8\n movq 40(%rsp),%r9\n movq 48(%rsp),%r11\n movups 64(%rsp),%xmm0\n movups 80(%rsp),%xmm1\n" \
    "callq *8(%r11)\n" \
    "movq %rax,(%rsp)\n movq %rdx,8(%rsp)\n movups %xmm0,64(%rsp)\n movups %xmm1,80(%rsp)\n" \
    "callq ctx_leave\n" \
    "movq (%rsp),%rax\n movq 8(%rsp),%rdx\n movups 64(%rsp),%xmm0\n movups 80(%rsp),%xmm1\n movq %rbp,%rsp\n popq %rbp\n ret"
__attribute__((naked)) static void by_rdx(void) { __asm__("movq ctx_owners(%rip),%r10\n testq %r10,%r10\n jz 9f\n movq %rdx,%rax\n" BODY); }
__attribute__((naked)) static void by_rdi(void) { __asm__("movq ctx_owners(%rip),%r10\n testq %r10,%r10\n jz 9f\n movq %rdi,%rax\n" BODY); }
__attribute__((naked)) static void by_rsi(void) { __asm__("movq ctx_owners(%rip),%r10\n testq %r10,%r10\n jz 9f\n movq %rsi,%rax\n" BODY); }
/* The object in rsi, taking turns. */
__attribute__((naked)) static void by_turn(void) {
    __asm__(
        "movq ctx_owners(%rip),%r10\n testq %r10,%r10\n jz 9f\n pushq %rbp\n movq %rsp,%rbp\n subq $96,%rsp\n"
        "movq %rdi,(%rsp)\n movq %rsi,8(%rsp)\n movq %rdx,16(%rsp)\n movq %rcx,24(%rsp)\n movq %r8,32(%rsp)\n movq %r9,40(%rsp)\n movq %r11,48(%rsp)\n movups %xmm0,64(%rsp)\n movups %xmm1,80(%rsp)\n cld\n"
        "movq %rsi,%rdi\n callq ctx_turn\n movq %rax,56(%rsp)\n"
        "movq (%rsp),%rdi\n movq 8(%rsp),%rsi\n movq 16(%rsp),%rdx\n movq 24(%rsp),%rcx\n movq 32(%rsp),%r8\n movq 40(%rsp),%r9\n movq 48(%rsp),%r11\n movups 64(%rsp),%xmm0\n movups 80(%rsp),%xmm1\n"
        "callq *8(%r11)\n"
        "movq %rax,(%rsp)\n movq %rdx,8(%rsp)\n movups %xmm0,64(%rsp)\n movups %xmm1,80(%rsp)\n"
        "movq 56(%rsp),%rdi\n callq ctx_done\n"
        "movq (%rsp),%rax\n movq 8(%rsp),%rdx\n movups 64(%rsp),%xmm0\n movups 80(%rsp),%xmm1\n movq %rbp,%rsp\n popq %rbp\n ret\n"
        "9: jmpq *8(%r11)");
}

static HookSlot *slots(void) { return (HookSlot *)((uint8_t *)A + A_HOOKS); }
static uint64_t num(lua_State *L, int i) { return lua_islightuserdata(L, i) ? (uint64_t)(uintptr_t)lua_touserdata(L, i) : (uint64_t)luaL_checkinteger(L, i); }
/* hook(address, where): where = 0 rdx, 1 rdi, 2 rsi, 3 rsi taking turns. With 2, if the address already has a hook from Lua, that one does both things. */
static int l_hook(lua_State *L) {
    static void (*const e[4])(void) = {by_rdx, by_rdi, by_rsi, by_turn};
    uint64_t fn = num(L, 1); lua_Integer k = luaL_checkinteger(L, 2);
    HookSlot *s = slots(); uint32_t n = A->hooks;
    if (k < 0 || k > 3 || !fn) return luaL_error(L, "bad arguments for a context hook");
    if (fn < A->base) fn += A->base;
    for (uint32_t i = 0; i < n; i++) if (s[i].fn == fn) {
        if (s[i].entry == (uintptr_t)e[k]) { lua_pushinteger(L, i); return 1; }
        if (k != 2) return 0;
        s[i].pad[0] = 1; lua_pushinteger(L, i); return 1;
    }
    if (n == MAX_HOOKS) return 0;
    s[n].entry = (uintptr_t)e[k]; s[n].fn = fn; s[n].state = H_NEW;
    __atomic_store_n(&A->hooks, n + 1, __ATOMIC_RELEASE);
    lua_pushinteger(L, n); return 1;
}
static int l_state(lua_State *L) {                       /* state of a hook: 2 = in place */
    lua_Integer i = luaL_checkinteger(L, 1);
    lua_pushinteger(L, i >= 0 && i < (lua_Integer)A->hooks ? (lua_Integer)slots()[i].state : -1); return 1;
}
static void rebuild(void) {
    uint64_t *t = tab[which ^= 1];
    memset(t, 0, sizeof tab[0]);
    for (uint32_t k = 0; k < nlist; k++) { uint32_t i = (uint32_t)(list[k] >> 4) & (OWN - 1); while (t[i]) i = (i + 1) & (OWN - 1); t[i] = list[k]; }
    __atomic_store_n(&ctx_owners, on && nlist ? t : NULL, __ATOMIC_RELEASE);
}
/* owner(GameObject, true/false). Returns how many there are. */
static int l_owner(lua_State *L) {
    uint64_t go = num(L, 1); bool add = lua_toboolean(L, 2); uint32_t k = 0;
    while (k < nlist && list[k] != go) k++;
    if (add && go && k == nlist && nlist < OWN / 2) { list[nlist++] = go; rebuild(); }
    else if (!add && k < nlist) { list[k] = list[--nlist]; rebuild(); }
    lua_pushinteger(L, nlist); return 1;
}
static int l_on(lua_State *L) { on = lua_toboolean(L, 1); rebuild(); return 0; }
static int l_clear(lua_State *L) {                       /* clear(true): the owners too */
    if (count) return luaL_error(L, "clear inside the context");
    if (lua_toboolean(L, 1)) { nlist = 0; rebuild(); }
    nrg = used = 0; return 0;
}
/* range(address, bytes) -> address of player 2's copy, which starts the same as the game's */
static int l_range(lua_State *L) {
    uint64_t a = num(L, 1); lua_Integer n = luaL_checkinteger(L, 2);
    if (count) return luaL_error(L, "range inside the context");
    if (nrg == RANGES || n <= 0 || (n & 7) || (a & 7) || used + n > SHADOW || !can_read(a, (size_t)n)) return luaL_error(L, "invalid range");
    rg[nrg].at = (uint64_t *)(uintptr_t)a; rg[nrg].words = (uint32_t)n / 8; rg[nrg].off = used / 8;
    memcpy(shadow + used / 8, (void *)(uintptr_t)a, (size_t)n);
    lua_pushinteger(L, (lua_Integer)(uintptr_t)(shadow + used / 8));
    used += (uint32_t)n; __atomic_store_n(&nrg, nrg + 1, __ATOMIC_RELEASE);
    return 1;
}
/* fresh(copy): that range starts again the same as the game's */
static int l_fresh(lua_State *L) {
    uint64_t at = num(L, 1);
    if (count) return luaL_error(L, "fresh inside the context");
    for (uint32_t i = 0; i < nrg; i++) if ((uint64_t)(uintptr_t)(shadow + rg[i].off) == at) {
        memcpy(shadow + rg[i].off, rg[i].at, rg[i].words * 8);
        lua_pushboolean(L, 1); return 1;
    }
    return 0;
}
/* run(function, ...): runs it as if it were player 2 */
static int l_run(lua_State *L) {
    luaL_checktype(L, 1, LUA_TFUNCTION);
    if (!on) return luaL_error(L, "player 2's context is off");
    ctx_enter();
    int r = lua_pcall(L, lua_gettop(L) - 1, LUA_MULTRET, 0);
    ctx_leave();
    if (r) return lua_error(L);
    return lua_gettop(L);
}
static int l_inside(lua_State *L) { lua_pushboolean(L, ctx_thread == self()); return 1; }
static int l_stats(lua_State *L) {                       /* entries, mixed with another thread, owners, ranges, inside; and of the turns: player 2's, waits, given up */
    lua_pushinteger(L, (lua_Integer)entered); lua_pushinteger(L, ctx_mixed); lua_pushinteger(L, nlist); lua_pushinteger(L, nrg); lua_pushinteger(L, count);
    lua_pushinteger(L, turns); lua_pushinteger(L, waits); lua_pushinteger(L, late); return 8;
}
/* Game memory by address. Reading: nil if it cannot be read. */
static int l_get(lua_State *L) {
    uint64_t a = num(L, 1); const char *t = luaL_checkstring(L, 2); size_t n = t[0] == 'b' ? 1 : t[0] == 'q' ? 8 : 4;
    union { uint8_t b; int32_t i; float f; int64_t q; } v;
    if (!can_read(a, n)) return 0;
    memcpy(&v, (void *)(uintptr_t)a, n);
    if (t[0] == 'f') lua_pushnumber(L, v.f); else lua_pushinteger(L, t[0] == 'b' ? v.b : t[0] == 'q' ? v.q : v.i);
    return 1;
}
static int l_set(lua_State *L) {                         /* set(address, type, values...) one after the other */
    uint64_t a = num(L, 1); const char *t = luaL_checkstring(L, 2); size_t n = t[0] == 'b' ? 1 : t[0] == 'q' ? 8 : 4; int m = lua_gettop(L) - 2;
    if (m <= 0 || !can_read(a, n * (size_t)m)) return luaL_error(L, "direccion invalida");
    if (A->dry) return 0;
    for (int i = 0; i < m; i++) {
        union { uint8_t b; int32_t i; float f; uint64_t q; } v;
        if (t[0] == 'f') v.f = (float)luaL_checknumber(L, 3 + i); else if (t[0] == 'q') v.q = num(L, 3 + i); else if (t[0] == 'b') v.b = (uint8_t)luaL_checkinteger(L, 3 + i); else v.i = (int32_t)luaL_checkinteger(L, 3 + i);
        memcpy((void *)(uintptr_t)(a + n * (size_t)i), &v, n);
    }
    return 0;
}
void ctx_init(Arena *a) { A = a; }
void ctx_lua(lua_State *L) {
    static const luaL_Reg f[] = {{"hook", l_hook}, {"state", l_state}, {"owner", l_owner}, {"on", l_on}, {"clear", l_clear}, {"range", l_range}, {"fresh", l_fresh}, {"run", l_run},
        {"inside", l_inside}, {"stats", l_stats}, {"get", l_get}, {"set", l_set}, {NULL, NULL}};
    luaL_newlib(L, f); lua_setglobal(L, "__ctx");
}
