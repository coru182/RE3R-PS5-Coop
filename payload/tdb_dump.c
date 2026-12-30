/* re3dump: reads (read only) RE3's type database while the game is running,
 * saves a snapshot to /data/re3core and exits. It never touches code pages. */
#include "platform.h"
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "tdb.h"
#define CHUNK (1u << 20)
#define EXE_SPAN 0x40000000ull              /* the executable and its data fit well within 1 GB */
#define MAX_SCAN (1536ull << 20)
enum { MAXR = 8192 };
static FILE *flog;
static char why[160] = "no running game recognised";  /* reason, for the notification */
typedef unsigned long long ull;
void say(const char *f, ...) {
    va_list a; char s[512];
    va_start(a, f); vsnprintf(s, sizeof s, f, a); va_end(a);
    printf("%s\n", s); fflush(stdout);
    if (flog) { fprintf(flog, "%s\n", s); fflush(flog); fsync(fileno(flog)); }   /* survives an abrupt end */
}
/* Searches one region. Chunks overlap by 8 bytes so a split mark is not missed. */
static uint64_t scan(int pid, uint64_t a, uint64_t end, uint8_t head[0x100], uint8_t *b) {
    for (; a + 0x100 <= end; a += CHUNK - 8) {
        size_t n = end - a < CHUNK ? (size_t)(end - a) : CHUNK;
        if (!plat_read(pid, a, b, n)) continue;
        for (size_t i = 0; i + 8 <= n; i += 4)
            if (!memcmp(b + i, "TDB", 4) && a + i + 0x100 <= end && plat_read(pid, a + i, head, 0x100)) {
                uint32_t v; memcpy(&v, head + 4, 4);
                bool ok = tdb_measure(head, a + i) != 0;
                say("  TDB mark at 0x%llx, version %u%s", (ull)(a + i), v, ok ? "" : " (discarded)");
                if (ok) return a + i;
            }
        if (n < CHUNK) break;
    }
    return 0;
}
static uint64_t find_tdb(int pid, uint64_t base, uint8_t head[0x100]) {
    Region *r = malloc(MAXR * sizeof *r);
    uint8_t *b = malloc(CHUNK);
    int n = r && b ? plat_regions(pid, r, MAXR) : -1;
    uint64_t at = 0, seen = 0;
    say("  memory regions: %d", n);
    for (int i = 0; i < n; i++)
        if (base && r[i].start >= base && r[i].start < base + EXE_SPAN)
            say("    executable+0x%llx to +0x%llx protection %d", (ull)(r[i].start - base), (ull)(r[i].end - base), r[i].prot);
/* First the executable's own regions; if it is not there, the rest. Nothing with execute permission (4) is touched. */
    for (int pass = base ? 0 : 1; pass < 2 && !at; pass++)
        for (int i = 0; i < n && !at; i++) {
            bool mine = base && r[i].start >= base && r[i].start < base + EXE_SPAN;
            if (mine != !pass || !(r[i].prot & 1) || (r[i].prot & 4) || r[i].end - r[i].start < 0x100000) continue;
            if (pass && (seen += r[i].end - r[i].start) > MAX_SCAN) break;
            at = scan(pid, r[i].start, r[i].end, head, b);
        }
    free(r); free(b);
    return at;
}
static bool save(const char *path, const VivaHeader *h, const uint8_t *d) {
    FILE *f = fopen(path, "wb");
    if (!f) return false;
    bool ok = fwrite(h, sizeof *h, 1, f) == 1 && fwrite(d, 1, h->size, f) == h->size;
    ok = !fflush(f) && !fsync(fileno(f)) && ok;
    return !fclose(f) && ok;
}
/* Pieces like the ones a co-op needs. The report says which of them are there. */
static const char *const key[][2] = {
    {"offline.InputSystem", "getStick"}, {"offline.InputSystem", "isOn"}, {"offline.HitPointController", "addDamage"},
    {"offline.PlayerManager", "get_CurrentPlayer"}, {"offline.survivor.Inventory", "equipMainSlot"},
    {"offline.camera.CameraSystem", "get_CameraYaw"}, {"offline.EnemyManager", "update"},
    {"via.SceneManager", "get_CurrentScene"}, {"via.Application", "get_ElapsedSecond"}};
