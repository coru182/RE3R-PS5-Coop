/* The loader: puts the Lua core into RE3, serves its hook and save requests, and stays with the
 * game until it closes. The game itself never touches files: messages are read from here. */
#include <dirent.h>
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include "arena.h"
#include "image_loader.h"
#include "find_build.h"
#include "game_version.h"
#include "relocate.h"
extern const uint8_t bridge[], bridge_end[], bridge_size[], bridge_back[], core_so[], core_so_end[], s_coop[], s_coop_end[];
#define MODULES(X) X(draw) X(pieces) X(playable) X(menu) X(session) X(give) X(box) X(camera) X(report)     /* in the order they are loaded; coop.lua is the last one */
#define DECLARE(name) extern const uint8_t s_##name[], s_##name##_end[];
MODULES(DECLARE)
#define ENTRY(name) {#name, s_##name, s_##name##_end},
static const struct { const char *name; const uint8_t *from, *to; } module[] = { MODULES(ENTRY) };
enum { NMODULES = sizeof module / sizeof *module };

#ifndef WAIT_S
#define WAIT_S 0                                         /* 0: stay with the game until it closes */
#endif
#ifndef DETACH
#define DETACH 0
#endif
#define VERSION "0.1.0-alpha"
#define BUILD   "47"
#define WHO     "re3coop " BUILD                         /* which one is running goes in front of everything that is shown */
#define WHOLE   "re3coop " VERSION ", build " BUILD
static FILE *flog;
static double started;
static double clock_s(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (double)t.tv_sec + (double)t.tv_nsec / 1e9; }
void say(const char *f, ...) {                           /* each line of the report starts with the time since the payload was sent */
    va_list a; char s[600];
    va_start(a, f); vsnprintf(s, sizeof s, f, a); va_end(a);
    printf("%s\n", s); fflush(stdout);
    unsigned t = (unsigned)(clock_s() - started);
    if (flog) { fprintf(flog, "%3u:%02u %s\n", t / 60, t % 60, s); fflush(flog); fsync(fileno(flog)); }
}
/* What only says how it is going is not shown with "Debug messages" off, an option of the co-op menu. It is looked at each time: it may have
 * changed while the game was open. Problems are always shown. */
static void tell(const char *m) {
    static char b[4096]; char p[300], *k;
    snprintf(p, sizeof p, "%s/data/coop_settings.json", plat_dir());
    FILE *f = fopen(p, "rb"); size_t n = f ? fread(b, 1, sizeof b - 1, f) : 0;
    if (f) fclose(f);
    b[n] = 0; k = strstr(b, "\"messages\"");
    if (k && !strncmp(k + 10 + strspn(k + 10, " \t\r\n:"), "false", 5)) say("not shown: %s", m); else plat_notify(m);
}
/* ---- the reports: re3coop.txt is this run and re3coop_prev.txt the one before it. The report of a crash is easy to lose, because sending the
 * payload again, even with the game closed, starts a new one: it is also kept apart, and the scripts are told how that run ended. */
enum { WELL, CRASHED, CUT };                             /* CUT: it just stops, because the console hung or was turned off */
static struct { int end, joined, last; bool told, again; } past = {WELL, -1, -1, false, false};
static char r_now[256], r_prev[256], r_old[256], r_crash[256];
static void look_back(void) {
    FILE *f = fopen(r_now, "rb");
    char l[1024];
    bool ran = false, done = false;
    while (f && fgets(l, sizeof l, f)) {
        unsigned m, s;
        if (sscanf(l, " %u:%u ", &m, &s) == 2) past.last = (int)(m * 60 + s);
        if (strstr(l, "step 4: ")) ran = true;
        if (strstr(l, "RESULT: ")) done = true;
        if (strstr(l, "CRASH: signal")) past.end = CRASHED;
        if (strstr(l, "[session] player 2 joins")) past.joined = past.last;
    }
    if (past.end == WELL && ran && !done) past.end = CUT;
    if (f) fclose(f);
}
static bool copy(const char *from, const char *to) {
    static char b[65536]; size_t n; FILE *i = fopen(from, "rb"), *o = i ? fopen(to, "wb") : NULL; bool ok = o != NULL;
    while (ok && (n = fread(b, 1, sizeof b, i)) > 0) ok = fwrite(b, 1, n, o) == n;
    if (i) fclose(i);
    if (o && fclose(o)) ok = false;
    return ok;
}
static void keep_past(void) {                            /* once it is known that the run before is over */
    char p[300];
    if (past.told || past.again) return;
    past.told = true;
    unlink(r_old);
    snprintf(p, sizeof p, "%s/data/last_run.json", plat_dir()); unlink(p);
    if (past.end == WELL || !copy(r_prev, r_crash)) return;
    bool soon = past.joined >= 0 && past.last - past.joined < 60;        /* right after player 2 joined */
    say("  the run before this one %s%s: its report is kept in re3coop_crash.txt", past.end == CRASHED ? "ended in a crash" : "was cut short", soon ? " right after player 2 joined" : "");
    plat_notify(past.end == CRASHED ? WHO ": the last run ended in a crash. Its report is re3coop_crash.txt." : WHO ": the last run was cut short. Its report is re3coop_crash.txt.");
    snprintf(p, sizeof p, "%s/data", plat_dir()); mkdir(p, 0777);
    snprintf(p, sizeof p, "%s/data/last_run.json", plat_dir());
    FILE *f = fopen(p, "wb");
    if (f) { fprintf(f, "{\"ended\":\"%s\",\"soon\":%s}", past.end == CRASHED ? "crash" : "cut", soon ? "true" : "false"); fclose(f); }
}
static int end(int r, const char *msg) {
    char s[400];
    keep_past();
    snprintf(s, sizeof s, WHO ": %s", msg);
    say("RESULT: %s", msg);
    if (r) plat_notify(s); else tell(s);
    if (flog) fclose(flog);
    return r;
}
static int pid;
static uint64_t base, slot;
static Build B;                                          /* where things are in the build that is open */
static bool put(uint64_t a, const void *d, size_t n) {
    for (size_t i = 0; i < n; ) {
        size_t k = 4096 - ((a + i) & 4095);
        if (k > n - i) k = n - i;
        if (plat_write(3, pid, a + i, (const uint8_t *)d + i, k)) return false;
        i += k;
    }
    return true;
}
static bool set(uint64_t v) { return !plat_write(3, pid, slot, &v, 8); }
/* Waits for the game to answer in the slot. */
static bool answer(uint64_t from, uint64_t *v) {
    for (int i = 0; i < 300; i++) {
        if (!rd64(pid, slot, v)) return false;
        if (*v != from) return true;
        usleep(10000);
    }
    return false;
}
/* ---- hooks: the game requests them in a table, they are written into its code here */
/* RE3 has almost no free space next to its code. Normally it is a 6-byte jump through a pointer into the core's
 * memory. When the start of the function cannot be moved that far, one of the few slots nearby is used instead. */
