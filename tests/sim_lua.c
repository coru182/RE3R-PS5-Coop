/* Simulated game for re3coop. A thread calls the function with known arguments and checks that
 * nothing changes: registers, xmm, stack. With EBOOT it loads the real game data.
 * With LIVE (tdb_live.bin) it runs real game functions on objects built here.
 * MODE: ok | hit | exception | noplayer | nomem | lowmem | other | dirty | nofunc */
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <ucontext.h>
#include "image.h"
#include "game_version.h"
#include "tdb.h"
static uint8_t *g;
static const char *mode = "ok";
static volatile unsigned long calls, bad, blows;
static void *m_mmap(void *a, size_t n, int p, int f, int fd, long o) {
    if (f != 0x1002 || fd != -1 || p != 3 || a) bad++;
    if (!strcmp(mode, "nomem") || (!strcmp(mode, "lowmem") && n > (16u << 20))) return MAP_FAILED;
    char *r = mmap(NULL, n + 0x4000, p, MAP_PRIVATE | MAP_ANONYMOUS, fd, o);   /* 16 KB pages like the console */
    return (void *)(((uintptr_t)r + 0x3fff) & ~0x3fffull);
}
/* ---- fake objects shaped like the real ones */
static uint64_t ctx[64], frame[16], mapped;
static uint8_t *types_at;
static void w64(uint64_t a, uint64_t v) { memcpy((void *)(uintptr_t)a, &v, 8); }
static uint64_t A(const void *p) { return (uint64_t)(uintptr_t)p; }
static uint64_t obj(uint32_t type, size_t n) { uint64_t *vt = calloc(4, 8), *o = calloc(1, n); vt[1] = A(types_at) + type * 0x50ull; o[0] = A(vt + 1); o[1] = 1; return A(o); }
static uint32_t *hp;
static uint64_t cond_slot, cond, hpc2, the_go;
#include "sim_types.h"
/* Engine parts: reference counter, thread context, resources and frame stages. */
static volatile long taken, given, res_made;
static uint8_t *entries;
static __thread void *my_ctx;
static void e_ref(uint64_t o) { int *r = (int *)(uintptr_t)(o + 8); if (__atomic_fetch_add(r, 0, 5) < 0) *r = 1; __atomic_fetch_add(r, 1, 5); __atomic_fetch_add(&taken, 1, 5); }
static void e_rel(uint64_t o) { int *r = (int *)(uintptr_t)(o + 8); if (__atomic_sub_fetch(r, 1, 5) < 0) { puts("OVER-RELEASED"); bad++; } __atomic_fetch_add(&given, 1, 5); }
static void *e_ctx(uint64_t vm, int k) { if (vm != 0x51D || k != -1) bad++; return my_ctx; }
static uint64_t e_res(uint64_t mgr, uint64_t info, const uint16_t *p) { if (mgr != 0x20000 || !info || !p[0]) bad++; res_made++; return A(calloc(1, 64)); }
static void e_res_ref(uint64_t r) { (void)r; }
static void jump(uint64_t off, void *to) { uint8_t c[12] = {0x48, 0xB8}; memcpy(c + 2, &to, 8); c[10] = 0xFF; c[11] = 0xE0; memcpy(g + off, c, 12); }
static volatile unsigned long moments;
static void e_throw(void *c) { uint64_t *f = ((uint64_t **)c)[10]; f[3] = obj(T_STR, 64); }
static int inside;
static uint16_t heap0[16];
static void e_begin(void *c) { (void)c; if (inside++) bad++; }
static void e_end(void *c) { if (--inside || ((int *)c)[0x1e] || ((int *)c)[0x1f]) bad++; }
static void e_locals(void *c) { (void)c; if (inside != 1) bad++; }
static void e_moment(void *e) { (void)e; moments++; }
static void engine(uint64_t app) {
    /* the game's wrapper table: filled in by the loader, so it is supplied separately */
    char fn[300]; snprintf(fn, sizeof fn, "%s/wrappers.bin", getenv("OUT"));
    FILE *ft = fopen(fn, "rb"); static uint64_t tb[6090];
    if (!ft || fread(tb, 8, 6090, ft) != 6090) { puts("wrappers.bin is missing"); _exit(96); }
    fclose(ft);
    for (uint64_t i = 1; i < 6090; i++) w64(A(g) + 0x6ca0010 + i * 8, tb[i] + A(g));
    jump(0x23103c0, e_ref); jump(0x2310810, e_rel); jump(0x23129f0, e_ctx); jump(0x233d370, e_res); jump(0x2339090, e_res_ref);
    jump(0x5e3cc60, memcpy); jump(0x2327580, e_throw); jump(0x2328f80, e_begin); jump(0x2328fe0, e_end); jump(0x2329b10, e_locals);
    w64(A(g) + 0x95809f0, 0x51D); w64(A(g) + 0x95809e8, 0x20000);
    for (uint8_t *p = g + 0x5e40000; p < g + 0x6b5c000; p++) if (!p[-1] && !strncmp((char *)p, "via.motion.MotionBankResource", 30)) { uint64_t *ti = calloc(12, 8), *l = calloc(4, 8); ti[4] = A(p); l[0] = l[1] = A(ti); w64(A(g) + 0x95c57c0, A(l)); w64(A(g) + 0x95c57c8, 2); break; }
    static const char *const n[] = {"UpdateBehavior", "UpdateMotion", "UpdateConstraintsBegin", "LateUpdateBehavior", "BeginRendering", "EndRendering"};
    jump(UPDATE_AT + 0x40, e_moment);
    entries = (uint8_t *)(uintptr_t)app + 0x6F8;
    for (int i = 0; i < 6; i++) {
        uint8_t *e = entries + (40 + i * 7) * 0xD0; char *s = NULL; size_t l = strlen(n[i]) + 1;
        for (uint8_t *p = g + 0x5e40000; p < g + 0x6b5c000 && !s; p++) if (p[-1] == 0 && !memcmp(p, n[i], l)) s = (char *)p;
        if (!s) { printf("name not found %s\n", n[i]); bad++; }
        w64(A(e) + 8, A(g) + UPDATE_AT + 0x40); w64(A(e) + 0x18, A(s));
        }
    }
