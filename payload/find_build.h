/* Works out where everything is in a build of RE3 that is not in the list of game_version.h.
 * The engine is the same code in all of them, only somewhere else. Each function is looked for by how it begins, leaving out the
 * distances written inside, which change; some of those distances lead to the engine's data. What belongs to the game is found by
 * name in its type database. The code is searched in the installed file, which has to be decrypted, and never in memory. */
#ifndef FIND_BUILD_H
#define FIND_BUILD_H
#include <stdbool.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "build.h"
#include "tdb.h"
#ifndef GAME_NAMES
#define GAME_NAMES "offline."
#endif
typedef struct {
    bool (*file)(void *c, uint64_t at, void *b, size_t n);     /* bytes of the installed eboot.bin */
    bool (*data)(void *c, uint64_t at, void *b, size_t n);     /* bytes of the open game's data, from the start of the executable */
    bool (*code)(void *c, uint64_t at, void *b, size_t n);     /* the same for its code, once the file is known not to be encrypted; or NULL */
    uint64_t base;                                             /* where the executable starts in memory */
    void *c;
} Look;
/* ??: anything. @@: distance to a piece of data. ##: a number. */
static const struct { uint16_t fn, data; const char *is; } SIGN[] = {
    {offsetof(Build, f_addref), 0, "55 48 89 E5 41 56 53 83 7F 08 00 48 89 FB 78 09 F0 FF 43 08 5B 41 5E 5D C3 0F B6 43 0E 48 85 C0 74 28"},
    {offsetof(Build, f_release), 0, "55 48 89 E5 41 57 41 56 53 50 83 7F 08 00 0F 88 ?? ?? ?? ?? 4C 8D 3D ?? ?? ?? ?? 48 89 FB 48 8D 47 08 41 BE 24 12 00 00"},
    {offsetof(Build, f_context), offsetof(Build, g_vm), "55 48 89 E5 41 57 41 56 41 54 53 49 89 FF 85 F6 79 07 E8 ?? ?? ?? ?? 89 C6 49 8B 87 08 04 00 00 4C 63 E6 4A 8B 1C E0 48 85 DB 0F 85 ?? ?? ?? ?? 48 8B 3D @@ @@ @@ @@"},
    {offsetof(Build, f_begin), 0, "55 48 89 E5 41 57 41 56 53 48 83 EC 18 4C 8B 35 ?? ?? ?? ?? 4C 8D 7D D8 49 8B 06 48 89 45 E0 48 8B 5F 58 4C 89 FF E8"},
    {offsetof(Build, f_end), 0, "55 48 89 E5 41 56 53 48 83 EC 10 4C 8B 35 ?? ?? ?? ?? 49 8B 06 48 89 45 E8 48 8B 5F 58 48 8D 7D E0 E8 ?? ?? ?? ?? FF 8B 58 04 00 00"},
    {offsetof(Build, f_locals), 0, "55 48 89 E5 41 57 41 56 41 55 41 54 53 48 83 EC 28 48 8B 47 50 48 83 78 08 00 0F 85 ?? ?? ?? ?? 80 BF D2 00 00 00 00 49 89 FC"},
    {offsetof(Build, f_res_addref), offsetof(Build, g_resmgr), "48 89 FE 48 8B 3D @@ @@ @@ @@ E9 ?? ?? ?? ?? CC 48 89 FE 48 8B 3D ?? ?? ?? ?? E9 ?? ?? ?? ?? CC 55 48 89 E5 48 8B 07 FF 50 18"},
    {offsetof(Build, f_resource), 0, "55 48 89 E5 41 57 41 56 41 55 41 54 53 48 81 EC 88 00 00 00 49 89 F5 48 8B 35 ?? ?? ?? ?? 48 8B 06 48 89 45 D0 48 85 D2 0F 84"},
    {0, offsetof(Build, g_app), "48 8B 05 @@ @@ @@ @@ 48 85 C0 74 2C 83 FE 01 74 28 83 FE 05 74 12 83 FE 03 75 1D 48 8D 0D ?? ?? ?? ?? 48 83 39 00 74 10"},
    {0, offsetof(Build, g_types), "48 8D 05 ?? ?? ?? ?? 48 89 07 80 3D ?? ?? ?? ?? 00 74 01 C3 48 8B 0D @@ @@ @@ @@ 44 8B 05 ?? ?? ?? ?? 4A 8D 04 C1 48 89 CA 4D 85 C0"}};
