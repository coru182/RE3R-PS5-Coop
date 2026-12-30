/* re3coop: hace correr el nucleo Lua adentro de RE3 y lo acompana hasta que se cierra. El juego no toca archivos: los mensajes se leen desde aca. */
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
#include "imagen.h"
#include "juego3.h"
#include "robo.h"
extern const uint8_t bridge[], bridge_end[], bridge_size[], bridge_back[], core_so[], core_so_end[], script[], script_end[], script0[], script0_end[], script1[], script1_end[], script2[], script2_end[], script3[], script3_end[];

#ifndef WAIT_S
#define WAIT_S 0                                         /* 0: acompana al juego hasta que se cierre */
#endif
#ifndef DETACH
#define DETACH 0
#endif
static FILE *flog;
void say(const char *f, ...) {
    va_list a; char s[600];
    va_start(a, f); vsnprintf(s, sizeof s, f, a); va_end(a);
    printf("%s\n", s); fflush(stdout);
    if (flog) { fprintf(flog, "%s\n", s); fflush(flog); fsync(fileno(flog)); }
}
static int end(int r, const char *msg) {
    char s[400];
    snprintf(s, sizeof s, "re3coop: %s", msg);
    say("RESULTADO: %s", msg);
    plat_notify(s);
    if (flog) fclose(flog);
    return r;
}
static int pid;
static uint64_t base, slot;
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
/* Espera a que el juego conteste en la casilla. */
static bool answer(uint64_t from, uint64_t *v) {
    for (int i = 0; i < 300; i++) {
        if (!rd64(pid, slot, v)) return false;
        if (*v != from) return true;
        usleep(10000);
    }
    return false;
}
/* ---- hooks: el juego los pide en una tabla, aca se escriben en su codigo */
/* RE3 casi no tiene lugar libre junto al codigo. Lo normal es un salto por puntero (6 bytes) hacia la memoria
 * del nucleo. Si el comienzo de la funcion no se puede llevar tan lejos, va en uno de los pocos lugares cercanos. */
