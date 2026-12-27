#ifndef HOOKENG_H
#define HOOKENG_H
#include "arena.h"
#include "recore.h"
void hooks_init(Arena *a, ReBackend *b, const Tdb *t);
void hooks_core(ReCore *c);
void hooks_commit(void);                         /* publica los hooks pedidos desde la ultima vez */
bool entries_install(void (*on_frame_end)(void));   /* engancha los momentos del cuadro */
void entries_remove(void);
/* Un solo hilo del juego a la vez puede usar Lua. Devuelve false si estuvo ocupado demasiado tiempo. */
bool lua_enter(void);
void lua_leave(void);
#endif