/* 0 = RE3 and it went well, 1 = not RE3, 2 = RE3 but it failed */
static int inspect(const Proc *p) {
    uint8_t head[0x100];
    uint64_t base = plat_mapbase(p->pid);
    say("Game %s (pid %d), executable at 0x%llx", p->title, p->pid, (ull)base);
    uint64_t at = find_tdb(p->pid, base, head);
    say("  read method: %s", plat_reader());
    if (!at) { snprintf(why, sizeof why, "%s running, no known type database (read method %s)", p->title, plat_reader()); say("  %s", why); return 1; }
    VivaHeader h = {.mapbase = base, .tdb = at, .size = tdb_measure(head, at), .fw = plat_firmware(), .pid = (uint32_t)p->pid};
    memcpy(h.magic, VIVA_MAGIC, 8);
    memcpy(h.title, p->title, sizeof h.title);
    say("  TDB at executable+0x%llx, %.1f MB", (ull)(at - base), h.size / 1048576.0);
    uint8_t *d = malloc(h.size);
    if (!d) { say("  out of memory for the copy"); return 2; }
    for (uint64_t o = 0; o < h.size; o += CHUNK) {
        size_t n = h.size - o < CHUNK ? (size_t)(h.size - o) : CHUNK;
        if (!plat_read(p->pid, at + o, d + o, n)) { say("  read failed at +0x%llx", (ull)o); free(d); return 2; }
    }
    /* Saved before parsing it: if something does not add up, the snapshot helps to find out why. */
    char path[256], msg[200];
    snprintf(path, sizeof path, "%s/tdb_live.bin", plat_dir());
    bool ok = save(path, &h, d);
    say(ok ? "  snapshot saved: %s" : "  could NOT save %s", path);
    Tdb t;
    const char *e = tdb_open_at(&t, d, h.size, at);
    if (e) { say("  the copy cannot be read: %s", e); snprintf(why, sizeof why, "%s", e); free(d); return 2; }
    /* Each RE Engine game has its own namespace. RE3's is "offline.". */
    static const struct { const char *ns, *game; } known[] = {{"offline.", "RE3"}, {"app.ropeway.", "RE2"}, {"chainsaw.", "RE4"}};
    uint32_t hits[3] = {0};
    for (uint32_t i = 1; i < t.ntypes; i++) for (int k = 0; k < 3; k++) hits[k] += !strncmp(t.full[i], known[k].ns, strlen(known[k].ns));
    for (int k = 0; k < 3; k++) say("  types \"%s\" (%s): %u", known[k].ns, known[k].game, hits[k]);
    bool re3 = hits[0] >= 1 && hits[0] > hits[1] && hits[0] > hits[2];
    const char *other = hits[1] > hits[2] ? "RE2" : hits[2] ? "RE4" : "another game";
    uint32_t code = 0, vt = 0;
    for (uint32_t m = 1; m < t.nmethods; m++) code += t.version >= 71 ? tdb_method_encoded(&t, m) != 0 : tdb_method_function(&t, m) != NULL;
    for (uint32_t i = 1; i < t.ntypes; i++) vt += tdb_type_vt(&t, i) != NULL;
    say("  version %u: %u types (%u already created), %u methods (%u with code), %u fields", t.version, t.ntypes, vt, t.nmethods, code, t.nfields);
    int pr = base ? plat_protection(p->pid, base) : -1;
    say("  code protection: %d", pr);
    if (re3 && t.version < 71) {           /* up to version 70 the functions already come with their address */
        uint32_t in = 0;
        for (uint32_t m = 1; m < t.nmethods; m++) { uint64_t f = (uintptr_t)tdb_method_function(&t, m); in += base && f >= base && f < at; }
        say("  functions inside the executable: %u", in);
        for (size_t i = 0; i < sizeof key / sizeof *key; i++) {
            uint32_t ty = tdb_find_type(&t, key[i][0]), m = ty ? tdb_find_method(&t, ty, key[i][1]) : 0;
            uint64_t f = m ? (uintptr_t)tdb_method_function(&t, m) : 0;
            if (!f) say("    %s:%s -> %s", key[i][0], key[i][1], !ty ? "type missing" : !m ? "method missing" : "no address");
            else say("    %s:%s -> %s0x%llx", key[i][0], key[i][1], f >= base && f < at ? "executable+" : "", (ull)(f >= base && f < at ? f - base : f));
        }
    }
    if (!re3) { say("  it is RE Engine, but not RE3 (looks like %s)", other); snprintf(why, sizeof why, "%s is not RE3 (looks like %s)", p->title, other); }
    else {
        snprintf(msg, sizeof msg, "re3dump: %s\nTDB %u, %u types", ok ? "done" : "read, but not saved", t.version, t.ntypes);
        plat_notify(msg);
    }
    tdb_close(&t); free(d);
    return !re3 ? 1 : ok ? 0 : 2;
}
int main(void) {
    char path[256];
    plat_notify("re3dump 1: starting, reading RE3...");
    if (mkdir(plat_dir(), 0777) && errno != EEXIST) say("could not create %s", plat_dir());
    snprintf(path, sizeof path, "%s/re3dump.txt", plat_dir());
    flog = fopen(path, "w");
    say("re3dump 1 (read only), firmware 0x%08x", plat_firmware());
    Proc ps[16];
    int n = plat_games(ps, 16), r = 1;
    say("running games: %d", n);
    for (int i = 0; i < n && r == 1; i++) r = inspect(&ps[i]);
    if (r) {
        char msg[256];
        snprintf(msg, sizeof msg, r == 1 ? "re3dump 1: RE3 not found.\n%s" : "re3dump 1: found the game, but failed.\n%s", r == 1 ? why : "Details in re3dump.txt");
        plat_notify(msg);
    }
    say("RESULT: %s", r == 0 ? "OK" : r == 1 ? "RE3 not found" : "failed");
    if (flog) fclose(flog);
    return r;
}
