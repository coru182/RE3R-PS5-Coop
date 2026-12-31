/* The builds of RE3 that have been played with the mod, and how to tell that one of them is open. */
#ifndef GAME_VERSION_H
#define GAME_VERSION_H
#include <stdio.h>
#include <string.h>
#include "build.h"
#include "platform.h"
/* The first one: PPSA03952, 87677 types. The simulated game and the diagnostic tools are made for it. */
#define TDB_AT   0x752d430ull
#define N_TYPES  87677u
#define N_METH   592443u
#define SLOT_AT  (TDB_AT + SLOT_IN_TDB)
#define TEXT_END 0x5e3fbecull
#define TDB_END  0x94d3ad8ull
#define EXE_END  0xb60c000ull
#define UPDATE_AT 0x1f0aa30ull
#define UPDATE_ID 160256u
#define CAVE_AT  0x5e3fc00ull                /* free up to 0x5e40000 (1024 bytes) */
static const Build KNOWN[] = {
    {.types = N_TYPES, .methods = N_METH, .tdb = TDB_AT, .data_end = TDB_END, .code_end = TEXT_END, .constants = 0x5e40000, .constants_end = 0x6b5c000,
     .exe_end = EXE_END, .ptrs = 0xb609c00, .ptrs_end = EXE_END, .update_id = UPDATE_ID, .gui_update_id = 157224, .flow_update_id = 65098, .n_wrappers = 6090,
     .update = UPDATE_AT, .gui_update = 0x17ba8b0, .flow_update = 0x1d1d6f0,
     .f_context = 0x23129f0, .f_addref = 0x23103c0, .f_release = 0x2310810, .f_resource = 0x233d370, .f_res_addref = 0x2339090, .f_begin = 0x2328f80, .f_locals = 0x2329b10, .f_end = 0x2328fe0,
     .g_app = 0x95809e0, .g_vm = 0x95809f0, .g_resmgr = 0x95809e8, .g_types = 0x95c57c0, .g_wrappers = 0x6ca0010, .exe_size = 181588960, .exe_hash = 0xec2243f023f1c33b},
};
#ifndef NKNOWN                               /* the tests build it with none, to see what happens with a new one */
#define NKNOWN ((int)(sizeof KNOWN / sizeof *KNOWN))
#endif
#define EXE_HEAD 0x560                       /* what is hashed of the installed file: its header */
static const uint8_t UPDATE_HEAD[8] = {0x55, 0x48, 0x89, 0xE5, 0x41, 0x57, 0x41, 0x56};
static inline bool rd64(int pid, uint64_t a, uint64_t *v) { return plat_read(pid, a, v, 8); }
/* PPSA03952 America, 3 Europe, 4 Asia, 5 and 6 Japan. What decides is the executable, not this. */
static inline bool is_re3(const char *title) { return !strncmp(title, "PPSA0395", 8) && title[8] >= '2' && title[8] <= '6' && !title[9]; }
/* From the first EXE_HEAD bytes of the installed file: segments, how many are marked as encrypted, and the hash. A plain ELF has no such marks. */
static inline void exe_head(const uint8_t *b, unsigned *ns, unsigned *enc, uint64_t *hash) {
    uint64_t x = 0xcbf29ce484222325ull;
    for (size_t i = 0; i < EXE_HEAD; i++) x = (x ^ b[i]) * 0x100000001b3ull;
    *ns = memcmp(b, "\x7f" "ELF", 4) ? b[0x18] | b[0x19] << 8 : 0; *enc = 0; *hash = x;
    for (unsigned i = 0; i < *ns && 0x20 + i * 0x20 + 8 <= EXE_HEAD; i++) *enc += b[0x20 + i * 0x20] >> 1 & 1;
}
static inline bool same_place(const Build *a, const Build *b) {      /* the same program, whatever package it came in */
    Build x = *a, y = *b;
    x.exe_size = y.exe_size = 0; x.exe_hash = y.exe_hash = 0;
    return !memcmp(&x, &y, sizeof x);
}
static inline void build_text(const Build *b, char s[3][500]) {      /* as KNOWN has it */
    #define L(x) (unsigned long long)b->x
    snprintf(s[0], 500, "    {.types = %u, .methods = %u, .tdb = 0x%llx, .data_end = 0x%llx, .code_end = 0x%llx, .constants = 0x%llx, .constants_end = 0x%llx, .exe_end = 0x%llx, .ptrs = 0x%llx, .ptrs_end = 0x%llx, .update_id = %u, .gui_update_id = %u, .flow_update_id = %u, .n_wrappers = %u,",
        b->types, b->methods, L(tdb), L(data_end), L(code_end), L(constants), L(constants_end), L(exe_end), L(ptrs), L(ptrs_end), b->update_id, b->gui_update_id, b->flow_update_id, b->n_wrappers);
    snprintf(s[1], 500, "     .update = 0x%llx, .gui_update = 0x%llx, .flow_update = 0x%llx, .f_context = 0x%llx, .f_addref = 0x%llx, .f_release = 0x%llx, .f_resource = 0x%llx, .f_res_addref = 0x%llx, .f_begin = 0x%llx, .f_locals = 0x%llx, .f_end = 0x%llx,",
        L(update), L(gui_update), L(flow_update), L(f_context), L(f_addref), L(f_release), L(f_resource), L(f_res_addref), L(f_begin), L(f_locals), L(f_end));
    snprintf(s[2], 500, "     .g_app = 0x%llx, .g_vm = 0x%llx, .g_resmgr = 0x%llx, .g_types = 0x%llx, .g_wrappers = 0x%llx, .exe_size = %lld, .exe_hash = 0x%llx},", L(g_app), L(g_vm), L(g_resmgr), L(g_types), L(g_wrappers), (long long)b->exe_size, L(exe_hash));
    #undef L
}
/* One of the known builds is open: 1 and which one. It must be exactly that executable, and this is decided by reading data only: reading
 * code pages of an encrypted one through physical memory can hang the whole console.
 * 0: none of them. 2: it is encrypted. 3: the file could not be read. 4: the file is another one. */
