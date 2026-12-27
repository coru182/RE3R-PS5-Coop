#ifndef GAME_H
#define GAME_H
#include "recore.h"
/* Solo valida mientras se atiende un cuadro: el contexto pertenece al hilo que llama. */
void *game_context(void *ctx);                  /* devuelve el anterior */
void game_backend(ReBackend *b, const Tdb *t, void *arena);
void *game_thread_context(void);                /* contexto del hilo actual */
void game_frame_enter(void *c);
void game_frame_leave(void *c);
void game_drain(void);                          /* libera lo pendiente; solo en el hilo principal */
uint32_t game_type_of(uint64_t obj);
/* La funcion devuelve una estructura por memoria (agrega un primer argumento). */
bool game_returns_memory(uint32_t type);
extern uint32_t game_calls, game_exceptions;
#endif
