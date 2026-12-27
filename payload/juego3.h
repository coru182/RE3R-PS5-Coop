/* Datos del RE3 analizado (PPSA03952, TDB 70, eboot.bin descifrado de C:\RE MODs\RE3). */
#ifndef JUEGO3_H
#define JUEGO3_H
#include <string.h>
#include "viva.h"
#define TDB_AT   0x752d430ull
#define N_TYPES  87677u
#define N_METH   592443u
#define SLOT_AT  (TDB_AT + 0xE8)             /* 8 bytes en cero entre la cabecera y las tablas */
#define TEXT_END 0x5e3fbecull
#define TDB_END  0x94d3ad8ull                /* fin del segmento de datos en el archivo */
#define EXE_END  0xb60c000ull                /* fin de lo que ocupa en memoria */
#define UPDATE_AT 0x1f0aa30ull               /* InputSystem:update, una vez por cuadro */
#define UPDATE_ID 160256u
static const uint8_t UPDATE_HEAD[8] = {0x55, 0x48, 0x89, 0xE5, 0x41, 0x57, 0x41, 0x56};
#define NEAR_AT  0x5e3fd00ull                /* hooks junto al codigo: son pocos, para los que no se pueden llevar lejos */
#define PTRS_AT  0xb609c00ull                /* punteros de los demas: cola de la ultima pagina de datos, en cero */
#define CAVE_AT  0x5e3fc00ull                /* libre hasta 0x5e40000 (1024 bytes) */
#define EXE_SIZE 181588960ll                 /* el eboot.bin analizado: tamano y huella de su cabecera */
#define EXE_HEAD 0x560
#define EXE_HASH 0xec2243f023f1c33bull
static const struct { const char *name; uint32_t method; uint64_t at; } target[] = {
    {"InputSystem:update", 160256, 0x1f0aa30}, {"GUIMaster:update", 157224, 0x17ba8b0}, {"MainFlowManager:update", 65098, 0x1d1d6f0}};
static inline bool rd64(int pid, uint64_t a, uint64_t *v) { return plat_read(pid, a, v, 8); }
/* Se decide leyendo solo datos: leer el codigo de un juego original en memoria fisica colgo la
 * consola con RE4. 0 = no es, 1 = es el descifrado, 2 = cifrado (original),
 * 3 = no se pudo leer el archivo instalado, 4 = descifrado, pero otro archivo. */
static inline int same_game(int pid, uint64_t base, const char *title) {
    uint32_t h[5]; uint64_t tab, fn, x = 0xcbf29ce484222325ull; uint8_t b[EXE_HEAD]; unsigned enc = 0, ns;
    if (!plat_read(pid, base + TDB_AT, h, sizeof h) || memcmp(h, "TDB", 4) || h[1] != 70 || h[3] != N_TYPES || h[4] != N_METH) return 0;
    if (!rd64(pid, base + TDB_AT + 0x70, &tab)) return 0;
    if (tab < base) tab += base + TDB_AT;
    for (size_t i = 0; i < sizeof target / sizeof *target; i++)
        if (!rd64(pid, tab + target[i].method * 16ull + 8, &fn) || fn != base + target[i].at) { say("  %s no esta donde se esperaba", target[i].name); return 0; }
    /* La identidad en memoria no alcanza: el HEN le pone a los descifrados una que podria ser igual a la de un original.
     * El archivo instalado si lo dice: en un original los segmentos figuran cifrados. */
    say("  identidad del programa: 0x%llx", (unsigned long long)plat_authid(pid));
    long long size = plat_exe_file(title, b, sizeof b);
    if (size < 0) return 3;
    for (size_t i = 0; i < sizeof b; i++) x = (x ^ b[i]) * 0x100000001b3ull;
    ns = b[0x18] | b[0x19] << 8;
    for (unsigned i = 0; i < ns && 0x20 + i * 0x20 + 8 <= sizeof b; i++) enc += b[0x20 + i * 0x20] >> 1 & 1;
    say("  segmentos %u, cifrados %u, huella 0x%llx", ns, enc, (unsigned long long)x);
    if (enc) return 2;
    return size == EXE_SIZE && x == EXE_HASH ? 1 : 4;
}
#endif
