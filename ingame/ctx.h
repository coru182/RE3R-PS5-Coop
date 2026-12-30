/* Contexto del jugador 2: ver ctx.c */
#ifndef CTX_H
#define CTX_H
#include "arena.h"
#include "lua.h"
#include <stdbool.h>
void ctx_init(Arena *a);
void ctx_lua(lua_State *L);                      /* deja la tabla __ctx */
bool ctx_owns(uint64_t obj);                     /* el objeto es de un componente del jugador 2 */
void ctx_enter(void);
void ctx_leave(void);
void ctx_panic(void);                            /* deja todo como lo tenia el juego y no vuelve a cambiar nada */
#endif
