/* Context of player 2: see ctx.c */
#ifndef CTX_H
#define CTX_H
#include "arena.h"
#include "lua.h"
#include <stdbool.h>
void ctx_init(Arena *a);
void ctx_lua(lua_State *L);                      /* leaves the table __ctx */
bool ctx_owns(uint64_t obj);                     /* the object belongs to a component of player 2 */
void ctx_enter(void);
void ctx_leave(void);
void ctx_panic(void);                            /* leaves everything as the game had it and changes nothing again */
extern uint64_t ctx_long;                        /* how long a turn is waited for, in ticks of the processor; only the test changes it */
#endif
