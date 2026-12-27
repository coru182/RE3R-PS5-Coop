/* Lector de la base de tipos (TDB v69/v70/v71) de RE Engine en PS5.
 * Solo necesita un puntero al inicio de la TDB: sirve igual con el archivo
 * cargado en la PC que con el juego en memoria. */
#ifndef TDB_H
#define TDB_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    const uint8_t *base;
    size_t avail;               /* bytes legibles desde base */
    uint32_t version, ntypes, nmethods, nfields, ntimpl, nfimpl, nmimpl, nparams, strsize, bytesize, ninit;
    const uint8_t *types, *timpl, *methods, *mimpl, *fields, *fimpl, *params, *bytes, *init;
    const char *strings;
    uint32_t strmask;
    uint64_t fnbase;            /* v71: punto desde el que se miden las funciones; 0 = todavia no se sabe */
    char **full;                /* nombre completo por tipo */
    uint32_t *hash, hashmask;
} Tdb;

/* Devuelve NULL si todo salio bien, o el motivo del fallo. */
const char *tdb_open(Tdb *t, const void *base, size_t avail);
/* Igual, para una copia: live es la direccion que tenia la TDB dentro del juego. */
const char *tdb_open_at(Tdb *t, const void *base, size_t avail, uint64_t live);
/* Bytes que ocupa la TDB, leyendo solo su cabecera (0x100 bytes). 0 = no es valida. */
uint64_t tdb_measure(const void *header, uint64_t live);
void tdb_close(Tdb *t);

/* Indice 0 = "no existe". */
uint32_t tdb_find_type(const Tdb *t, const char *full_name);
const char *tdb_type_name(const Tdb *t, uint32_t ty);
const char *tdb_type_ns(const Tdb *t, uint32_t ty);
uint32_t tdb_type_parent(const Tdb *t, uint32_t ty);
uint32_t tdb_type_declaring(const Tdb *t, uint32_t ty);
uint32_t tdb_type_size(const Tdb *t, uint32_t ty);
uint32_t tdb_type_fqn(const Tdb *t, uint32_t ty);
int tdb_type_objkind(const Tdb *t, uint32_t ty);   /* 1 objeto 2 array 3 string 4 delegate 5 valor */
const void *tdb_type_vt(const Tdb *t, uint32_t ty);
bool tdb_is_a(const Tdb *t, uint32_t ty, uint32_t other);
uint32_t tdb_type_methods(const Tdb *t, uint32_t ty, uint32_t *count);
uint32_t tdb_type_fields(const Tdb *t, uint32_t ty, uint32_t *count);

/* name: "metodo" o "metodo(Tipo, Tipo)". Busca tambien en los padres. */
uint32_t tdb_find_method(const Tdb *t, uint32_t ty, const char *name);
const char *tdb_method_name(const Tdb *t, uint32_t m);
uint32_t tdb_method_declaring(const Tdb *t, uint32_t m);
uint32_t tdb_method_invoke_id(const Tdb *t, uint32_t m);      /* que envoltorio del juego sabe llamarla */
uint32_t tdb_method_nparams(const Tdb *t, uint32_t m);
uint32_t tdb_method_param_type(const Tdb *t, uint32_t m, uint32_t i);
uint32_t tdb_method_return(const Tdb *t, uint32_t m);
uint32_t tdb_method_flags(const Tdb *t, uint32_t m);
int32_t tdb_method_encoded(const Tdb *t, uint32_t m);         /* v71: distancia guardada, 0 = sin codigo */
const void *tdb_method_function(const Tdb *t, uint32_t m);  /* NULL hasta que el juego arranca */

uint32_t tdb_find_field(const Tdb *t, uint32_t ty, const char *name);
const char *tdb_field_name(const Tdb *t, uint32_t f);
uint32_t tdb_field_declaring(const Tdb *t, uint32_t f);
uint32_t tdb_field_type(const Tdb *t, uint32_t f);
uint32_t tdb_field_flags(const Tdb *t, uint32_t f);
uint32_t tdb_field_offset(const Tdb *t, uint32_t f);        /* desde el inicio de los campos */
const void *tdb_field_literal(const Tdb *t, uint32_t f);    /* valor de una constante, o NULL */
#define TDB_STATIC 0x10
#endif