static struct { uint64_t fn; uint8_t old[8]; } done[MAX_HOOKS];
static uint32_t ndone, nseen, nrej, nnear, nfar;
static uint64_t near_at(void) { return bridge_at(&B) + BRIDGE_ROOM; }
static bool ptrs_free;                                   /* the pointer area was all zeros */
static bool check_ptrs(void) {
    static uint8_t b[EXE_PAGE];
    size_t n = (size_t)(B.ptrs_end - B.ptrs);
    if (n > sizeof b || !plat_read(pid, base + B.ptrs, b, n)) return false;
    for (size_t i = 0; i < n; i++) if (b[i]) return false;
    int p = plat_protection(pid, base + B.ptrs);
    return p >= 0 && (p & 1);
}
static bool install(uint64_t mem, uint32_t i, const HookSlot *h) {
    uint64_t at = mem + A_HOOKS + i * sizeof(HookSlot), tramp;
    uint8_t code[32], in[8], c[FAR_STEP];
    memset(c, 0xCC, sizeof c);
    if (h->fn < base || h->fn >= base + B.code_end - 32 || (h->fn & 7) || h->fn == base + B.update || ndone == MAX_HOOKS) return false;
    if (!plat_peek(pid, h->fn, code, sizeof code)) return false;
    c[0] = 0x49; c[1] = 0xBB; memcpy(c + 2, &at, 8);     /* movabs r11, slot; jmp [r11] */
    c[10] = 0x41; c[11] = 0xFF; c[12] = 0x23;
    memcpy(in, code, 8);
    bool far = ptrs_free && nfar < (B.ptrs_end - B.ptrs) / 8 && steal_far(code, h->fn, c + 16, FAR_STEP - 16) > 0;
    if (far) {
        uint64_t stub = mem + A_FAR + (uint64_t)nfar * FAR_STEP, ptr = base + B.ptrs + 8ull * nfar;
        in[0] = 0xFF; in[1] = 0x25; tramp = stub + 16;   /* jmp [pointer] */
        if (!put32(in + 2, h->fn + 6, ptr) || !put(stub, c, sizeof c) || !put(ptr, &stub, 8)) return false;
    } else {
        uint64_t cave = base + near_at() + (uint64_t)NEAR_STEP * nnear;
        tramp = cave + 16; memset(c + 16, 0xCC, sizeof c - 16);
        if (cave + NEAR_STEP > base + near_end(&B) || !steal(code, h->fn, tramp, c + 16, NEAR_STEP - 16)) return false;
        in[0] = 0xE9;
        if (!put32(in + 1, h->fn + 5, cave) || !put(cave, c, NEAR_STEP)) return false;
    }
    if (!put(at + 8, &tramp, 8)) return false;
    done[ndone].fn = h->fn; memcpy(done[ndone].old, code, 8); ndone++;
    if (!plat_write(3, pid, h->fn, in, 8)) { if (far) nfar++; else nnear++; return true; }
    plat_write(3, pid, h->fn, code, 8); ndone--;
    return false;
}
static void serve_hooks(uint64_t mem, uint32_t count) {
    for (; nseen < count && nseen < MAX_HOOKS; nseen++) {
        HookSlot h; uint64_t at = mem + A_HOOKS + nseen * sizeof h;
        if (!plat_read(pid, at, &h, sizeof h) || h.state == H_NEW) return;
        if (h.state != H_ASKED) { nrej++; say("  hook %u at executable+0x%llx: skipped, shared by %u functions", nseen, (unsigned long long)(h.fn - base), h.shared); continue; }
        uint32_t st = install(mem, nseen, &h) ? H_ACTIVE : H_REJECTED;
        put(at + offsetof(HookSlot, state), &st, 4);
        if (st != H_ACTIVE || h.shared > 1) say("  hook %u at executable+0x%llx (used by %u): %s", nseen, (unsigned long long)(h.fn - base), h.shared, st == H_ACTIVE ? "installed" : "REJECTED");
        nrej += st != H_ACTIVE;
    }
}
/* Restores everything and leaves the bridge paused. */
static bool detach(uint64_t mem) {
    bool ok = true;
    for (uint32_t i = 0; i < ndone; i++) ok = !plat_write(3, pid, done[i].fn, done[i].old, 8) && ok;
    if (ndone) usleep(200000);
    ok = (!mem || set(mem | 8)) && ok;
    ok = !plat_write(3, pid, base + B.update, UPDATE_HEAD, 8) && ok;
    usleep(300000);
    return ok;
}
/* What was running: TDB method numbers, to look them up later. */
static void black_box(const Arena *h) {
    say("  last: call %u, hook %u, stage %u, frames %u, hooks %u/%u, state %u", h->last_call, h->last_hook, h->last_event, h->frames, ndone, h->hooks, h->state);
}
static void where(uint64_t mem, uint64_t v, const char *n) {
    if (v >= base && v < base + B.exe_end) say("  %s 0x%llx = executable+0x%llx", n, (unsigned long long)v, (unsigned long long)(v - base));
    else if (v >= mem + A_IMAGE && v < mem + A_HOOKS) say("  %s 0x%llx = core+0x%llx", n, (unsigned long long)v, (unsigned long long)(v - mem - A_IMAGE));
    else say("  %s 0x%llx", n, (unsigned long long)v);
}
static void crash_report(uint64_t mem, Arena *h) {
    static const char *const R[] = {"rdi", "rsi", "rdx", "rcx", "r8", "r9", "rax", "rbx", "rbp", "r10", "r11", "r12", "r13", "r14", "r15"};
    plat_read(pid, mem, h, sizeof *h);
    say("CRASH: signal %u, address 0x%llx", h->fault, (unsigned long long)h->fault_addr);
    black_box(h);
    int k = 2;
    while (k + 4 < 48 && (h->fault_ctx[k + 1] != 0x43 || h->fault_ctx[k + 4] != 0x3b)) k++;
    if (k + 4 < 48) {
        where(mem, h->fault_ctx[k], "rip"); where(mem, h->fault_ctx[k + 3], "rsp");
        for (int i = 0; i < 15 && k >= 19; i++) where(mem, h->fault_ctx[k - 19 + i], R[i]);
        for (int i = 0; i < 48; i++) {
            uint64_t v = h->fault_stack[i]; char n[16]; snprintf(n, sizeof n, "stack+%x", i * 8);
            if ((v >= base && v < base + B.code_end) || (v >= mem + A_IMAGE && v < mem + A_HOOKS)) where(mem, v, n);
        }
    } else for (int i = 0; i < 48; i += 4) say("  %016llx %016llx %016llx %016llx", (unsigned long long)h->fault_ctx[i], (unsigned long long)h->fault_ctx[i + 1], (unsigned long long)h->fault_ctx[i + 2], (unsigned long long)h->fault_ctx[i + 3]);
    uint32_t one = 1; put(mem + offsetof(Arena, fault_ack), &one, 4);
}
static bool finished, failed;
static char last_msg[300];
static uint8_t *text; static size_t text_len;
static __typeof__(((Arena *)0)->script) scr;
static uint32_t nscr;
static bool add_script(const char *name, const void *d, size_t n) {
    if (nscr == MAX_SCRIPTS || text_len + n + 1 > A_SCRIPT_SIZE) return false;
    scr[nscr].off = (uint32_t)text_len; scr[nscr].len = (uint32_t)n;
    snprintf(scr[nscr].name, sizeof scr[nscr].name, "%s", name);
    memcpy(text + text_len, d, n); text_len += n + 1; nscr++;
    say("  script %s, %zu bytes", name, n);
    return true;
}
/* The modules, then the .lua files the player added to /data/re3core/mod in alphabetical order, then coop.lua. 0 = ok */
static int load_scripts(void) {
    char dir[256], names[MAX_SCRIPTS][256], p[600]; int n = 0;
    if (!(text = calloc(1, A_SCRIPT_SIZE))) return 1;
    snprintf(dir, sizeof dir, "%s/mod", plat_dir());
    DIR *d = opendir(dir);
    for (struct dirent *e; d && (e = readdir(d)) && n < MAX_SCRIPTS - NMODULES - 1; ) {
        size_t l = strlen(e->d_name);
        if (l > 4 && !strcmp(e->d_name + l - 4, ".lua")) snprintf(names[n++], sizeof names[0], "%s", e->d_name);
    }
    if (d) closedir(d);
    qsort(names, (size_t)n, sizeof names[0], (int (*)(const void *, const void *))strcmp);
    for (int i = 0; i < NMODULES; i++) if (!add_script(module[i].name, module[i].from, (size_t)(module[i].to - module[i].from))) return 1;
    for (int i = 0; i < n; i++) {
        snprintf(p, sizeof p, "%s/%s", dir, names[i]);
        FILE *f = fopen(p, "rb"); if (!f) return 1;
        fseek(f, 0, SEEK_END); long z = ftell(f); rewind(f);
        uint8_t *b = z > 0 ? malloc((size_t)z) : NULL;
        bool ok = b && fread(b, 1, (size_t)z, f) == (size_t)z && add_script(names[i], b, (size_t)z);
        free(b); fclose(f);
        if (!ok) return 1;
    }
    return !add_script("coop", s_coop, (size_t)(s_coop_end - s_coop));
}
/* ---- mod files: /data/re3core/data. Each is written separately and then replaces the previous one,
 * which is kept as .bak: a power cut never leaves a half-written file. */