enum { NNEAR = (0x5e40000 - NEAR_AT) / 48, NPTR = (EXE_END - PTRS_AT) / 8 };
static struct { uint64_t fn; uint8_t old[8]; } done[MAX_HOOKS];
static uint32_t ndone, nseen, nrej, nnear, nfar;
static bool ptrs_free;                                   /* la zona de punteros estaba en cero */
static bool check_ptrs(void) {
    static uint8_t b[NPTR * 8];
    if (!plat_read(pid, base + PTRS_AT, b, sizeof b)) return false;
    for (size_t i = 0; i < sizeof b; i++) if (b[i]) return false;
    int p = plat_protection(pid, base + PTRS_AT);
    return p >= 0 && (p & 1);
}
static bool install(uint64_t mem, uint32_t i, const HookSlot *h) {
    uint64_t at = mem + A_HOOKS + i * sizeof(HookSlot), tramp;
    uint8_t code[32], in[8], c[FAR_STEP];
    memset(c, 0xCC, sizeof c);
    if (h->fn < base || h->fn >= base + TEXT_END - 32 || (h->fn & 7) || h->fn == base + UPDATE_AT || ndone == MAX_HOOKS) return false;
    if (!plat_peek(pid, h->fn, code, sizeof code)) return false;
    c[0] = 0x49; c[1] = 0xBB; memcpy(c + 2, &at, 8);     /* movabs r11, casilla; jmp [r11] */
    c[10] = 0x41; c[11] = 0xFF; c[12] = 0x23;
    memcpy(in, code, 8);
    bool far = ptrs_free && nfar < NPTR && steal_far(code, h->fn, c + 16, FAR_STEP - 16) > 0;
    if (far) {
        uint64_t stub = mem + A_FAR + (uint64_t)nfar * FAR_STEP, ptr = base + PTRS_AT + 8ull * nfar;
        in[0] = 0xFF; in[1] = 0x25; tramp = stub + 16;   /* jmp [puntero] */
        if (!put32(in + 2, h->fn + 6, ptr) || !put(stub, c, sizeof c) || !put(ptr, &stub, 8)) return false;
    } else {
        uint64_t cave = base + NEAR_AT + 48ull * nnear;
        tramp = cave + 16; memset(c + 16, 0xCC, sizeof c - 16);
        if (nnear == NNEAR || !steal(code, h->fn, tramp, c + 16, 32)) return false;
        in[0] = 0xE9;
        if (!put32(in + 1, h->fn + 5, cave) || !put(cave, c, 48)) return false;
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
        if (h.state != H_ASKED) { nrej++; say("  hook %u en ejecutable+0x%llx: salteado, lo comparten %u funciones", nseen, (unsigned long long)(h.fn - base), h.shared); continue; }
        uint32_t st = install(mem, nseen, &h) ? H_ACTIVE : H_REJECTED;
        put(at + offsetof(HookSlot, state), &st, 4);
        if (st != H_ACTIVE || h.shared > 1) say("  hook %u en ejecutable+0x%llx (la usan %u): %s", nseen, (unsigned long long)(h.fn - base), h.shared, st == H_ACTIVE ? "puesto" : "RECHAZADO");
        nrej += st != H_ACTIVE;
    }
}
/* Devuelve todo a su estado original y deja el puente en pausa. */
static bool detach(uint64_t mem) {
    bool ok = true;
    for (uint32_t i = 0; i < ndone; i++) ok = !plat_write(3, pid, done[i].fn, done[i].old, 8) && ok;
    if (ndone) usleep(200000);
    ok = (!mem || set(mem | 8)) && ok;
    ok = !plat_write(3, pid, base + UPDATE_AT, UPDATE_HEAD, 8) && ok;
    usleep(300000);
    return ok;
}
/* Que se estaba haciendo: numeros de funcion de la TDB, para buscarlos despues. */
static void black_box(const Arena *h) {
    say("  ultimo: llamada %u, hook %u, momento %u, cuadros %u, hooks %u/%u, estado %u", h->last_call, h->last_hook, h->last_event, h->frames, ndone, h->hooks, h->state);
}
static void where(uint64_t mem, uint64_t v, const char *n) {
    if (v >= base && v < base + EXE_END) say("  %s 0x%llx = ejecutable+0x%llx", n, (unsigned long long)v, (unsigned long long)(v - base));
    else if (v >= mem + A_IMAGE && v < mem + A_HOOKS) say("  %s 0x%llx = nucleo+0x%llx", n, (unsigned long long)v, (unsigned long long)(v - mem - A_IMAGE));
    else say("  %s 0x%llx", n, (unsigned long long)v);
}
static void crash_report(uint64_t mem, Arena *h) {
    static const char *const R[] = {"rdi", "rsi", "rdx", "rcx", "r8", "r9", "rax", "rbx", "rbp", "r10", "r11", "r12", "r13", "r14", "r15"};
    plat_read(pid, mem, h, sizeof *h);
    say("CAIDA: senal %u, direccion 0x%llx", h->fault, (unsigned long long)h->fault_addr);
    black_box(h);
    int k = 2;
    while (k + 4 < 48 && (h->fault_ctx[k + 1] != 0x43 || h->fault_ctx[k + 4] != 0x3b)) k++;
    if (k + 4 < 48) {
        where(mem, h->fault_ctx[k], "rip"); where(mem, h->fault_ctx[k + 3], "rsp");
        for (int i = 0; i < 15 && k >= 19; i++) where(mem, h->fault_ctx[k - 19 + i], R[i]);
        for (int i = 0; i < 48; i++) {
            uint64_t v = h->fault_stack[i]; char n[16]; snprintf(n, sizeof n, "pila+%x", i * 8);
            if ((v >= base && v < base + TEXT_END) || (v >= mem + A_IMAGE && v < mem + A_HOOKS)) where(mem, v, n);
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
/* Los .lua del mod, en orden alfabetico, y al final el que controla el ensayo. 0 = bien */
static int load_scripts(void) {
    char dir[256], names[MAX_SCRIPTS][256], p[600]; int n = 0;
    if (!(text = calloc(1, A_SCRIPT_SIZE))) return 1;
    snprintf(dir, sizeof dir, "%s/mod", plat_dir());
    DIR *d = opendir(dir);
    for (struct dirent *e; d && (e = readdir(d)) && n < MAX_SCRIPTS - 5; ) {
        size_t l = strlen(e->d_name);
        if (l > 4 && !strcmp(e->d_name + l - 4, ".lua")) snprintf(names[n++], sizeof names[0], "%s", e->d_name);
    }
    if (d) closedir(d);
    qsort(names, (size_t)n, sizeof names[0], (int (*)(const void *, const void *))strcmp);
    if (!add_script("antes", script0, (size_t)(script0_end - script0)) || !add_script("dibujo", script1, (size_t)(script1_end - script1)) || !add_script("piezas", script2, (size_t)(script2_end - script2))
        || !add_script("jugador", script3, (size_t)(script3_end - script3))) return 1;
    for (int i = 0; i < n; i++) {
        snprintf(p, sizeof p, "%s/%s", dir, names[i]);
        FILE *f = fopen(p, "rb"); if (!f) return 1;
        fseek(f, 0, SEEK_END); long z = ftell(f); rewind(f);
        uint8_t *b = z > 0 ? malloc((size_t)z) : NULL;
        bool ok = b && fread(b, 1, (size_t)z, f) == (size_t)z && add_script(names[i], b, (size_t)z);
        free(b); fclose(f);
        if (!ok) return 1;
    }
    return !add_script("prueba", script, (size_t)(script_end - script));
}
/* ---- archivos del mod: /data/re3core/datos. Cada uno se escribe aparte y despues reemplaza al
 * anterior, que queda como .bak: un corte de luz nunca deja el archivo a medias. */
static __typeof__(((Arena *)0)->file) fil; static uint32_t nfil, nsaved;
static uint8_t *slurp(const char *p, size_t *n) {
    FILE *f = fopen(p, "rb"); if (!f) return NULL;
    fseek(f, 0, SEEK_END); long z = ftell(f); rewind(f);
    uint8_t *b = z > 0 && z <= A_OUT_SIZE ? malloc((size_t)z) : NULL;
    if (b && fread(b, 1, (size_t)z, f) != (size_t)z) { free(b); b = NULL; }
    fclose(f); *n = (size_t)z;
    if (b) {                                             /* un json entero termina en } o ] */
        size_t e = *n; while (e && (b[e - 1] == ' ' || b[e - 1] == '\n' || b[e - 1] == '\r' || b[e - 1] == '\t')) e--;
        if (!e || (b[e - 1] != '}' && b[e - 1] != ']')) { free(b); b = NULL; }
    }
    return b;
}
static void load_files(void) {
    char dir[256], p[600]; snprintf(dir, sizeof dir, "%s/datos", plat_dir()); mkdir(dir, 0777);
    DIR *d = opendir(dir);
    for (struct dirent *e; d && (e = readdir(d)) && nfil < MAX_SCRIPTS; ) {
        size_t l = strlen(e->d_name), n;
        if (l < 6 || l >= sizeof fil[0].name || strcmp(e->d_name + l - 5, ".json")) continue;
        snprintf(p, sizeof p, "%s/%s", dir, e->d_name);
        uint8_t *b = slurp(p, &n);
        if (!b) { say("  %s esta danado, uso la copia anterior", e->d_name); strcat(p, ".bak"); b = slurp(p, &n); }
        if (!b || text_len + n + 1 > A_SCRIPT_SIZE) { say("  %s: no se pudo leer", e->d_name); free(b); continue; }
        fil[nfil].off = (uint32_t)text_len; fil[nfil].len = (uint32_t)n; memcpy(fil[nfil].name, e->d_name, l + 1); nfil++;
        memcpy(text + text_len, b, n); text_len += n + 1; free(b);
        say("  guardado: %s, %zu bytes", e->d_name, n);
    }
    if (d) closedir(d);
}
static void save_file(uint64_t mem, const Arena *h) {
    static uint8_t b[A_OUT_SIZE]; char name[sizeof h->out_name], p[600], t[620], k[620]; uint32_t n = h->out_len, zero = 0;
    memcpy(name, h->out_name, sizeof name); name[sizeof name - 1] = 0;
    bool ok = n <= sizeof b && !strchr(name, '/') && !strstr(name, "..") && plat_read(pid, mem + A_OUT, b, n);
    if (ok) {
        snprintf(p, sizeof p, "%s/datos/%s", plat_dir(), name); snprintf(t, sizeof t, "%s.tmp", p); snprintf(k, sizeof k, "%s.bak", p);
        FILE *f = fopen(t, "wb");
        ok = f && fwrite(b, 1, n, f) == n && !fflush(f) && !fsync(fileno(f));
        if (f && fclose(f)) ok = false;
        if (ok) { rename(p, k); ok = !rename(t, p); }
    }
    if (ok) nsaved++; else { static int told; say("  no pude guardar %s", name); if (!told++) plat_notify("re3coop: no pude guardar los datos. Mira re3coop.txt."); }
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
    if (to - from > A_LOG_SIZE) from = to - A_LOG_SIZE;       /* llego tarde: se pierde lo mas viejo */
    uint32_t n = to - from, o = from % A_LOG_SIZE, k = n < A_LOG_SIZE - o ? n : A_LOG_SIZE - o;
    if (!plat_read(pid, mem + A_LOG + o, b, k) || (n > k && !plat_read(pid, mem + A_LOG, b + k, n - k))) return from;
    b[n] = 0;
    for (char *l = strtok(b, "\n"); l; l = strtok(NULL, "\n")) {
        say("  | %s", l);
        char *at = strstr(l, "] @");                     /* el script pide mostrarlo en pantalla */
        if (!at) continue;
        char m[300];
        snprintf(m, sizeof m, "re3coop: %s", at + 3);
        if (!strncmp(at + 3, "FIN ", 4)) { finished = true; snprintf(last_msg, sizeof last_msg, "%s", at + 7); }
        else if (!strncmp(at + 3, "FALLO ", 6)) { finished = failed = true; snprintf(last_msg, sizeof last_msg, "%s", at + 3); }
        else plat_notify(m);
    }
    return to;
}

int main(void) {
    char path[256], msg[400];
    plat_notify("re3coop 35: arranco. Quedate en el menu hasta el proximo aviso.");
    mkdir(plat_dir(), 0777);
    snprintf(path, sizeof path, "%s/re3coop.txt", plat_dir());
    flog = fopen(path, "w");
    say("re3coop 35, firmware 0x%08x", plat_firmware());

    /* 1. comprobaciones: hasta el paso 3 no se escribe nada */
    Proc ps[16];
    int n = plat_games(ps, 16), why = 0;
    for (int i = 0; i < n && !pid; i++) {
        uint64_t b = plat_mapbase(ps[i].pid);
        int k = b ? same_game(ps[i].pid, b, ps[i].title) : 0;
        if (k == 1) { pid = ps[i].pid; base = b; } else if (k) why = k;
    }
    if (!pid && why) return end(1, why == 2 ? "el RE3 instalado es el original (cifrado). No se modifico nada." : why == 3 ? "no pude leer el eboot.bin instalado. No se modifico nada." : "el eboot.bin instalado no es el analizado. No se modifico nada.");
    if (!pid) return end(1, "no encontre la version de RE3 analizada. No se modifico nada.");
    say("RE3 pid %d, base 0x%llx", pid, (unsigned long long)base);
    slot = base + SLOT_AT;
    uint64_t v = 0, fn = base + UPDATE_AT, cave = base + CAVE_AT;
    uint8_t head[8];
    if (!rd64(pid, slot, &v) || v) return end(1, "el juego ya tiene una prueba anterior. Cerra RE3, abrilo de nuevo y repeti.");
    if (!plat_peek(pid, fn, head, 8) || memcmp(head, UPDATE_HEAD, 8)) return end(1, "la funcion no esta como se esperaba. Reinicia la consola antes de repetir.");
    int pc = plat_protection(pid, cave);
    if (pc < 0 || !(pc & 4)) return end(1, "el espacio libre no es ejecutable. No se modifico nada.");

    ptrs_free = check_ptrs();
    say("  zona de punteros: %s", ptrs_free ? "libre" : "OCUPADA, solo hay lugar para pocos hooks");

    /* 2. preparar todo de este lado */
    size_t so = (size_t)(core_so_end - core_so), bl = (size_t)(bridge_end - bridge);
    uint64_t f_mmap = plat_sym(pid, "mmap");
    if (!f_mmap) return end(1, "no encontre mmap en el juego. No se modifico nada.");
    const char *bad = image_check(core_so, so, pid, A_HOOKS - A_IMAGE);
    if (bad) { snprintf(msg, sizeof msg, "falta '%s' en el juego. No se modifico nada.", bad); return end(1, msg); }
    static const uint32_t sizes[] = {64u << 20, 40u << 20, 16u << 20};
    static uint8_t br[1024];
    if (bl > sizeof br || (cave & 4095) + bl > 4096) return end(1, "tamanos inesperados.");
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
    if (marks != 12) return end(1, "el puente no se armo bien.");
    say("puente %zu bytes, nucleo %zu bytes, mmap 0x%llx", bl, so, (unsigned long long)f_mmap);

    if (load_scripts()) return end(1, "no pude preparar los scripts. No se modifico nada.");
    load_files();
    uint64_t hz = tsc_rate();
    say("reloj %.0f MHz, scripts %u, %.1f MB", hz / 1e6, nscr, text_len / 1048576.0);

    /* 3. conectar el puente; el juego pide la memoria */
    say("paso 1: conecto el puente");
    if (!put(cave, br, bl)) return end(2, "no pude escribir el puente. El juego quedo igual.");
    uint8_t in[8] = {0xE9, 0, 0, 0, 0, 0x90, 0x90, 0x90};
    memcpy(in + 1, &jmp, 4);
    if (plat_write(3, pid, fn, in, 8)) { detach(0); return end(2, "no pude conectar el puente."); }
    uint64_t mem = 0; uint32_t size = 0;
    for (int i = 0; i < 3 && !mem; i++) {
        if (i) {
            if (!put(cave + (uint64_t)(bridge_size - bridge), &sizes[i], 4) || !set(0)) break;
        }
        if (!answer(0, &v)) { detach(0); return end(3, "el juego no contesto al pedir memoria."); }
        say("  %u MB: %s", sizes[i] >> 20, v == 2 ? "no" : "si");
        if (v != 2) { mem = v; size = sizes[i]; }
    }
    if (!mem) { detach(0); return end(3, "el juego no tiene memoria libre para el nucleo."); }
    say("  memoria en 0x%llx", (unsigned long long)mem);
    say("paso 2: preparo la memoria");
    if (!set(mem | 4) || !answer(mem | 4, &v) || v != (mem | 8)) { detach(0); return end(3, "el juego no pudo preparar la memoria."); }

    /* 4. copiar el nucleo ya acomodado a su direccion, y comprobarlo */
    say("paso 3: copio el nucleo");
    uint8_t *m = calloc(1, A_HEAP), *chk = malloc(A_HEAP);
    if (!m || !chk) { detach(mem); return end(3, "sin memoria en el payload."); }
    Arena *a = (Arena *)m;
    a->magic = A_MAGIC;
    a->entry = image_place(core_so, m + A_IMAGE, mem + A_IMAGE, pid);
    a->stack_top = mem + A_STACK_END - 64;
    a->size = size; a->tdb = base + TDB_AT; a->tdb_avail = TDB_END - TDB_AT; a->tsc_hz = hz; a->base = base;
    a->f_sigaction = plat_sym(pid, "sigaction"); a->f_usleep = plat_sym(pid, "usleep");
    if (!a->f_usleep) a->f_usleep = plat_sym(pid, "sceKernelUsleep");
#ifdef SIN_CAJA_NEGRA
    a->f_sigaction = 0;
#endif
    say("  caja negra: %s", a->f_sigaction && a->f_usleep ? "si" : "no");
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
    if (!ok) { detach(mem); return end(3, "la copia no quedo igual. Nunca se ejecuto."); }
    say("  copiado y verificado");
    if (plat_exec(pid, mem, size)) { detach(mem); return end(3, "no pude habilitar la ejecucion. Nunca se ejecuto."); }

    /* 5. correr y escuchar */
    say("paso 4: arranco Lua adentro del juego");
    if (!set(mem | 1)) { detach(mem); return end(3, "no pude arrancar."); }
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
        if (h.fault) { crash_report(mem, &h); return end(8, "el juego tuvo una caida. Quedo anotado donde fue: mira re3coop.txt."); }
        if (!told && h.state == S_RUN && h.hooks && nseen == h.hooks) { told = 1; say("  hooks: %u puestos (%u por puntero, %u cercanos), %u salteados", ndone, nfar, nnear, nrej); }
        still = h.frames == last ? still + 1 : 0;
        last = h.frames;
        if (h.state == S_FAIL) break;
        if (still == 900) { black_box(&h); say("  el juego lleva 90 segundos sin cuadros"); }   /* suspendido, o trabado */
    }
    if (!alive) { black_box(&h); say("  archivos guardados: %u veces", nsaved); return end(0, "RE3 se cerro."); }
    if (!finished && h.state == S_RUN && still <= 900 && !DETACH) { say("  hooks puestos %u, llamadas salteadas por espera %u, llamadas al juego %u, errores del juego %u", ndone, h.missed, h.calls, h.exceptions); return end(0, "dejo de escuchar. El mod sigue andando hasta que cierres RE3."); }
    if (h.state == S_RUN && still <= 900) {              /* que el juego suelte sus momentos en un punto tranquilo */
        uint32_t one = 1;
        put(mem + offsetof(Arena, stop), &one, 4);
        for (int i = 0; i < 200 && !h.stopped; i++) { usleep(10000); if (!plat_read(pid, mem, &h, sizeof h)) break; }
        say("  momentos del cuadro: %s", h.stopped ? "devueltos" : "NO se pudieron devolver");
    }

    /* 6. desconectar siempre */
    bool off = detach(mem);
    uint32_t f1 = 0, f2 = 0;
    alive = plat_read(pid, mem, &h, sizeof h);
    f1 = h.frames; drain(mem, seen, h.log_len);
    usleep(500000);
    alive = alive && plat_read(pid, mem, &h, sizeof h);
    f2 = h.frames;
    say("  estado %u, cuadros %u, errores %u, tipos %u, memoria usada %.1f MB (maximo %.1f)", h.state, f2, h.errors, h.types, h.heap_used / 1048576.0, h.heap_peak / 1048576.0);
    double ms = 1000.0 / (double)hz;
    say("  carga de los scripts: %.0f ms", (double)h.load_cyc * ms);
    for (int k = 0; k < 2; k++) if (h.cyc_n[k])
        say("  tiempo por cuadro %s: promedio %.2f ms, maximo %.1f ms (%llu cuadros)", k ? "con partida" : "en el menu", (double)h.cyc_sum[k] / (double)h.cyc_n[k] * ms, (double)h.cyc_max[k] * ms, (unsigned long long)h.cyc_n[k]);
    say("  llamadas al juego %u, errores del juego %u", h.calls, h.exceptions);
    say("  hooks puestos %u (%u por puntero, %u cercanos), llamadas salteadas por espera %u", ndone, nfar, nnear, h.missed);
    say("  despues de desconectar: %u cuadros mas", f2 - f1);
    if (!alive) return end(4, "el juego se cerro al desconectar.");
    if (!off || f1 != f2) return end(4, "no se desconecto bien. Cerra RE3.");
    if (h.state == S_FAIL) return end(5, "Lua corrio pero se detuvo. El motivo esta en re3coop.txt.");
    if (h.state != S_RUN && h.state != S_PAUSE) return end(5, "Lua corrio, pero no termino la prueba. Mira re3coop.txt.");
    if (h.unloaded) return end(5, "el mod no cargo entero. El motivo esta en re3coop.txt. Ya esta desconectado.");
    if (failed) { snprintf(msg, sizeof msg, "%s", last_msg); return end(7, msg); }
    if (!finished) return end(6, "anduvo sin errores, pero no aparecio un jugador a tiempo. Ya esta desconectado.");
    snprintf(msg, sizeof msg, "OK. %s Ya esta desconectado.", last_msg);
    return end(0, msg);
}