/* Where the game hands its table of wrappers to the engine, right before asking for the context of the thread. */
static const char WRAPPERS_ARE[] = "48 8B 0D ?? ?? ?? ?? 48 8D 35 @@ @@ @@ @@ 4C 89 F7 BA ## ## ## ## 48 89 01 E8 ?? ?? ?? ?? 4C 89 F7 BE FF FF FF FF E8";
enum { NSIGN = sizeof SIGN / sizeof *SIGN, SIGN_MAX = 80, ROOM_PTRS = 200 * 8, FB_PIECE = 4 << 20 };
typedef struct { uint8_t b[SIGN_MAX], ask[SIGN_MAX]; int n, to, number; } Pat;
static void read_pat(const char *s, Pat *p) {
    memset(p, 0, sizeof *p); p->to = p->number = -1;
    for (; *s; s += s[2] ? 3 : 2, p->n++) {
        if (*s == '@' && p->to < 0) p->to = p->n;
        if (*s == '#' && p->number < 0) p->number = p->n;
        if (*s == '?' || *s == '@' || *s == '#') continue;
        p->b[p->n] = (uint8_t)((s[0] <= '9' ? s[0] - '0' : s[0] - 'A' + 10) << 4 | (s[1] <= '9' ? s[1] - '0' : s[1] - 'A' + 10)); p->ask[p->n] = 1;
    }
}
static bool is_pat(const Pat *p, const uint8_t *b) { for (int i = 0; i < p->n; i++) if (p->ask[i] && p->b[i] != b[i]) return false; return true; }
static uint64_t leads(const uint8_t *b, int o, uint64_t at) { int32_t d; memcpy(&d, b + o, 4); return at + (uint64_t)o + 4 + (uint64_t)(int64_t)d; }
/* The segments of the file, decrypted SELF or plain ELF: 0 the code, 1 the constants, and the others that are loaded. */
typedef struct { uint64_t va, size, mem, at; } Part;
static int read_parts(const uint8_t *h, size_t n, Part *p, int max) {
    uint16_t nb = 0, psz, pn; uint64_t ph, elf = 0; int k = 0;
    if (!memcmp(h, "\x54\x14\xf5\xee", 4) || !memcmp(h, "\x4f\x15\x3d\x1d", 4)) { memcpy(&nb, h + 0x18, 2); elf = 0x20 + nb * 0x20ull; }
    if (elf + 0x40 > n || memcmp(h + elf, "\x7f" "ELF", 4)) return -1;
    memcpy(&ph, h + elf + 0x20, 8); memcpy(&psz, h + elf + 0x36, 2); memcpy(&pn, h + elf + 0x38, 2);
    if (psz < 56 || ph > n || elf + ph + (uint64_t)pn * psz > n) return -1;
    for (int i = 0; i < pn && k < max; i++) {
        const uint8_t *q = h + elf + ph + (uint64_t)i * psz; uint32_t type; Part *o = &p[k];
        memcpy(&type, q, 4); memcpy(&o->at, q + 8, 8); memcpy(&o->va, q + 16, 8); memcpy(&o->size, q + 32, 8); memcpy(&o->mem, q + 40, 8);
        if ((type != 1 && type != 0x61000010) || !o->size) continue;
        bool there = !nb;
        for (int j = 0; j < nb && !there; j++) {
            uint64_t f, at, in, out; const uint8_t *b = h + 0x20 + j * 0x20;
            memcpy(&f, b, 8); memcpy(&at, b + 8, 8); memcpy(&in, b + 16, 8); memcpy(&out, b + 24, 8);
            if (!(f & 0x800) || (int)(f >> 20 & 0xFFF) != i) continue;
            if (f & 2 || in != out) return -2;           /* encrypted or compressed */
            o->at = at; there = true;
        }
        if (there) k++;
    }
    return k;
}
static bool named(const Tdb *t, const char *type, uint64_t base, uint32_t *id, uint64_t *at) {
    uint32_t ty = tdb_find_type(t, type), m = ty ? tdb_find_method(t, ty, "update") : 0;
    uint64_t f = m ? (uint64_t)(uintptr_t)tdb_method_function(t, m) : 0;
    if (!m || f <= base) return false;
    *id = m; *at = f - base;
    return true;
}
/* NULL if everything was found, or what was not. head: the first bytes of the function that runs once per frame. */
static const char *find_build(const Look *l, int64_t size, const uint8_t head[8], Build *b) {
    static char why[120]; static uint8_t h[4096];
    static const char *const TDB_FAIL = "its type database is not one the mod can read";
    Part p[16]; int np, at = -1; uint64_t *const o = (uint64_t *)(void *)b; uint32_t seen[NSIGN] = {0}, nwrap = 0;
    static Pat pat[NSIGN], wr; const char *bad = NULL;
    memset(b, 0, sizeof *b);
    if (size < (int64_t)sizeof h || !l->file(l->c, 0, h, sizeof h)) return "the installed file could not be read";
    np = read_parts(h, sizeof h, p, 16);
    if (np == -2) return "the installed file is encrypted or compressed";
    if (np < 3 || p[0].va || !p[0].size) return "the installed file is not laid out as expected";
    for (int i = 0; i < NSIGN; i++) read_pat(SIGN[i].is, &pat[i]);
    read_pat(WRAPPERS_ARE, &wr);

    /* 1. the code: functions start every 16 bytes */
    uint8_t *m = malloc(FB_PIECE + SIGN_MAX);
    if (!m) return "out of memory";
    for (uint64_t from = 0; from < p[0].size && !bad; from += FB_PIECE) {
        size_t n = p[0].size - from < FB_PIECE + SIGN_MAX ? (size_t)(p[0].size - from) : FB_PIECE + SIGN_MAX;
        if (!l->file(l->c, p[0].at + from, m, n)) { bad = "the installed file could not be read"; break; }
        for (size_t i = 0; i < FB_PIECE && i + SIGN_MAX <= n; i++) {
            if (!(i & 15))
                for (int k = 0; k < NSIGN; k++)
                    if (m[i] == pat[k].b[0] && m[i + 1] == pat[k].b[1] && is_pat(&pat[k], m + i)) {
                        if (SIGN[k].fn) o[SIGN[k].fn / 8] = from + i;
                        if (SIGN[k].data) o[SIGN[k].data / 8] = leads(m + i, pat[k].to, from + i);
                        seen[k]++;
                    }
            if (m[i] == 0x48 && m[i + 1] == 0x8B && m[i + 2] == 0x0D && is_pat(&wr, m + i)) {
                uint32_t c; memcpy(&c, m + i + wr.number, 4);
                b->g_wrappers = leads(m + i, wr.to, from + i); b->n_wrappers = c; nwrap++;
                b->exe_hash = leads(m + i, wr.n, from + i);     /* for a moment: what it calls next */
            }
        }
    }
    free(m);
    for (int k = 0; k < NSIGN && !bad; k++) if (seen[k] != 1) { snprintf(why, sizeof why, "piece %d of the engine appears %u times", k + 1, seen[k]); bad = why; }
    if (!bad && nwrap != 1) { snprintf(why, sizeof why, "the table of wrappers appears %u times", nwrap); bad = why; }
    if (!bad && b->exe_hash != b->f_context) bad = "the table of wrappers is not handed over as expected";
    b->exe_hash = 0;
    if (bad) return bad;

    /* 2. the type database: in the file to find where it is, and in the open game to read it, because there it has the addresses */
    static const uint8_t mark[8] = {'T', 'D', 'B', 0, 70};
    for (int i = np - 1; i > 1 && at < 0; i--) {
        uint8_t *q = p[i].size < 4096 ? NULL : malloc(FB_PIECE + 256);
        for (uint64_t from = 0; q && from < p[i].size && at < 0; from += FB_PIECE) {
            size_t n = p[i].size - from < FB_PIECE + 256 ? (size_t)(p[i].size - from) : FB_PIECE + 256;
            if (!l->file(l->c, p[i].at + from, q, n)) break;
            for (size_t k = 0; k + 256 <= n && at < 0; k += 8)
                if (!memcmp(q + k, mark, 8)) {
                    uint32_t c[2]; uint64_t slot; memcpy(c, q + k + 12, 8); memcpy(&slot, q + k + SLOT_IN_TDB, 8);
                    if (c[0] > 1000 && c[0] < 2000000 && c[1] && c[1] < 8000000 && !slot) { at = i; b->tdb = p[i].va + from + k; b->types = c[0]; b->methods = c[1]; }
                }
        }
        free(q);
    }
    if (at < 0) return "its type database was not found";
    b->data_end = p[at].va + p[at].size;
    uint8_t head0[0x100]; uint64_t live = l->base + b->tdb, sz, loaded; uint32_t c[5];
    if (!l->data(l->c, b->tdb, head0, sizeof head0)) return "the open game could not be read";
    memcpy(c, head0, sizeof c); memcpy(&loaded, head0 + SLOT_IN_TDB, 8);    /* with the mod already in it, its code has been changed */
    if (memcmp(head0, "TDB", 4) || c[1] != 70 || c[3] != b->types || c[4] != b->methods) return "the open game is not the installed one";
    sz = tdb_measure(head0, live);
    if (!sz || sz > b->data_end - b->tdb) return TDB_FAIL;
    uint8_t *d = malloc(sz); Tdb t;
    if (!d) return "out of memory";
    for (uint64_t k = 0; k < sz && !bad; k += 1 << 20) if (!l->data(l->c, b->tdb + k, d + k, sz - k < 1 << 20 ? (size_t)(sz - k) : 1 << 20)) bad = "the open game could not be read";
    if (!bad && tdb_open_at(&t, d, sz, live)) bad = TDB_FAIL;
    if (!bad) {
        uint32_t most = 0;
        if (!named(&t, GAME_NAMES "InputSystem", l->base, &b->update_id, &b->update) || !named(&t, GAME_NAMES "gui.GUIMaster", l->base, &b->gui_update_id, &b->gui_update)
            || !named(&t, GAME_NAMES "gamemastering.MainFlowManager", l->base, &b->flow_update_id, &b->flow_update)) bad = "the functions of the game were not found by their name";
        for (uint32_t i = 1; i < t.nmethods; i++) { uint32_t w = tdb_method_invoke_id(&t, i); if (w > most) most = w; }
        if (!bad && most + 1 != b->n_wrappers) { snprintf(why, sizeof why, "the type database needs %u wrappers and the game has %u", most + 1, b->n_wrappers); bad = why; }
        tdb_close(&t);
    }
    free(d);
    if (bad) return bad;

    /* 3. the room that is left at the end of the pages */
    b->code_end = p[0].size; b->constants = p[1].va; b->constants_end = p[2].va; b->exe_end = round_up(p[at].va + p[at].mem, EXE_PAGE);
    if (bridge_at(b) + BRIDGE_ROOM > near_end(b)) return "there is no room after the code";
    b->ptrs = round_up(p[at].va + p[at].mem, 0x100); b->ptrs_end = b->exe_end;
    for (int i = 1; i < at && b->ptrs_end - b->ptrs < ROOM_PTRS; i++) {
        uint64_t a = round_up(p[i].va + p[i].size, 0x100), z = round_up(p[i].va + p[i].size, EXE_PAGE);
        if (z <= p[i + 1].va && z - a >= ROOM_PTRS && p[i].mem == p[i].size) { b->ptrs = a; b->ptrs_end = z; }
    }
    if (b->ptrs_end - b->ptrs < ROOM_PTRS) return "there is no room for the pointers of the hooks";

    /* 4. everything has to be where such a thing can be */
    const uint64_t fn[] = {b->update, b->gui_update, b->flow_update, b->f_context, b->f_addref, b->f_release, b->f_resource, b->f_res_addref, b->f_begin, b->f_locals, b->f_end};
    const uint64_t da[] = {b->g_app, b->g_vm, b->g_resmgr, b->g_types, b->g_wrappers, b->g_wrappers + 8ull * b->n_wrappers};
    for (size_t i = 0; i < sizeof fn / sizeof *fn; i++) if (fn[i] & 7 || fn[i] >= b->code_end) return "a function is outside the code";
    for (size_t i = 0; i < sizeof da / sizeof *da; i++) if (da[i] & 7 || da[i] < b->constants_end || da[i] >= b->exe_end) return "a piece of data is outside the data";
    uint8_t first[16], now[16];
    if (!l->file(l->c, p[0].at + b->update, first, 8) || memcmp(first, head, 8)) return "the function that runs once per frame does not begin as expected";
    for (size_t i = 0; l->code && !loaded && i < sizeof fn / sizeof *fn; i++)
        if (!l->file(l->c, p[0].at + fn[i], first, 16) || !l->code(l->c, fn[i], now, 16) || memcmp(first, now, 16)) return "the code of the open game is not the one in the installed file";
    b->exe_size = size;
    return NULL;
}
#endif