static __typeof__(((Arena *)0)->file) fil; static uint32_t nfil, nsaved;
static uint8_t *slurp(const char *p, size_t *n) {
    FILE *f = fopen(p, "rb"); if (!f) return NULL;
    fseek(f, 0, SEEK_END); long z = ftell(f); rewind(f);
    uint8_t *b = z > 0 && z <= A_OUT_SIZE ? malloc((size_t)z) : NULL;
    if (b && fread(b, 1, (size_t)z, f) != (size_t)z) { free(b); b = NULL; }
    fclose(f); *n = (size_t)z;
    if (b) {                                             /* a complete json ends in } or ] */
        size_t e = *n; while (e && (b[e - 1] == ' ' || b[e - 1] == '\n' || b[e - 1] == '\r' || b[e - 1] == '\t')) e--;
        if (!e || (b[e - 1] != '}' && b[e - 1] != ']')) { free(b); b = NULL; }
    }
    return b;
}
static void load_folder(const char *folder) {
    char dir[256], p[600]; snprintf(dir, sizeof dir, "%s/%s", plat_dir(), folder);
    DIR *d = opendir(dir);
    for (struct dirent *e; d && (e = readdir(d)) && nfil < MAX_SCRIPTS; ) {
        size_t l = strlen(e->d_name), n;
        if (l < 6 || l >= sizeof fil[0].name || strcmp(e->d_name + l - 5, ".json")) continue;
        uint32_t k = 0; while (k < nfil && strcmp(fil[k].name, e->d_name)) k++;
        if (k < nfil) continue;
        snprintf(p, sizeof p, "%s/%s", dir, e->d_name);
        uint8_t *b = slurp(p, &n);
        if (!b) { say("  %s is damaged, using the previous copy", e->d_name); strcat(p, ".bak"); b = slurp(p, &n); }
        if (!b || text_len + n + 1 > A_SCRIPT_SIZE) { say("  %s: could not be read", e->d_name); free(b); continue; }
        fil[nfil].off = (uint32_t)text_len; fil[nfil].len = (uint32_t)n; memcpy(fil[nfil].name, e->d_name, l + 1); nfil++;
        memcpy(text + text_len, b, n); text_len += n + 1; free(b);
        say("  saved data: %s/%s, %zu bytes", folder, e->d_name, n);
    }
    if (d) closedir(d);
}
static void load_files(void) {
    char dir[256]; snprintf(dir, sizeof dir, "%s/data", plat_dir()); mkdir(dir, 0777);
    load_folder("data");
    load_folder("datos");                                /* where the builds before the first release kept them */
}
static void save_file(uint64_t mem, const Arena *h) {
    static uint8_t b[A_OUT_SIZE]; char name[sizeof h->out_name], p[600], t[620], k[620]; uint32_t n = h->out_len, zero = 0;
    memcpy(name, h->out_name, sizeof name); name[sizeof name - 1] = 0;
    bool ok = n <= sizeof b && !strchr(name, '/') && !strstr(name, "..") && plat_read(pid, mem + A_OUT, b, n);
    if (ok) {
        snprintf(p, sizeof p, "%s/data/%s", plat_dir(), name); snprintf(t, sizeof t, "%s.tmp", p); snprintf(k, sizeof k, "%s.bak", p);
        FILE *f = fopen(t, "wb");
        ok = f && fwrite(b, 1, n, f) == n && !fflush(f) && !fsync(fileno(f));
        if (f && fclose(f)) ok = false;
        if (ok) { rename(p, k); ok = !rename(t, p); }
    }
    if (ok) nsaved++; else { static int told; say("  could not save %s", name); if (!told++) plat_notify(WHO ": could not save player 2 data. See re3coop.txt."); }
    put(mem + offsetof(Arena, out_state), &zero, 4);
}
static uint64_t tsc_rate(void) {
    struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a); uint64_t t = __builtin_ia32_rdtsc();
    usleep(400000);
    uint64_t u = __builtin_ia32_rdtsc(); clock_gettime(CLOCK_MONOTONIC, &b);
    return (uint64_t)((double)(u - t) / ((double)(b.tv_sec - a.tv_sec) + (double)(b.tv_nsec - a.tv_nsec) / 1e9));
}
static uint32_t drain(uint64_t mem, uint32_t from, uint32_t to) {
    static char b[A_LOG_SIZE + 1];
    if (to == from) return from;
    if (to - from > A_LOG_SIZE) from = to - A_LOG_SIZE;       /* too late: the oldest part is lost */
    uint32_t n = to - from, o = from % A_LOG_SIZE, k = n < A_LOG_SIZE - o ? n : A_LOG_SIZE - o;
    if (!plat_read(pid, mem + A_LOG + o, b, k) || (n > k && !plat_read(pid, mem + A_LOG, b + k, n - k))) return from;
    b[n] = 0;
    for (char *l = strtok(b, "\n"); l; l = strtok(NULL, "\n")) {
        say("  | %s", l);
        char *at = strstr(l, "] @");                     /* the script wants it shown on screen */
        if (!at) continue;
        char m[300];
        snprintf(m, sizeof m, WHO ": %s", at + 3);
        if (!strncmp(at + 3, "END ", 4)) { finished = true; snprintf(last_msg, sizeof last_msg, "%s", at + 7); }
        else if (!strncmp(at + 3, "FAILED", 6)) { finished = failed = true; snprintf(last_msg, sizeof last_msg, "%s", at + 3); }
        else plat_notify(m);
    }
    return to;
}

