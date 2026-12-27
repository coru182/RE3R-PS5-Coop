/* re3hook: prueba de UN hook en RE3. Cuenta las llamadas a una funcion durante unos
 * segundos y despues deja la funcion como estaba. Solo para la version ya analizada. */
#include "viva.h"
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "hook.h"

#include "juego3.h"
#define COUNT_AT SLOT_AT

enum { TARGETS = sizeof target / sizeof *target };

static FILE *flog;
void say(const char *f, ...) {
    va_list a; char s[512];
    va_start(a, f); vsnprintf(s, sizeof s, f, a); va_end(a);
    printf("%s\n", s); fflush(stdout);
    if (flog) { fprintf(flog, "%s\n", s); fflush(flog); fsync(fileno(flog)); }
}
static int end(int r, const char *msg) {
    char s[300];
    snprintf(s, sizeof s, "re3hook: %s", msg);
    say("RESULTADO: %s", msg);
    plat_notify(s);
    if (flog) fclose(flog);
    return r;
}
int main(void) {
    char path[256];
    plat_notify("re3hook 2: arranco. No toques la consola por 30 segundos.");
    mkdir(plat_dir(), 0777);
    snprintf(path, sizeof path, "%s/re3hook.txt", plat_dir());
    flog = fopen(path, "w");
    say("re3hook 2, firmware 0x%08x", plat_firmware());
    Proc ps[16];
    int n = plat_games(ps, 16), pid = 0, why = 0;
    uint64_t base = 0;
    for (int i = 0; i < n && !pid; i++) {
        uint64_t b = plat_mapbase(ps[i].pid);
        int k = b ? same_game(ps[i].pid, b, ps[i].title) : 0;
        if (k == 1) { pid = ps[i].pid; base = b; } else if (k) why = k;
    }
    if (!pid && why) return end(1, why == 2 ? "el RE3 instalado es el original (cifrado). No se toco nada."
        : why == 3 ? "no pude leer el eboot.bin instalado. No se toco nada. Mira re3hook.txt." : "el eboot.bin instalado no es el analizado. No se toco nada. Mira re3hook.txt.");
    if (!pid) return end(1, "no encontre la version de RE3 analizada. No se toco nada.");
    say("RE3 pid %d, base 0x%llx, version correcta", pid, (unsigned long long)base);

    /* 1. probar los metodos de escritura en datos, con 8 bytes de relleno que el juego no usa */
    uint64_t v, mark = 0x314b4f4f48334552ull, cnt = base + COUNT_AT, zero = 0;
    uint32_t works = 0;
    if (!rd64(pid, cnt, &v)) return end(2, "no pude leer la zona del contador. No se modifico nada.");
    if (v) return end(2, "la zona del contador no esta libre. No se modifico nada.");
    say("paso 1: escribo en datos (permisos %d)", plat_protection(pid, cnt));
    for (int how = 1; how <= 3; how++) {
        if (how == 2 && (works & 2)) { works |= 4; continue; }          /* si alcanza el 1, el 2 no aporta nada aca */
        if (how == 3 && works) break;                                   /* el mas directo, solo si hace falta */
        int e = plat_write(how, pid, cnt, &mark, 8);
        bool ok = !e && rd64(pid, cnt, &v) && v == mark;
        say("  metodo %d: %s (%d)", how, ok ? "ok" : "no", e);
        if (!ok) continue;
        if (plat_write(how, pid, cnt, &zero, 8) || !rd64(pid, cnt, &v) || v) return end(2, "no pude dejar los datos como estaban. Cerra RE3.");
        works |= 1u << how;
    }
    if (!works) return end(2, "ningun metodo pudo escribir en los datos. El codigo no se toco.");

    int how = 0;
    for (int i = 0; i < TARGETS; i++) {
        uint64_t fn = base + target[i].at, cave = base + CAVE_AT + 32ull * i, during = 0, s1 = 0, after = 0;
        uint8_t in[ENTRY], code[CAVE], old[ENTRY], room[CAVE];
        if (!hook_build(fn, cave, cnt, in, code)) return end(2, "no pude armar el salto.");
        int pf = plat_protection(pid, fn), pc = plat_protection(pid, cave), e = -1;
        say("%s: permisos funcion %d, espacio libre %d", target[i].name, pf, pc);
        if (pf < 0 || pc < 0 || !(pf & 4) || !(pc & 4)) return end(2, "el espacio libre no es ejecutable. El codigo no se toco.");
        /* 2. codigo nuevo en espacio libre: todavia nadie lo ejecuta. Se queda con el primer metodo que ande. */
        say("paso 2: escribo en el espacio libre del codigo");
        for (int h = how ? how : 1; h <= 3 && e; h++) {
            if (h < 3 && !(works & (1u << h))) continue;
            if (h == 3) {                                               /* antes de escribir directo, ver que sea lo esperado */
                if (!plat_peek(pid, cave, room, CAVE) || !plat_peek(pid, fn, old, ENTRY)) { say("  metodo 3: no pude ubicar las paginas"); break; }
                bool clean = !memcmp(old, PROLOGUE, ENTRY);
                for (int k = 0; k < CAVE; k++) clean &= !room[k] || !memcmp(room, code, CAVE);
                if (!clean) return end(2, "el codigo en memoria no es el esperado. No se modifico.");
            }
            e = plat_write(h, pid, cave, code, CAVE);
            say("  metodo %d: %d", h, e);
            if (!e) how = h;
        }
        if (e) return end(3, "se puede escribir en datos, pero no en el codigo. El juego quedo igual.");
        /* 3. desviar la funcion: una sola escritura alineada de 8 bytes */
        say("paso 3: desvio la funcion");
        e = plat_write(how, pid, fn, in, ENTRY);
        if (!e) usleep(4000000);
        bool ok = rd64(pid, cnt, &during);
        /* 4. siempre se restaura, aunque algo haya fallado */
        int e2 = plat_write(how, pid, fn, PROLOGUE, ENTRY);
        say("  desvio %d, restaurar %d", e, e2);
        if (!ok) return end(4, "el juego se cerro durante la prueba.");
        if (e2) return end(4, "no pude restaurar la funcion. Cerra RE3.");
        if (e) return end(3, "no se pudo desviar la funcion. El juego quedo igual.");
        usleep(300000);
        if (!rd64(pid, cnt, &s1)) return end(4, "el juego se cerro despues de restaurar.");
        usleep(1000000);
        if (!rd64(pid, cnt, &after)) return end(4, "el juego se cerro despues de restaurar.");
        say("  llamadas en 4 s: %llu; despues de restaurar: %llu", (unsigned long long)during, (unsigned long long)(after - s1));
        if (during) {
            char m[200];
            snprintf(m, sizeof m, "FUNCIONA (metodo %d). %s: %llu llamadas en 4 s. %s", how, target[i].name, (unsigned long long)during,
                     after == s1 ? "Todo quedo restaurado." : "OJO: sigue contando, cerra RE3.");
            if (after == s1) plat_write(works & 2 ? 1 : how, pid, cnt, &zero, 8);
            return end(after == s1 ? 0 : 5, m);
        }
    }
    return end(6, "se pudo escribir, pero ninguna funcion se conto. El juego quedo igual.");
}
