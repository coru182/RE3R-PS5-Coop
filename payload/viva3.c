/* re3viva: lee (solo lee) la base de tipos de RE3 Remake con el juego abierto y guarda una foto.
 * No escribe en el juego y nunca lee zonas de codigo. */
#include "viva.h"
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "tdb.h"
#define CHUNK (1u << 20)
#define EXE_SPAN 0x40000000ull              /* el ejecutable y sus datos entran de sobra en 1 GB */
#define MAX_SCAN (1536ull << 20)
enum { MAXR = 8192 };
static FILE *flog;
static char why[160] = "no hay ningun juego abierto";
typedef unsigned long long ull;
void say(const char *f, ...) {
    va_list a; char s[512];
    va_start(a, f); vsnprintf(s, sizeof s, f, a); va_end(a);
    printf("%s\n", s); fflush(stdout);
    if (flog) { fprintf(flog, "%s\n", s); fflush(flog); fsync(fileno(flog)); }
}
/* Busca en una zona. Los tramos se pisan 8 bytes para no perder una marca partida. */
static uint64_t scan(int pid, uint64_t a, uint64_t end, uint8_t head[0x100], uint8_t *b) {
    for (; a + 0x100 <= end; a += CHUNK - 8) {
        size_t n = end - a < CHUNK ? (size_t)(end - a) : CHUNK;
        if (!plat_read(pid, a, b, n)) continue;
        for (size_t i = 0; i + 8 <= n; i += 4)
            if (!memcmp(b + i, "TDB", 4) && a + i + 0x100 <= end && plat_read(pid, a + i, head, 0x100)) {
                uint32_t v; memcpy(&v, head + 4, 4);
                bool ok = tdb_measure(head, a + i) != 0;
                say("  marca TDB en 0x%llx, version %u%s", (ull)(a + i), v, ok ? "" : " (descartada)");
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
    say("  zonas de memoria: %d", n);
    for (int i = 0; i < n; i++)
        if (base && r[i].start >= base && r[i].start < base + EXE_SPAN)
            say("    ejecutable+0x%llx a +0x%llx permisos %d", (ull)(r[i].start - base), (ull)(r[i].end - base), r[i].prot);
    /* Primero las zonas del ejecutable; si no aparece, el resto. Con permiso de ejecucion (4) no se toca. */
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
/* Piezas parecidas a las que usa el coop de RE2. Los nombres "offline." son una suposicion; el informe dice cuales estan. */
static const char *const key[][2] = {
    {"offline.InputSystem", "getStick"}, {"offline.InputSystem", "isOn"}, {"offline.HitPointController", "addDamage"},
    {"offline.PlayerManager", "get_CurrentPlayer"}, {"offline.survivor.Inventory", "equipMainSlot"},
    {"offline.camera.CameraSystem", "get_CameraYaw"}, {"offline.EnemyManager", "update"},
    {"via.SceneManager", "get_CurrentScene"}, {"via.Application", "get_ElapsedSecond"}};
/* 0 = es RE3 y salio bien, 1 = no es RE3, 2 = es RE3 pero fallo */
static int inspect(const Proc *p) {
    uint8_t head[0x100];
    uint64_t base = plat_mapbase(p->pid);
    say("Juego %s (pid %d), ejecutable en 0x%llx", p->title, p->pid, (ull)base);
    uint64_t at = find_tdb(p->pid, base, head);
    say("  metodo de lectura: %s", plat_reader());
    if (!at) { snprintf(why, sizeof why, "%s abierto, sin base de tipos conocida (lectura %s)", p->title, plat_reader()); say("  %s", why); return 1; }
    VivaHeader h = {.mapbase = base, .tdb = at, .size = tdb_measure(head, at), .fw = plat_firmware(), .pid = (uint32_t)p->pid};
    memcpy(h.magic, VIVA_MAGIC, 8);
    memcpy(h.title, p->title, sizeof h.title);
    say("  TDB en ejecutable+0x%llx, %.1f MB", (ull)(at - base), h.size / 1048576.0);
    uint8_t *d = malloc(h.size);
    if (!d) { say("  sin memoria para la copia"); return 2; }
    for (uint64_t o = 0; o < h.size; o += CHUNK) {
        size_t n = h.size - o < CHUNK ? (size_t)(h.size - o) : CHUNK;
        if (!plat_read(p->pid, at + o, d + o, n)) { say("  fallo la lectura en +0x%llx", (ull)o); free(d); return 2; }
    }
    /* Se guarda antes de interpretarla: si algo no cuadra, la foto sirve para corregirlo. */
    char path[256], msg[200];
    snprintf(path, sizeof path, "%s/tdb_viva.bin", plat_dir());
    bool ok = save(path, &h, d);
    say(ok ? "  foto guardada: %s" : "  NO se pudo guardar %s", path);
    Tdb t;
    const char *e = tdb_open_at(&t, d, h.size, at);
    if (e) { say("  la copia no se puede leer: %s", e); snprintf(why, sizeof why, "%s", e); free(d); return 2; }
    /* Cada juego de RE Engine tiene su propio espacio de nombres. El de RE3 es "offline." segun REFramework. */
    static const struct { const char *ns, *game; } sello[] = {{"offline.", "RE3"}, {"app.ropeway.", "RE2"}, {"chainsaw.", "RE4"}};
    uint32_t hits[3] = {0};
    for (uint32_t i = 1; i < t.ntypes; i++) for (int k = 0; k < 3; k++) hits[k] += !strncmp(t.full[i], sello[k].ns, strlen(sello[k].ns));
    for (int k = 0; k < 3; k++) say("  tipos \"%s\" (%s): %u", sello[k].ns, sello[k].game, hits[k]);
    bool re3 = hits[0] >= 1 && hits[0] > hits[1] && hits[0] > hits[2];
    const char *otro = hits[1] > hits[2] ? "RE2" : hits[2] ? "RE4" : "otro juego";
    uint32_t code = 0, vt = 0;
    for (uint32_t m = 1; m < t.nmethods; m++) code += t.version >= 71 ? tdb_method_encoded(&t, m) != 0 : tdb_method_function(&t, m) != NULL;
    for (uint32_t i = 1; i < t.ntypes; i++) vt += tdb_type_vt(&t, i) != NULL;
    say("  version %u: %u tipos (%u ya creados), %u metodos (%u con codigo), %u campos", t.version, t.ntypes, vt, t.nmethods, code, t.nfields);
    int pr = base ? plat_protection(p->pid, base) : -1;
    say("  permisos del codigo: %d", pr);
    if (re3 && t.version < 71) {           /* hasta la 70 las funciones ya vienen con su direccion */
        uint32_t in = 0;
        for (uint32_t m = 1; m < t.nmethods; m++) { uint64_t f = (uintptr_t)tdb_method_function(&t, m); in += base && f >= base && f < at; }
        say("  funciones dentro del ejecutable: %u", in);
        for (size_t i = 0; i < sizeof key / sizeof *key; i++) {
            uint32_t ty = tdb_find_type(&t, key[i][0]), m = ty ? tdb_find_method(&t, ty, key[i][1]) : 0;
            uint64_t f = m ? (uintptr_t)tdb_method_function(&t, m) : 0;
            if (!f) say("    %s:%s -> %s", key[i][0], key[i][1], !ty ? "no esta el tipo" : !m ? "no esta el metodo" : "sin direccion");
            else say("    %s:%s -> %s0x%llx", key[i][0], key[i][1], f >= base && f < at ? "ejecutable+" : "", (ull)(f >= base && f < at ? f - base : f));
        }
    }
    if (!re3) { say("  es RE Engine, pero no es RE3 (parece %s)", otro); snprintf(why, sizeof why, "%s no es RE3 (parece %s)", p->title, otro); }
    else {
        snprintf(msg, sizeof msg, "re3viva: %s\nTDB %u, %u tipos", ok ? "listo" : "leido, pero sin guardar", t.version, t.ntypes);
        plat_notify(msg);
    }
    tdb_close(&t); free(d);
    return !re3 ? 1 : ok ? 0 : 2;
}
int main(void) {
    char path[256];
    plat_notify("re3viva 1: arranco, leyendo RE3...");
    if (mkdir(plat_dir(), 0777) && errno != EEXIST) say("no se pudo crear %s", plat_dir());
    snprintf(path, sizeof path, "%s/re3viva.txt", plat_dir());
    flog = fopen(path, "w");
    say("re3viva 1 (solo lectura), firmware 0x%08x", plat_firmware());
    Proc ps[16];
    int n = plat_games(ps, 16), r = 1;
    say("juegos abiertos: %d", n);
    for (int i = 0; i < n && r == 1; i++) r = inspect(&ps[i]);
    if (r) {
        char msg[256];
        snprintf(msg, sizeof msg, r == 1 ? "re3viva 1: no encontre RE3.\n%s" : "re3viva 1: encontre el juego, pero fallo.\n%s", r == 1 ? why : "Mira re3viva.txt");
        plat_notify(msg);
    }
    say("RESULTADO: %s", r == 0 ? "OK" : r == 1 ? "RE3 no encontrado" : "fallo");
    if (flog) fclose(flog);
    return r;
}