/* For the report: which executable is installed. It only reads the file, never the game. */
static const char *version_of(const char *title) { static char v[32]; if (!plat_version(title, v, sizeof v)) snprintf(v, sizeof v, "unknown"); return v; }
static void about_file(const char *title) {
    static const uint8_t mark[8] = {'T', 'D', 'B', 0, 70};
    uint8_t b[EXE_HEAD]; uint32_t h[5]; uint64_t at, hash; unsigned ns, enc;
    long long size = plat_exe_file(title, b, sizeof b);
    if (size < 0) return;
    exe_head(b, &ns, &enc, &hash);
    say("  installed executable: %lld bytes, %u segments, %u encrypted, hash 0x%llx", size, ns, enc, (unsigned long long)hash);
    if (enc) return;
    if (plat_exe_find(title, mark, sizeof mark, h, sizeof h, &at)) say("  its type database: %u types and %u methods, at 0x%llx of the file", h[3], h[4], (unsigned long long)at);
    else say("  its type database was not found");
}
/* ---- RE3 is open, but it is not one of the builds in the list: everything is looked for in its installed file, without touching the game. */
typedef struct { const Proc *p; uint64_t base; } Open;
static bool in_file(void *c, uint64_t at, void *b, size_t n) { return plat_exe_read(((Open *)c)->p->title, at, b, n); }
static bool in_data(void *c, uint64_t at, void *b, size_t n) { return plat_read(((Open *)c)->p->pid, ((Open *)c)->base + at, b, n); }
#ifdef NO_BLACK_BOX
#define IN_CODE NULL                                     /* the simulated game has its own code in place of the engine's */
#else
static bool in_code(void *c, uint64_t at, void *b, size_t n) { return plat_peek(((Open *)c)->p->pid, ((Open *)c)->base + at, b, n); }
#define IN_CODE in_code
#endif
/* A build nobody has tried is used only when the player sends the payload again, knowing it: the first time it is written down in new_build.txt. */
static bool told_before(void) {
    char s[3][500], now[1600], was[1600] = "", p[300];
    build_text(&B, s);
    for (int i = 0; i < 3; i++) say("%s", s[i]);
    snprintf(now, sizeof now, "%s\n%s\n%s\n", s[0], s[1], s[2]); snprintf(p, sizeof p, "%s/new_build.txt", plat_dir());
    FILE *f = fopen(p, "rb");
    if (f) { was[fread(was, 1, sizeof was - 1, f)] = 0; fclose(f); }
    if (!strcmp(was, now)) return true;
    if ((f = fopen(p, "wb"))) { fputs(now, f); fclose(f); }
    return false;
}
enum { NO, ENCRYPTED, SAME, ASK, TRY };                  /* SAME: a build of the list in another package. ASK and TRY: a new one, the first time and from then on */
static int look_for(const Proc *p, uint64_t at) {
    uint8_t b[EXE_HEAD]; unsigned ns, enc; uint64_t hash; Open o = {p, at};
    long long size = plat_exe_file(p->title, b, sizeof b);
    if (size < 0) return NO;
    exe_head(b, &ns, &enc, &hash);
    if (enc) return ENCRYPTED;
    const Look l = {in_file, in_data, IN_CODE, at, &o};
    double t = clock_s();
    const char *no = find_build(&l, size, UPDATE_HEAD, &B);
    say("  %s is not a known build, looking for what the mod needs in it: %s (%.1f s)", p->title, no ? no : "found", clock_s() - t);
    if (no) return NO;
    B.exe_hash = hash;
    for (int i = 0; i < NKNOWN; i++) if (same_place(&B, &KNOWN[i])) { say("  it is the same program as build %d of the list, in another package", i + 1); return SAME; }
    return told_before() ? TRY : ASK;
}
/* Why the game was not found: another version of RE3, another game, or none open. */
static const char *no_game(const Proc *ps, int n, char *msg, size_t size) {
    const char *other = NULL;
    for (int i = 0; i < n; i++) {
        if (is_re3(ps[i].title)) {
            uint64_t b = plat_mapbase(ps[i].pid); uint32_t h[5] = {0}; bool ok = b && plat_read(ps[i].pid, b + TDB_AT, h, sizeof h);
            const char *v = version_of(ps[i].title);
            say("  RE3 is open (%s, version %s), base 0x%llx, read %s: %08x %u %u %u %u", ps[i].title, v, (unsigned long long)b, ok ? "yes" : "NO", h[0], h[1], h[2], h[3], h[4]);
            if (!ok) return "RE3 is open but its memory could not be read. Nothing was modified.";
            about_file(ps[i].title);
            snprintf(msg, size, "this version of RE3 is not supported (%s, version %s). Nothing was modified.", ps[i].title, v);
            return msg;
        }
        if (!strncmp(ps[i].title, "PPSA", 4) || !strncmp(ps[i].title, "CUSA", 4)) other = ps[i].title;
    }
    if (!other) return "RE3 is not open. Open it, wait for the main menu and send this again.";
    snprintf(msg, size, "the open game (%s) is not RE3 for PS5 (PPSA03952 to PPSA03956). Nothing was modified.", other);
    return msg;
}

