/* re3build <eboot.bin> <tdb_live.bin> [code.bin]: works out where everything is in a build of RE3, as the payload does on the console, and writes it
 * the way payload/game_version.h has it. eboot.bin has to be decrypted; tdb_live.bin is what re3dump.elf saves with that build open.
 * code.bin, only for the tests, is the code of the open game. */
#include <stdio.h>
#include "find_build.h"
#include "game_version.h"
void say(const char *f, ...) { (void)f; }
bool plat_read(int p, uint64_t a, void *b, size_t n) { (void)p; (void)a; (void)b; (void)n; return false; }
uint64_t plat_authid(int p) { (void)p; return 0; }
long long plat_exe_file(const char *t, void *h, size_t n) { (void)t; (void)h; (void)n; return -1; }
static FILE *exe, *live, *code; static VivaHeader v;
static bool in_file(void *c, uint64_t at, void *b, size_t n) { (void)c; return !fseek(exe, (long)at, SEEK_SET) && fread(b, 1, n, exe) == n; }
static bool in_live(void *c, uint64_t at, void *b, size_t n) {
    uint64_t a = v.mapbase + at; (void)c;
    return a >= v.tdb && a + n <= v.tdb + v.size && !fseek(live, (long)(sizeof v + a - v.tdb), SEEK_SET) && fread(b, 1, n, live) == n;
}
static bool in_code(void *c, uint64_t at, void *b, size_t n) { (void)c; return !fseek(code, (long)at, SEEK_SET) && fread(b, 1, n, code) == n; }
int main(int n, char **a) {
    Build b; uint8_t h[EXE_HEAD]; unsigned ns, enc;
    if (n < 3 || n > 4 || (n == 4 && !(code = fopen(a[3], "rb"))) || !(exe = fopen(a[1], "rb")) || !(live = fopen(a[2], "rb")) || fread(&v, sizeof v, 1, live) != 1) { fprintf(stderr, "re3build eboot.bin tdb_live.bin\n"); return 2; }
    fseek(exe, 0, SEEK_END);
    const Look l = {in_file, in_live, code ? in_code : NULL, v.mapbase, NULL};
    const char *e = find_build(&l, ftell(exe), UPDATE_HEAD, &b);
    if (e) { printf("not found: %s\n", e); return 1; }
    if (in_file(NULL, 0, h, sizeof h)) exe_head(h, &ns, &enc, &b.exe_hash);
    char s[3][500]; build_text(&b, s);
    for (int i = 0; i < 3; i++) puts(s[i]);
    for (int i = 0; i < NKNOWN; i++) if (same_place(&b, &KNOWN[i])) printf("the same as build %d of the list%s\n", i + 1, b.exe_hash == KNOWN[i].exe_hash ? "" : ", in another package");
    return 0;
}