static void objects(void) {
    types_at = g + TDB_AT + 0; uint64_t off; memcpy(&off, g + TDB_AT + 0x60, 8); types_at += off;
    uint64_t *vt = calloc(4, 8); vt[0] = 0x50; vt[1] = A(types_at) + T_HPC * 0x50ull;       /* fields start at 0x50 */
    w64(A(types_at) + T_HPC * 0x50ull + 0x48, A(vt + 1));
    { uint64_t *w = calloc(4, 8); w[0] = 0x50; w[1] = A(types_at) + T_ORDB * 0x50ull; w64(A(types_at) + T_ORDB * 0x50ull + 0x48, A(w + 1)); }
    uint64_t hpc = obj(T_HPC, 0x200); hp = (uint32_t *)(uintptr_t)(hpc + 0x54); hp[0] = 1200; hp[1] = 1200;
    hpc2 = obj(T_HPC, 0x200); *(int *)(uintptr_t)(hpc2 + 0x54) = 1000;
    uint64_t name = obj(T_STR, 64); uint32_t len = 6; memcpy((void *)(uintptr_t)(name + 0x10), &len, 4);
    static const uint16_t txt[] = {'p','l',0xF1,0xD83D,0xDE00,'0'}; memcpy((void *)(uintptr_t)(name + 0x14), txt, 12);
    static uint64_t guard = 0x1234567890ull;                 /* stack protector: set by the system on console */
    w64(A(g) + 0x6c4ece0, A(&guard));
    /* "exception": get_DefaultHitPoint records an error in the context, as the game does */
    static const uint8_t thr[] = {0x48,0x8B,0x47,0x50, 0x48,0x89,0x70,0x18, 0x31,0xC0, 0xC3};
    if (!strcmp(mode, "exception")) memcpy(g + 0x299b10, thr, sizeof thr);
    uint64_t tr = obj(T_TR, 0x400), go = obj(T_GO, 0x100);
    float pos[4] = {1.25f, -2.5f, 33.75f, 0}; memcpy((void *)(uintptr_t)(tr + 0x30), pos, 16);
    the_go = go; w64(go + 0x18, tr); w64(go + 0x28, name);
    cond = obj(T_COND, 0x1000); w64(cond + 0x10, go); w64(cond + 0x2c0, hpc);
    uint64_t holder = obj(T_PM, 0x200); w64(holder + 0x10, go); cond_slot = holder + 0x50;
    w64(A(g) + 0x95b4260, obj(T_PM, 0x100));                 /* PlayerManager.get_Instance */
    w64(A(g) + 0x95a6018, holder);
    uint64_t app = A(calloc(1, 0x40000)), sm = A(calloc(1, 0x1000)), scene = obj(T_SCENE, 0x181000);
    float sec = 12.5f; uint32_t fc = 777; memcpy((void *)(uintptr_t)(app + 0x254), &sec, 4); memcpy((void *)(uintptr_t)(app + 0x2a0), &fc, 4);
    memcpy((void *)(uintptr_t)(scene + 0x1c), &fc, 4); w64(scene + 0x180480, name); w64(sm + 0x90, scene);
    engine(app);
    w64(A(g) + 0x95809e0, app); w64(A(g) + 0x95809f8, sm);
}
/* Another character keeps getting hit from another thread while Lua works. */
static uint64_t ctx2[64], frame2[16];
static void *fight(void *x) {
    (void)x;
    ctx2[0x50 / 8] = A(frame2);
    void (*dmg)(void *, uint64_t, int) = (void *)(g + 0x1dd7950);
    int *h = (int *)(uintptr_t)(hpc2 + 0x54);
    for (;; blows++) {
        h[1] = 1000;
        dmg(ctx2, hpc2, 7);
        if (h[1] != 993 || frame2[3]) bad++;                 /* hooks must not change other characters' hits */
        usleep(300);
    }
    return NULL;
}
/* Game functions that need the running engine: replaced here. */
static uint64_t str_new(size_t n) { uint64_t o = obj(T_STR, 0x18 + n * 2); uint32_t k = (uint32_t)n; memcpy((void *)(uintptr_t)(o + 0x10), &k, 4); uint16_t *w = (uint16_t *)(uintptr_t)(o + 0x14); for (size_t i = 0; i < n; i++) w[i] = ' '; return o; }
static uint64_t f_char(void *c, uint64_t ch) { (void)c; uint64_t o = str_new(1); *(uint16_t *)(uintptr_t)(o + 0x14) = (uint16_t)ch; return o; }
static uint64_t f_pad(void *c, uint64_t t, int64_t n) { (void)c; (void)t; return str_new((size_t)(int)n); }
static uint64_t f_sub(void *c, uint64_t t, int64_t n) { (void)c; (void)t; (void)n; return str_new(0); }
static uint64_t f_same(void *c, uint64_t t) { (void)c; return t; }
static uint64_t f_tname(void *c, uint64_t t) { (void)c; (void)t; static const char n[] = "via.GameObject"; uint64_t o = str_new(sizeof n - 1); for (size_t i = 0; i < sizeof n - 1; i++) ((uint16_t *)(uintptr_t)(o + 0x14))[i] = (uint16_t)n[i]; return o; }
static uint64_t f_nada(void) { return 0; }
static uint32_t new_type;
static uint64_t comps[N_TYPES], ord_obj, rate_at; static int want_pet;
static float rate_min = 1e9f, rate_max = -1;             /* what the game gets from the one that answers with a decimal number */
/* getComponent: a different object for each type asked for; vec: always (0.3, 0.9) */
static uint64_t f_comp(void *c, uint64_t go, uint64_t t) { (void)c; (void)go; uint64_t i; memcpy(&i, (void *)(uintptr_t)(t + 0xF0), 8); if (i >= N_TYPES) return 0; if (!comps[i]) { comps[i] = obj((uint32_t)i, 0x1000); w64(comps[i] + 0x10, the_go); } return comps[i]; }
static uint64_t f_vec(float *o, void *c, uint64_t t) { (void)c; (void)t; o[0] = .3f; o[1] = .9f; return A(o); }
static uint64_t f_new(void *c, uint64_t t) { (void)c; uint64_t i = new_type; if (t) memcpy(&i, (void *)(uintptr_t)(t + 0xF0), 8); if (i >= N_TYPES) i = new_type; uint64_t o = obj((uint32_t)i, 0x200); *(int *)(uintptr_t)(o + 8) = -1; if (i == new_type) w64(o + 0x10, A(g) + 0x68b2bb4); return o; }   /* +0x10: the fixed empty string the real constructor sets */
/* The real addChild rule (0x22ff3f0): neither the same child nor two siblings with the same name. */
static volatile long kids, refused;
static volatile long prios, badprio;
static uint64_t f_prio(void *c, uint64_t o, uint64_t p) { (void)c; prios++; if ((p & 0xFFFF) == 0 || (p & 0xFFFF) > 0x1FFF) badprio++; uint16_t v = (uint16_t)p; memcpy((void *)(uintptr_t)(o + 0x4a), &v, 2); return 0; }
static uint64_t f_addchild(void *c, uint64_t view, uint64_t o) {
    static uint64_t v[4096], k[4096]; (void)c;
    uint64_t a; memcpy(&a, (void *)(uintptr_t)(o + 0x10), 8); if (!a) a = A(g) + 0x68b2bb4;
    for (long i = 0; i < kids; i++) if (v[i] == view) {
        uint64_t b; memcpy(&b, (void *)(uintptr_t)(k[i] + 0x10), 8); if (!b) b = A(g) + 0x68b2bb4;
        const uint16_t *x = (void *)(uintptr_t)a, *y = (void *)(uintptr_t)b;
        while (*x && *x == *y) x++, y++;
        if (k[i] == o || *x == *y) { refused++; return 0; }
    }
    if (kids < 4096) { v[kids] = view; k[kids] = o; kids++; e_ref(o); }
    return 1;
}
static void spare(uint8_t *real, uint64_t at, int deep) {
    if (at >= 0x5e40000 || real[at] || !deep) return;
    real[at] = 1;
    for (uint64_t i = at; i < at + 0x180; i++) if ((g[i] & 0xFE) == 0xE8) { int32_t d; memcpy(&d, g + i + 1, 4); spare(real, i + 5 + (int64_t)d, deep - 1); }
}
static void redirect(uint8_t *mt) {
    static const uint32_t keep[] = {0x342e20,0x258bc0,0x3cfab0,0x2a70e0,0x2dbf80,0x348810,0x2dbf90,0x3d3250,0x3c7f80,0x3c7ca0,0x2766d0,0x28f680,0x28f760,0x27d0d0,0x269140,0x268d10,0x27bef0,0x29fc50,0x299b10,0x2f6ba0,0x268660,0x27bf20,0x1dd7950,0x1f0aa30,0x249b00,0x2cc8c0,0x2cc8d0,0x257a80};
    uint8_t *real = calloc(1, 0x5e40000);                    /* also what those functions call inside */
    for (size_t j = 0; j < sizeof keep / 4; j++) spare(real, keep[j], 5);
    for (uint32_t i = 0; i < N_METH; i++) {
        uint64_t v; memcpy(&v, mt + i * 16ull + 8, 8);
        bool k = !v, in = v && v - A(g) < 0x5e40000 && real[v - A(g)];
        for (size_t j = 0; j < sizeof keep / 4; j++) k |= v == A(g) + keep[j];
        /* the rest stay in place, empty: they can be hooked, and shared ones remain shared */
        if (!k && in) { v = A(f_nada); memcpy(mt + i * 16ull + 8, &v, 8); }
        else if (!k) { static const uint8_t nada[] = {0xB8,0,0,0,0,0x0F,0x1F,0x00,0xC3}; memcpy((void *)(uintptr_t)v, nada, sizeof nada); }
    }
    const struct { uint32_t m; void *f; } to[] = {{M_CHAR, f_char}, {M_PAD, f_pad}, {M_SUB, f_sub}, {M_STR, f_same}, {M_TNAME, f_tname}};
    for (size_t j = 0; j < 5; j++) if (to[j].m) memcpy(mt + to[j].m * 16ull + 8, &to[j].f, 8);
    /* FIXED: "method:oTYPE" always the same object, "vN" a number, "fN" the decimal number with those bits, "nTYPE" a new object each time (local) */
    uint8_t *code = mmap(NULL, 65536, 7, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    for (char *f = getenv("FIXED"); f && *f; f = strchr(f, ',') ? strchr(f, ',') + 1 : NULL) {
        unsigned m, v; char k;
        if (sscanf(f, "%u:%c%u", &m, &k, &v) != 3) break;
        uint64_t x = k == 'o' ? v == T_GO ? the_go : obj(v, 0x1000) : v, at = A(code);
        if (k == 'd') { x = obj(T_GO, 0x100); uint64_t t2 = obj(T_TR, 0x400); w64(x + 0x18, t2); }   /* another object, with its own place */
        if (k == 'o' && v == T_ORD) ord_obj = x;
        if (k == 'a') { x = obj(15, 0x40); w64(x + 0x10, A(types_at) + v * 0x50ull); w64(x + 0x18, 1ull << 32); w64(x + 0x20, obj(v, 0x1000)); }   /* list of one element */
        if (k == 'n') { new_type = v; at = A(f_new); }
        else if (k == 'h') at = A(f_addchild);
        else if (k == 'c') at = A(f_comp);
        else if (k == 'w') at = A(f_vec);
        else if (k == 'p') at = A(f_prio);
        else if (k == 'f') {                                     /* a function of its own among the game's, so that it can be hooked */
            static const uint8_t c[] = {0x55, 0x48,0x89,0xE5, 0x90, 0xB8,0,0,0,0, 0x66,0x0F,0x6E,0xC0, 0x5D, 0xC3};
            memcpy(&rate_at, mt + m * 16ull + 8, 8); at = rate_at;
            memcpy((void *)(uintptr_t)at, c, sizeof c); memcpy((void *)(uintptr_t)(at + 6), &v, 4);
        }
        else { code[0] = 0x48; code[1] = 0xB8; memcpy(code + 2, &x, 8); code[10] = 0xC3; code += 16; }
        memcpy(mt + m * 16ull + 8, &at, 8);
    }
    uint64_t *all = calloc(N_TYPES, 8);
    for (uint32_t i = 0; i < N_TYPES; i++) { all[i] = obj(T_RT, 0x100); w64(all[i] + 0xF0, i); }
    w64(A(g) + 0x95b4ad8, A(all));
}
/* The fields of each class start where its engine part ends; the game leaves that written behind the method table. */
static void bases(void) {
    static Tdb t; const char *e = tdb_open(&t, g + TDB_AT, TDB_END - TDB_AT);
    if (e) { printf("bases: %s\n", e); _exit(97); }
    uint64_t *v = calloc(N_TYPES * 2ull, 8);
    for (uint32_t i = 1; i < N_TYPES; i++) {
        uint32_t b = 0x10;
        for (uint32_t p = i; p; p = tdb_type_parent(&t, p)) if (!strncmp(t.full[p], "via.", 4)) { b = (tdb_type_size(&t, p) + 15) & ~15u; break; }
        v[2 * i] = b; v[2 * i + 1] = A(types_at) + i * 0x50ull;
        w64(A(types_at) + i * 0x50ull + 0x48, A(v + 2 * i + 1));
    }
    tdb_close(&t);
}
static void load_live(const char *p) {
    VivaHeader h; FILE *f = fopen(p, "rb");
    if (!f || fread(&h, sizeof h, 1, f) != 1) { puts("could not open LIVE"); _exit(97); }
    uint8_t *t = g + TDB_AT;
    if (fread(t, 1, h.size, f) != h.size) _exit(97);
    fclose(f); mapped = h.mapbase;
    for (unsigned o = 0x58; o <= 0xE0; o += 8) { uint64_t v; memcpy(&v, t + o, 8); if (v >= h.tdb) { v -= h.tdb; memcpy(t + o, &v, 8); } }
    uint64_t mo, to; memcpy(&mo, t + 0x70, 8); memcpy(&to, t + 0x60, 8);
    for (uint32_t i = 0; i < N_METH; i++) { uint64_t v; memcpy(&v, t + mo + i * 16ull + 8, 8); if (v) { v += A(g) - h.mapbase; memcpy(t + mo + i * 16ull + 8, &v, 8); } }
    for (uint32_t i = 0; i < N_TYPES; i++) memset(t + to + i * 0x50ull + 0x48, 0, 8);
    objects();
    bases();
    redirect(t + mo);
}
static void *loop(void *x) {
    (void)x;
    double (*f)(long, long, long, long, long, long, double, double) = (void *)(g + UPDATE_AT);
    my_ctx = ctx; ctx[0x60 / 8] = A(heap0);
    ctx[0x50 / 8] = A(frame);
    long c = (long)A(ctx);
    for (long i = 1;; i++) {
        double r = f(c, 2, 3, 4, 5, 6, 1.5, i);
        if (r != (double)(c + 20) + 1.5 + i) bad++;
        if (frame[3]) { bad++; frame[3] = 0; }          /* the core must clean up its own exceptions */
        if (cond_slot && i == 1500 && strcmp(mode, "noplayer")) w64(cond_slot, cond);
        if (hp && i == 3000 && !strcmp(mode, "hit")) ((void (*)(void *, uint64_t, int))(void *)(g + 0x1dd7950))(ctx, A(hp) - 0x54, 350);
        if (ord_obj && i > 2000) { ((void (*)(void *, uint64_t))(void *)(g + 0xbcd3c0))(ctx, ord_obj); memcpy(&want_pet, (void *)(uintptr_t)(ord_obj + 0x54), 4); }
        if (rate_at) { float v = ((float (*)(void *, uint64_t))(uintptr_t)rate_at)(ctx, 0); if (v < rate_min) rate_min = v; if (v > rate_max) rate_max = v; }
        for (int k = 0; entries && k < 6; k++) { uint8_t *e = entries + (40 + k * 7) * 0xD0; void (*m)(void *); memcpy(&m, e + 8, 8); m(e); }
        calls++;
        usleep(4000);
    }
    return NULL;
}
static void crash(int s, siginfo_t *si, void *u) { ucontext_t *c = u; printf("CRASH signal %d addr %p rip game+0x%llx\n", s, si->si_addr, (unsigned long long)(c->uc_mcontext.gregs[REG_RIP] - (long long)g)); for (int i = 0; i < 40; i++) { uint64_t v = ((uint64_t *)c->uc_mcontext.gregs[REG_RSP])[i]; if (v > A(g) && v < A(g) + 0x5e44000) printf(" stack %x game+0x%llx\n", i * 8, (unsigned long long)(v - A(g))); } fflush(stdout); _exit(98); }
static double body(long a, long b, long c, long d, long e, long f, double x, double y) { return (double)(a + b + c + d + e + f) + x + y; }
static void init(void) {
    if (g) return;
    if (getenv("MODE")) mode = getenv("MODE");
    struct sigaction sa = {0}; sa.sa_sigaction = crash; sa.sa_flags = SA_SIGINFO; sigaction(SIGSEGV, &sa, 0); sigaction(SIGILL, &sa, 0); sigaction(SIGBUS, &sa, 0); sigaction(SIGTRAP, &sa, 0);
    g = mmap(NULL, 0xCE00000, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    Image im;
    if (getenv("EBOOT") && !image_load(&im, getenv("EBOOT"))) { for (int i = 0; i < im.n; i++) if (im.seg[i].va < 0xb609000) memcpy(g + im.seg[i].va, im.seg[i].data, im.seg[i].size); image_free(&im); }
    if (getenv("LIVE")) load_live(getenv("LIVE"));
    uint8_t *t = g + TDB_AT;
    uint32_t h[5] = {0x424454, 70, 0, N_TYPES, N_METH};
    if (!strcmp(mode, "other")) h[3]++;
    memcpy(t, h, sizeof h);
    uint64_t tab; memcpy(&tab, t + 0x70, 8);
    if (!tab) { tab = 0x100; memcpy(t + 0x70, &tab, 8); }
    uint64_t f = (uint64_t)(uintptr_t)g + UPDATE_AT, go = (uint64_t)(uintptr_t)body;
    memcpy(t + tab + UPDATE_ID * 16ull + 8, &f, 8);
    /* same prologue as the real function; then calls body with the arguments intact */
    uint8_t code[] = {0x55,0x48,0x89,0xE5,0x41,0x57,0x41,0x56, 0x48,0xB8,0,0,0,0,0,0,0,0, 0xFF,0xD0, 0x41,0x5E,0x41,0x5F,0x5D,0xC3};
    memcpy(code + 10, &go, 8); memcpy(g + UPDATE_AT, code, sizeof code);
    if (!strcmp(mode, "dirty")) g[SLOT_AT] = 9;
    pthread_t p; pthread_create(&p, NULL, loop, NULL);
    if (hpc2 && strcmp(mode, "exception")) pthread_create(&p, NULL, fight, NULL);
}
int plat_games(Proc *o, int max) { (void)max; init(); o->pid = 5; strcpy(o->title, "PPSA03952"); return 1; }
uint64_t plat_mapbase(int pid) { (void)pid; return (uint64_t)(uintptr_t)g; }
int plat_regions(int p, Region *o, int m) { (void)p; (void)o; (void)m; return -1; }
bool plat_read(int pid, uint64_t a, void *b, size_t n) { (void)pid; memcpy(b, (void *)(uintptr_t)a, n); return true; }
bool plat_peek(int pid, uint64_t a, void *b, size_t n) { return plat_read(pid, a, b, n); }
int plat_write(int how, int pid, uint64_t a, const void *b, size_t n) {
    (void)pid;
    if (how != 3) return 1;
    if ((a & 4095) + n > 4096) return -110;
    if (n == 8) __atomic_store_n((uint64_t *)(uintptr_t)a, *(const uint64_t *)b, __ATOMIC_SEQ_CST); else memcpy((void *)(uintptr_t)a, b, n);
    return 0;
}
uint64_t plat_sym(int pid, const char *n) {
    (void)pid;
    if (!strcmp(n, "mmap")) return (uint64_t)(uintptr_t)m_mmap;
    if (!strcmp(mode, "nofunc") && !strcmp(n, "strtod")) return 0;
    static void *lm;
    if (!lm) lm = dlopen("libm.so.6", RTLD_NOW | RTLD_GLOBAL);
    void *f = dlsym(RTLD_DEFAULT, n);
    return (uint64_t)(uintptr_t)(f ? f : dlsym(lm, n));
}
int plat_exec(int pid, uint64_t a, size_t n) { (void)pid; return mprotect((void *)(uintptr_t)a, n, 7); }
int plat_protection(int p, uint64_t a) { (void)p; (void)a; return 7; }
const char *plat_reader(void) { return "sim"; }
uint64_t plat_authid(int p) { (void)p; return 0; }
long long plat_exe_file(const char *t, void *h, size_t n) { (void)t; FILE *f = fopen(getenv("EBOOT"), "rb"); if (!f || fread(h, 1, n, f) != n) return -1; fseek(f, 0, SEEK_END); long long s = ftell(f); fclose(f); return s; }
bool plat_exe_find(const char *t, const void *w, size_t n, void *out, size_t m, uint64_t *at) {
    (void)t; FILE *f = fopen(getenv("EBOOT"), "rb"); if (!f) return false;
    fseek(f, 0, SEEK_END); size_t s = (size_t)ftell(f); rewind(f);
    uint8_t *b = malloc(s), *q = fread(b, 1, s, f) == s ? memmem(b, s, w, n) : NULL; fclose(f);
    if (q) { memcpy(out, q, m); *at = (uint64_t)(q - b); }
    free(b); return q != NULL;
}
bool plat_exe_read(const char *t, uint64_t at, void *b, size_t n) { (void)t; FILE *f = fopen(getenv("EBOOT"), "rb"); bool ok = f && !fseek(f, (long)at, SEEK_SET) && fread(b, 1, n, f) == n; if (f) fclose(f); return ok; }
bool plat_version(const char *t, char *out, size_t n) { (void)t; snprintf(out, n, "01.002.003"); return true; }
uint32_t plat_firmware(void) { return 0x14230000; }
void plat_notify(const char *m) { printf("[notice] %s (order %d)\n", m, want_pet); if (g) { if (rate_at) printf("decimal answers from %.2f to %.2f\n", rate_min, rate_max); printf("game calls %lu, foreign hits %lu, with damage %lu, stages %lu, taken %ld, released %ld, resources %ld\n", calls, blows, bad, moments, taken, given, res_made); printf("hijos %ld, rechazados %ld, prioridades %ld, invalidas %ld\n", kids, refused, prios, badprio); if (bad) _exit(99); } }
const char *plat_dir(void) { return getenv("OUT"); }
