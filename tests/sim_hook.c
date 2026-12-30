/* Fake game for re3hook: real executable memory and a thread calling a function.
 * MODE: ok | second | none | dataonly | perm | kernel | codekernel | silent | other (different build) | busy | original | nofile | otherfile */
#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include "hook_probe.h"
#include "platform.h"
#include "game_version.h"
static uint8_t *g;
static const char *mode = "ok";
static volatile unsigned long calls, bad;
static const uint64_t at[3] = {0x1f0aa30, 0x17ba8b0, 0x1d1d6f0};
static const uint32_t me[3] = {160256, 157224, 65098};
static void *loop(void *a) {
    (void)a;
    int k = !strcmp(mode, "second") ? 1 : 0;
    long (*f)(long) = (long (*)(long))(void *)(g + at[k]);
    for (long i = 0;; i++) {
        if (strcmp(mode, "none") && f(i) != i + 7) bad++;
        calls++;
        usleep(200);
    }
    return NULL;
}
static void init(void) {
    if (g) return;
    if (getenv("MODE")) mode = getenv("MODE");
    g = mmap(NULL, 0x10000000, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    uint32_t h[5] = {0x424454, 70, 0, 87677, 592443};
    if (!strcmp(mode, "other")) h[3]++;
    memcpy(g + TDB_AT, h, sizeof h);
    uint64_t tab = 0x100; memcpy(g + TDB_AT + 0x70, &tab, 8);
    for (int i = 0; i < 3; i++) {
        static const uint8_t tail[] = {0x48, 0x8D, 0x47, 0x07, 0x41, 0x5E, 0x41, 0x5F, 0x5D, 0xC3};  /* lea rax,[rdi+7]; pops; ret */
        uint64_t f = (uint64_t)(uintptr_t)g + at[i];
        memcpy(g + at[i], PROLOGUE, 8); memcpy(g + at[i] + 8, tail, sizeof tail);
        memcpy(g + TDB_AT + 0x100 + me[i] * 16ull + 8, &f, 8);
    }
    if (!strcmp(mode, "busy")) g[TDB_AT + 0xE8] = 1;
    pthread_t t; pthread_create(&t, NULL, loop, NULL);
}
int plat_games(Proc *o, int max) { (void)max; init(); o->pid = 5; strcpy(o->title, "PPSA03952"); return 1; }
uint64_t plat_mapbase(int pid) { (void)pid; return (uint64_t)(uintptr_t)g; }
int plat_regions(int p, Region *o, int m) { (void)p; (void)o; (void)m; return -1; }
bool plat_read(int pid, uint64_t a, void *b, size_t n) { (void)pid; memcpy(b, (void *)(uintptr_t)a, n); return true; }
int plat_write(int how, int pid, uint64_t a, const void *b, size_t n) {
    (void)pid;
    bool text = a < (uint64_t)(uintptr_t)g + 0x5e40000;
    if (!strcmp(mode, "dataonly") && text) return EFAULT;
    if (!strcmp(mode, "perm") && text && how == 1) return EPERM;       /* writes must be enabled first */
    if (!strcmp(mode, "kernel") && how != 3) return EPERM;                /* mdbg fully blocked */
    if (!strcmp(mode, "codekernel") && how != 3 && text) return EPERM;
    if (!strcmp(mode, "silent")) return 0;                                  /* claims success without writing */
    if (n == 8) __atomic_store_n((uint64_t *)(uintptr_t)a, *(const uint64_t *)b, __ATOMIC_SEQ_CST); else memcpy((void *)(uintptr_t)a, b, n);
    return 0;
}
bool plat_peek(int pid, uint64_t a, void *b, size_t n) {
    if (!strcmp(mode, "original") || !strcmp(mode, "otherfile") || !strcmp(mode, "nofile")) { printf("THE CONSOLE HUNG\n"); _exit(98); }
    return plat_read(pid, a, b, n); }
int plat_protection(int p, uint64_t a) { (void)p; (void)a; return 4; }
const char *plat_reader(void) { return "sim"; }
uint64_t plat_authid(int p) { (void)p; return 0x4400001084c2052dull; }
long long plat_exe_file(const char *t, void *h, size_t n) {       /* real header, taken from EBOOT */
    FILE *f = fopen(getenv("EBOOT"), "rb"); (void)t;
    if (!f || !strcmp(mode, "nofile") || fread(h, 1, n, f) != n) return -1;
    fseek(f, 0, SEEK_END); long long s = ftell(f); fclose(f);
    if (!strcmp(mode, "original")) ((uint8_t *)h)[0x40] |= 2;
    return !strcmp(mode, "otherfile") ? s + 16 : s;
}
uint32_t plat_firmware(void) { return 0x14230000; }
void plat_notify(const char *m) { printf("[notify] %s\n", m); if (g && bad) { printf("BAD RESULTS %lu\n", bad); _exit(99); } }
const char *plat_dir(void) { return getenv("OUT"); }
