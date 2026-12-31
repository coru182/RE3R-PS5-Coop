#ifndef PLATFORM_H
#define PLATFORM_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#define VIVA_MAGIC "RE2VIVA1"
typedef struct { char magic[8]; uint64_t mapbase, tdb, size; uint32_t fw, pid; char title[16]; uint8_t pad[8]; } VivaHeader;
_Static_assert(sizeof(VivaHeader) == 64, "header");

/* What differs between the console and the PC tests. */
typedef struct { int pid; char title[16]; } Proc;
int plat_games(Proc *out, int max);                       /* running games */
typedef struct { uint64_t start, end; int prot; } Region;
uint64_t plat_mapbase(int pid);                           /* start of the executable, 0 on failure */
int plat_regions(int pid, Region *out, int max);          /* memory map, -1 on failure */
bool plat_read(int pid, uint64_t addr, void *buf, size_t n);
const char *plat_reader(void);                            /* which read method worked */
/* 0 = everything was written; otherwise an error code.
 * how: 1 = mdbg, 2 = mdbg after enabling writes, 3 = from the kernel, through physical memory. */
int plat_write(int how, int pid, uint64_t addr, const void *buf, size_t n);
uint64_t plat_sym(int pid, const char *name);             /* address of a system function in the game, 0 if absent */
int plat_exec(int pid, uint64_t addr, size_t n);          /* makes a region executable; 0 = ok */
bool plat_peek(int pid, uint64_t addr, void *buf, size_t n);  /* reads through physical memory */
size_t plat_peek_run(int pid, uint64_t addr, void *buf, size_t n);   /* like plat_peek, but reads whatever is contiguous; 0 = page absent */
int plat_protection(int pid, uint64_t addr);              /* protection of a page, -1 on failure */
uint32_t plat_firmware(void);
long long plat_exe_file(const char *title, void *head, size_t n);  /* reads the start of the installed eboot.bin (the file, not the memory); returns its size, -1 on failure */
bool plat_exe_find(const char *title, const void *what, size_t n, void *out, size_t m, uint64_t *at);   /* looks for some bytes in that file and copies the m that start there */
bool plat_exe_read(const char *title, uint64_t at, void *buf, size_t n);   /* bytes of that file */
bool plat_version(const char *title, char *out, size_t n);  /* the version the console shows for the game */
uint64_t plat_authid(int pid);                            /* identity the program was signed with, 0 on failure */
void plat_notify(const char *msg);
const char *plat_dir(void);
void say(const char *f, ...);                             /* report */
#endif