static inline int same_game(int pid, uint64_t base, const char *title, const Build **which) {
    uint32_t h[5]; uint64_t tab, fn, x; uint8_t b[EXE_HEAD]; unsigned enc, ns; const Build *k = NULL;
    for (int i = 0; i < NKNOWN && !k; i++)
        if (plat_read(pid, base + KNOWN[i].tdb, h, sizeof h) && !memcmp(h, "TDB", 4) && h[1] == 70 && h[3] == KNOWN[i].types && h[4] == KNOWN[i].methods) k = &KNOWN[i];
    if (!k || !rd64(pid, base + k->tdb + 0x70, &tab)) return 0;
    if (tab < base) tab += base + k->tdb;
    const struct { const char *name; uint32_t id; uint64_t at; } f[] = {{"InputSystem:update", k->update_id, k->update}, {"GUIMaster:update", k->gui_update_id, k->gui_update}, {"MainFlowManager:update", k->flow_update_id, k->flow_update}};
    for (int i = 0; i < 3; i++)
        if (!rd64(pid, tab + f[i].id * 16ull + 8, &fn) || fn != base + f[i].at) { say("  %s is not where it was expected", f[i].name); return 0; }
    /* The identity in memory is not enough: the HEN gives decrypted games one that could be the same as an original's.
     * The installed file does tell: in an original, the segments are marked as encrypted. */
    say("  program identity: 0x%llx", (unsigned long long)plat_authid(pid));
    long long size = plat_exe_file(title, b, sizeof b);
    if (size < 0) return 3;
    exe_head(b, &ns, &enc, &x);
    say("  segments %u, encrypted %u, hash 0x%llx", ns, enc, (unsigned long long)x);
    if (enc) return 2;
    *which = k;
    return size == k->exe_size && x == k->exe_hash ? 1 : 4;
}
#endif
