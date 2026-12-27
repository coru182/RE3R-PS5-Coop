#ifndef RECORE_H
#define RECORE_H
#include "lua.h"
#include "tdb.h"

/* Lo unico que cambia entre la PC y la consola. Todo puede ser NULL. */
typedef struct {
    void *ctx;
    /* Llaman al juego. Dejan un valor en la pila Lua y devuelven true; false = no disponible. */
    bool (*invoke)(void *ctx, lua_State *L, uint32_t method, uint64_t obj, int first_arg, int nargs);
    bool (*get_field)(void *ctx, lua_State *L, uint32_t field, uint64_t obj);
    bool (*set_field)(void *ctx, lua_State *L, uint32_t field, uint64_t obj, int value_idx);
    /* Lo mismo, pero sobre un valor suelto que esta en memoria propia. */
    bool (*get_raw)(void *ctx, lua_State *L, uint32_t type, const void *p);
    bool (*set_raw)(void *ctx, lua_State *L, uint32_t type, void *p, int value_idx);
    uint64_t (*singleton)(void *ctx, const char *type, bool native);
    bool (*hook)(void *ctx, uint32_t method, int hook_id);
    bool (*readable)(void *ctx, uint64_t addr, size_t n);
    uint32_t (*object_type)(void *ctx, uint64_t addr);       /* tipo de un objeto vivo, 0 si no lo es */
    uint64_t (*runtime_type)(void *ctx, uint32_t type);      /* objeto System.Type de un tipo */
    uint64_t (*new_string)(void *ctx, const char *s, size_t n);
    bool (*array)(void *ctx, lua_State *L, uint64_t arr, int64_t i);  /* i < 0: deja la cantidad; si no, el elemento */
    uint64_t (*new_instance)(void *ctx, uint32_t type);
    uint64_t (*resource)(void *ctx, const char *type, const char *path);
    uint64_t (*holder)(void *ctx, uint64_t res, uint32_t type);
    /* force: siempre; si no, solo si el objeto ya es compartido. Devuelve si tomo una referencia. */
    bool (*retain)(void *ctx, uint64_t obj, bool force);
    void (*release)(void *ctx, uint64_t obj);
    bool dry;                                                /* ensayo: no escribir en el juego */
    void (*log)(void *ctx, const char *level, const char *msg);
} ReBackend;

typedef struct ReCore ReCore;
ReCore *recore_new(const Tdb *t, const ReBackend *b, const char *data_dir);
void recore_free(ReCore *c);
lua_State *recore_lua(ReCore *c);
bool recore_load(ReCore *c, const char *chunk, size_t n, const char *name);
/* evento: "frame", "draw_ui", "reset", "pre:Nombre", "post:Nombre". Devuelve la cantidad de errores. */
int recore_fire(ReCore *c, const char *event);
void recore_report(ReCore *c);
int recore_errors(const ReCore *c);
void recore_fail(ReCore *c, const char *msg);                /* anota un error de un hook */
int recore_missing(ReCore *c);
/* Para el backend: pasar valores entre Lua y el juego. n: 2, 3, 4; 5 = cuaternion (x,y,z,w). */
void recore_push_vec(lua_State *L, int n, const float *v);
void recore_push_value(lua_State *L, uint32_t type, const void *data, size_t n);
void recore_count(lua_State *L, const char *group, const char *key);
void recore_push_object(lua_State *L, uint64_t addr, uint32_t type);
const void *recore_to_value(lua_State *L, int i, uint32_t type, size_t *n);   /* bytes de un valor de ese tipo, o NULL */
const float *recore_to_vec(lua_State *L, int i);
uint64_t recore_to_addr(lua_State *L, int i);
#endif
