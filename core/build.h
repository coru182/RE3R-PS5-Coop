/* What changes from one build of RE3 to another: where things are, measured from the start of the executable.
 * payload/game_version.h has the builds that have been played, and payload/find_build.h works out any other. */
#ifndef BUILD_H
#define BUILD_H
#include <stdint.h>
typedef struct {
    uint32_t types, methods;                    /* how many the type database has */
    uint64_t tdb, data_end;                     /* where it is, and where the segment it is in ends in the file */
    uint64_t code_end;                          /* from here to the end of its last page there is room for the bridge */
    uint64_t constants, constants_end;          /* read-only data: the names */
    uint64_t exe_end;                           /* end of what the executable takes in memory */
    uint64_t ptrs, ptrs_end;                    /* unused tail of a page, for the pointers of the hooks */
    uint32_t update_id, gui_update_id, flow_update_id, n_wrappers;
    uint64_t update, gui_update, flow_update;   /* InputSystem:update (once per frame), GUIMaster:update, MainFlowManager:update */
    uint64_t f_context, f_addref, f_release, f_resource, f_res_addref, f_begin, f_locals, f_end;   /* engine functions */
    uint64_t g_app, g_vm, g_resmgr, g_types, g_wrappers;                                           /* engine data */
    int64_t exe_size; uint64_t exe_hash;        /* the installed eboot.bin: its size, and a hash of its header */
} Build;
#define SLOT_IN_TDB 0xE8                        /* where the game and the loader meet: 8 padding bytes between the header of the type database and its table of modules (+0xF0) */
enum { BRIDGE_ROOM = 0x100, NEAR_STEP = 48, EXE_PAGE = 0x4000 };      /* the bridge, and after it the hooks that have to be near the code */
static inline uint64_t round_up(uint64_t v, uint64_t to) { return (v + to - 1) & ~(to - 1); }
static inline uint64_t bridge_at(const Build *b) { return round_up(b->code_end, 0x100); }
static inline uint64_t near_end(const Build *b) { uint64_t e = round_up(b->code_end, EXE_PAGE); return e < b->constants ? e : b->constants; }
#endif
