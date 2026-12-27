#ifndef VIVA_H
#define VIVA_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#define VIVA_MAGIC "RE2VIVA1"
typedef struct { char magic[8]; uint64_t mapbase, tdb, size; uint32_t fw, pid; char title[16]; uint8_t pad[8]; } VivaHeader;
_Static_assert(sizeof(VivaHeader) == 64, "cabecera");

/* Lo que cambia entre la consola y la prueba en PC. */
typedef struct { int pid; char title[16]; } Proc;
int plat_games(Proc *out, int max);                       /* juegos abiertos */
typedef struct { uint64_t start, end; int prot; } Region;
uint64_t plat_mapbase(int pid);                           /* inicio del ejecutable, 0 si falla */
int plat_regions(int pid, Region *out, int max);          /* mapa de memoria, -1 si falla */
bool plat_read(int pid, uint64_t addr, void *buf, size_t n);
const char *plat_reader(void);                            /* que metodo de lectura funciono */
/* Solo la usa la prueba del hook. 0 = se escribio todo; si no, un codigo de error.
 * how: 1 = mdbg, 2 = mdbg habilitando antes la escritura, 3 = desde el kernel, en memoria fisica. */
int plat_write(int how, int pid, uint64_t addr, const void *buf, size_t n);
uint64_t plat_sym(int pid, const char *name);             /* direccion de una funcion del sistema en el juego, 0 si no esta */
int plat_exec(int pid, uint64_t addr, size_t n);          /* permite ejecutar una zona; 0 = bien */
bool plat_peek(int pid, uint64_t addr, void *buf, size_t n);  /* lee en memoria fisica */
size_t plat_peek_run(int pid, uint64_t addr, void *buf, size_t n);   /* como plat_peek, pero lee lo que haya seguido; 0 = pagina ausente */
int plat_protection(int pid, uint64_t addr);              /* permisos de una pagina, -1 si falla */
uint32_t plat_firmware(void);
long long plat_exe_file(const char *title, void *head, size_t n);  /* lee el comienzo del eboot.bin instalado (archivo, no memoria); devuelve su tamano, -1 si falla */
uint64_t plat_authid(int pid);                            /* identidad con que se firmo el programa, 0 si falla */
void plat_notify(const char *msg);
const char *plat_dir(void);
void say(const char *f, ...);                             /* informe */
#endif