int main(void) {
    char msg[400];
    started = clock_s();
    tell(WHOLE ": starting. Stay in the main menu until the next message.");
    mkdir(plat_dir(), 0777);
    snprintf(r_now, sizeof r_now, "%s/re3coop.txt", plat_dir());
    snprintf(r_prev, sizeof r_prev, "%s/re3coop_prev.txt", plat_dir());
    snprintf(r_old, sizeof r_old, "%s/re3coop_old.txt", plat_dir());
    snprintf(r_crash, sizeof r_crash, "%s/re3coop_crash.txt", plat_dir());
    look_back();
    rename(r_prev, r_old); rename(r_now, r_prev);
    flog = fopen(r_now, "w");
    say("re3coop " VERSION " (build " BUILD "), firmware 0x%08x", plat_firmware());

    /* 1. checks: nothing is written before step 3 */
    Proc ps[16];
    int n = plat_games(ps, 16), why = 0;
    const char *title = "";
    const Build *known = NULL;
    for (int i = 0; i < n && !pid; i++) {
        uint64_t b = plat_mapbase(ps[i].pid);
        int k = b ? same_game(ps[i].pid, b, ps[i].title, &known) : 0;
        if (k) title = ps[i].title;
        if (k == 1) { pid = ps[i].pid; base = b; B = *known; } else if (k) why = k;
    }
    int how = SAME;
    for (int i = 0; i < n && !pid && (!why || why == 4); i++) {
        uint64_t b = is_re3(ps[i].title) || ps[i].title == title ? plat_mapbase(ps[i].pid) : 0;
        if (!b || (how = look_for(&ps[i], b)) == NO) continue;
        title = ps[i].title;
        if (how == ENCRYPTED) why = 2; else { pid = ps[i].pid; base = b; }
    }
    if (!pid && why == 4) about_file(title);
    if (!pid && why) return end(1, why == 2 ? "the installed RE3 is an encrypted copy, which is not supported. Nothing was modified." : why == 3 ? "could not read the installed eboot.bin. Nothing was modified." : "the installed eboot.bin is not the supported one. Nothing was modified.");
    if (!pid) return end(1, no_game(ps, n, msg, sizeof msg));
    say("RE3 (%s, version %s), pid %d, base 0x%llx%s", title, version_of(title), pid, (unsigned long long)base, how == SAME ? "" : ", new to the mod");
    if (how == ASK) {
        snprintf(msg, sizeof msg, "this version of RE3 (%s, %s) is new to the mod and nobody has tried it yet. To try it, send this again. Nothing was modified.", title, version_of(title));
        return end(1, msg);
    }
    slot = base + B.tdb + SLOT_IN_TDB;
    uint64_t v = 0, fn = base + B.update, cave = base + bridge_at(&B);
    uint8_t head[8];
    if (!rd64(pid, slot, &v)) return end(1, "the game's memory could not be read. Nothing was modified.");
    if (v) {                                             /* the run that loaded it is still writing its report: it gets its name back */
        past.again = true;
        int r = end(1, "the mod is already loaded. Close RE3, open it again and retry.");
        rename(r_prev, r_now); rename(r_old, r_prev);
        return r;
    }
    keep_past();
    if (!plat_peek(pid, fn, head, 8) || memcmp(head, UPDATE_HEAD, 8)) return end(1, "the function is not as expected. Restart the console before retrying.");
    int pc = plat_protection(pid, cave);
    if (pc < 0 || !(pc & 4)) return end(1, "the free space is not executable. Nothing was modified.");

    ptrs_free = check_ptrs();
    say("  pointer area: %s", ptrs_free ? "free" : "IN USE, only a few hooks will fit");
    if (how == TRY) {
        uint8_t room[BRIDGE_ROOM]; bool clean = ptrs_free && plat_peek(pid, cave, room, sizeof room);
        for (size_t i = 0; i < sizeof room && clean; i++) clean = !room[i];
        if (!clean) return end(1, "there is no room for the mod in this version of RE3. Close the game, open it again and retry. Nothing was modified.");
        plat_notify(WHO ": trying a version of RE3 that is new to the mod. Please send the report, even if everything works.");
    }

    /* 2. prepare everything on this side */
    size_t so = (size_t)(core_so_end - core_so), bl = (size_t)(bridge_end - bridge);
    uint64_t f_mmap = plat_sym(pid, "mmap");
    if (!f_mmap) return end(1, "mmap not found in the game. Nothing was modified.");
    const char *bad = image_check(core_so, so, pid, A_HOOKS - A_IMAGE);
    if (bad) { snprintf(msg, sizeof msg, "missing '%s' in the game. Nothing was modified.", bad); return end(1, msg); }
    static const uint32_t sizes[] = {64u << 20, 40u << 20, 16u << 20};
    static uint8_t br[1024];
    if (bl > BRIDGE_ROOM || (cave & 4095) + bl > 4096) return end(1, "unexpected sizes.");
    memcpy(br, bridge, bl);
    int32_t back = (int32_t)(fn + 8 - (cave + bl)), jmp = (int32_t)(cave - (fn + 5));
    memcpy(br + (bridge_back - bridge), &back, 4);
    memcpy(br + (bridge_size - bridge), &sizes[0], 4);
    int marks = 0;
    for (size_t i = 0; i + 8 <= bl; i++) {
        uint64_t q; memcpy(&q, br + i, 8);
        if (q == 0x1111111111111111ull) { memcpy(br + i, &slot, 8); marks++; i += 7; }
        else if (q == 0x2222222222222222ull) { memcpy(br + i, &f_mmap, 8); marks += 10; i += 7; }
    }
    if (marks != 12) return end(1, "the bridge was not built correctly.");
    say("bridge %zu bytes, core %zu bytes, mmap 0x%llx", bl, so, (unsigned long long)f_mmap);

    if (load_scripts()) return end(1, "could not prepare the scripts. Nothing was modified.");
    load_files();
    uint64_t hz = tsc_rate();
    say("clock %.0f MHz, scripts %u, %.1f MB", hz / 1e6, nscr, text_len / 1048576.0);

    /* 3. attach the bridge; the game requests the memory */
    say("step 1: attaching the bridge");
    if (!put(cave, br, bl)) return end(2, "could not write the bridge. The game is unchanged.");
    uint8_t in[8] = {0xE9, 0, 0, 0, 0, 0x90, 0x90, 0x90};
    memcpy(in + 1, &jmp, 4);
    if (plat_write(3, pid, fn, in, 8)) { detach(0); return end(2, "could not attach the bridge."); }
    uint64_t mem = 0; uint32_t size = 0;
    for (int i = 0; i < 3 && !mem; i++) {
        if (i) {
            if (!put(cave + (uint64_t)(bridge_size - bridge), &sizes[i], 4) || !set(0)) break;
        }
        if (!answer(0, &v)) { detach(0); return end(3, "the game did not answer the memory request."); }
        say("  %u MB: %s", sizes[i] >> 20, v == 2 ? "no" : "yes");
        if (v != 2) { mem = v; size = sizes[i]; }
    }
    if (!mem) { detach(0); return end(3, "the game has no free memory for the mod. Close RE3, open it again and retry from the main menu."); }
    say("  memory at 0x%llx", (unsigned long long)mem);
    say("step 2: preparing the memory");
    if (!set(mem | 4) || !answer(mem | 4, &v) || v != (mem | 8)) { detach(0); return end(3, "the game could not prepare the memory."); }

    /* 4. copy the core, already relocated to its address, and verify it */
    say("step 3: copying the core");
    uint8_t *m = calloc(1, A_HEAP), *chk = malloc(A_HEAP);
    if (!m || !chk) { detach(mem); return end(3, "the payload is out of memory."); }
    Arena *a = (Arena *)m;
    a->magic = A_MAGIC;
    a->entry = image_place(core_so, m + A_IMAGE, mem + A_IMAGE, pid);
    a->stack_top = mem + A_STACK_END - 64;
    a->size = size; a->tdb = base + B.tdb; a->tdb_avail = B.data_end - B.tdb; a->tsc_hz = hz; a->base = base; a->b = B;
    a->f_sigaction = plat_sym(pid, "sigaction"); a->f_usleep = plat_sym(pid, "usleep");
    if (!a->f_usleep) a->f_usleep = plat_sym(pid, "sceKernelUsleep");
#ifdef NO_BLACK_BOX
    a->f_sigaction = 0;
#endif
    say("  black box: %s", a->f_sigaction && a->f_usleep ? "yes" : "no");
    a->nscripts = nscr; memcpy(a->script, scr, sizeof scr);
    a->nfiles = nfil; memcpy(a->file, fil, sizeof fil);
    memcpy(m + A_SCRIPT, text, text_len);
    static const uint8_t blank[4096];
    bool ok = a->entry != 0;
    for (size_t o = 0; o < A_HEAP && ok; o += 4096)
        if (memcmp(m + o, blank, 4096)) ok = put(mem + o, m + o, 4096);
    for (size_t o = 0; o < A_HEAP && ok; o += 65536) ok = plat_read(pid, mem + o, chk + o, 65536);
    ok = ok && !memcmp(m, chk, A_HEAP);
    free(m); free(chk);
    if (!ok) { detach(mem); return end(3, "the copy does not match. It was never executed."); }
    say("  copied and verified");
    if (plat_exec(pid, mem, size)) { detach(mem); return end(3, "could not make it executable. It was never executed."); }

    /* 5. run and listen */
    say("step 4: starting Lua inside the game");
    if (!set(mem | 1)) { detach(mem); return end(3, "could not start."); }
    Arena h;
    memset(&h, 0, sizeof h);
    uint32_t seen = 0, still = 0, last = 0, told = 0;
    bool alive = true;
    for (long i = 0; (!WAIT_S || i < WAIT_S * 10L) && alive && !finished; i++) {
        usleep(100000);
        alive = plat_read(pid, mem, &h, sizeof h) && h.magic == A_MAGIC;
        if (!alive) break;
        serve_hooks(mem, h.hooks);
        seen = drain(mem, seen, h.log_len);
        if (h.out_state == 1) save_file(mem, &h);
        if (h.fault) { crash_report(mem, &h); return end(8, "the game crashed. Details are in re3coop.txt."); }
        if (!told && h.state == S_RUN && h.hooks && nseen == h.hooks) { told = 1; say("  hooks: %u installed (%u through a pointer, %u nearby), %u skipped", ndone, nfar, nnear, nrej); }
        still = h.frames == last ? still + 1 : 0;
        last = h.frames;
        if (h.state == S_FAIL) break;
        if (still == 900) { black_box(&h); say("  no frames for 90 seconds"); }   /* suspended, or stuck */
    }
    if (!alive) { black_box(&h); say("  files saved: %u times", nsaved); return end(0, "RE3 closed. Player 2 data is saved."); }
    if (!finished && h.state == S_RUN && still <= 900 && !DETACH) { say("  hooks installed %u, calls skipped while waiting %u, game calls %u, game exceptions %u", ndone, h.missed, h.calls, h.exceptions); return end(0, "done listening. The mod keeps running until RE3 is closed."); }
    if (h.state == S_RUN && still <= 900) {              /* let the game release its stages at a quiet point */
        uint32_t one = 1;
        put(mem + offsetof(Arena, stop), &one, 4);
        for (int i = 0; i < 200 && !h.stopped; i++) { usleep(10000); if (!plat_read(pid, mem, &h, sizeof h)) break; }
        say("  frame stages: %s", h.stopped ? "restored" : "could NOT be restored");
    }

    /* 6. always detach */
    bool off = detach(mem);
    uint32_t f1 = 0, f2 = 0;
    alive = plat_read(pid, mem, &h, sizeof h);
    f1 = h.frames; drain(mem, seen, h.log_len);
    usleep(500000);
    alive = alive && plat_read(pid, mem, &h, sizeof h);
    f2 = h.frames;
    say("  state %u, frames %u, errors %u, types %u, memory used %.1f MB (peak %.1f)", h.state, f2, h.errors, h.types, h.heap_used / 1048576.0, h.heap_peak / 1048576.0);
    double ms = 1000.0 / (double)hz;
    say("  script loading: %.0f ms", (double)h.load_cyc * ms);
    for (int k = 0; k < 2; k++) if (h.cyc_n[k])
        say("  time per frame %s: average %.2f ms, max %.1f ms (%llu frames)", k ? "in game" : "in the menu", (double)h.cyc_sum[k] / (double)h.cyc_n[k] * ms, (double)h.cyc_max[k] * ms, (unsigned long long)h.cyc_n[k]);
    say("  game calls %u, game exceptions %u", h.calls, h.exceptions);
    say("  hooks installed %u (%u through a pointer, %u nearby), calls skipped while waiting %u", ndone, nfar, nnear, h.missed);
    say("  after detaching: %u more frames", f2 - f1);
    if (!alive) return end(4, "the game closed while detaching.");
    if (!off || f1 != f2) return end(4, "did not detach cleanly. Close RE3.");
    if (h.state == S_FAIL) return end(5, "Lua ran but stopped. The reason is in re3coop.txt.");
    if (h.state != S_RUN && h.state != S_PAUSE) return end(5, "Lua ran but did not finish. See re3coop.txt.");
    if (h.unloaded) return end(5, "the mod did not load completely. The reason is in re3coop.txt. Already detached.");
    if (failed) { snprintf(msg, sizeof msg, "%s", last_msg); return end(7, msg); }
    if (!finished) return end(6, "ran without errors, but no player appeared in time. Already detached.");
    snprintf(msg, sizeof msg, "OK. %s Already detached.", last_msg);
    return end(0, msg);
}
