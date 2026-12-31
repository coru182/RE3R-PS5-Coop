/* The build of RE3 this runtime was written for (PPSA03952, 87677 types). */
#ifndef GAME_VERSION_H
#define GAME_VERSION_H
#include <string.h>
#include "platform.h"
#define TDB_AT   0x752d430ull
#define N_TYPES  87677u
#define N_METH   592443u
#define SLOT_AT  (TDB_AT + 0xE8)             /* 8 padding bytes between the header and the module table (+0xF0) */
#define TEXT_END 0x5e3fbecull
#define TDB_END  0x94d3ad8ull                /* end of the data segment in the file */
#define EXE_END  0xb60c000ull                /* end of what it takes in memory */
#define UPDATE_AT 0x1f0aa30ull               /* InputSystem:update, once per frame */
#define UPDATE_ID 160256u
static const uint8_t UPDATE_HEAD[8] = {0x55, 0x48, 0x89, 0xE5, 0x41, 0x57, 0x41, 0x56};
#define NEAR_AT  0x5e3fd00ull                /* hooks next to the code: only a few, for the ones that cannot be moved far */
#define PTRS_AT  0xb609c00ull                /* pointers of the others: tail of the last data page, zeroed */
#define CAVE_AT  0x5e3fc00ull                /* free up to 0x5e40000 (1024 bytes) */
#define EXE_SIZE 181588960ll                 /* the supported eboot.bin: size and hash of its header */
#define EXE_HEAD 0x560
#define EXE_HASH 0xec2243f023f1c33bull
static const struct { const char *name; uint32_t method; uint64_t at; } target[] = {
    {"InputSystem:update", 160256, 0x1f0aa30}, {"GUIMaster:update", 157224, 0x17ba8b0}, {"MainFlowManager:update", 65098, 0x1d1d6f0}};
static inline bool rd64(int pid, uint64_t a, uint64_t *v) { return plat_read(pid, a, v, 8); }
/* The releases for America and for Europe. What decides is the executable, not this. */
static inline bool is_re3(const char *title) { return !strcmp(title, "PPSA03952") || !strcmp(title, "PPSA03953"); }
/* From the first EXE_HEAD bytes of the installed file: segments, how many are marked as encrypted, and the hash. */
static inline void exe_head(const uint8_t *b, unsigned *ns, unsigned *enc, uint64_t *hash) {
    uint64_t x = 0xcbf29ce484222325ull;
    for (size_t i = 0; i < EXE_HEAD; i++) x = (x ^ b[i]) * 0x100000001b3ull;
    *ns = b[0x18] | b[0x19] << 8; *enc = 0; *hash = x;
    for (unsigned i = 0; i < *ns && 0x20 + i * 0x20 + 8 <= EXE_HEAD; i++) *enc += b[0x20 + i * 0x20] >> 1 & 1;
}
/* It must be exactly this executable. This is decided by reading data only: reading code pages of a
 * different build through physical memory can hang the whole console. */
static inline int same_game(int pid, uint64_t base, const char *title) {
    uint32_t h[5]; uint64_t tab, fn, x; uint8_t b[EXE_HEAD]; unsigned enc, ns;
    if (!plat_read(pid, base + TDB_AT, h, sizeof h) || memcmp(h, "TDB", 4) || h[1] != 70 || h[3] != N_TYPES || h[4] != N_METH) return 0;
    if (!rd64(pid, base + TDB_AT + 0x70, &tab)) return 0;
    if (tab < base) tab += base + TDB_AT;
    for (size_t i = 0; i < sizeof target / sizeof *target; i++)
        if (!rd64(pid, tab + target[i].method * 16ull + 8, &fn) || fn != base + target[i].at) { say("  %s is not where it was expected", target[i].name); return 0; }
    /* The identity in memory is not enough: the HEN gives decrypted games one that could be the same as an original's.
     * The installed file does tell: in an original, the segments are marked as encrypted. */
    say("  program identity: 0x%llx", (unsigned long long)plat_authid(pid));
    long long size = plat_exe_file(title, b, sizeof b);
    if (size < 0) return 3;
    exe_head(b, &ns, &enc, &x);
    say("  segments %u, encrypted %u, hash 0x%llx", ns, enc, (unsigned long long)x);
    if (enc) return 2;
    return size == EXE_SIZE && x == EXE_HASH ? 1 : 4;
}
#endif
