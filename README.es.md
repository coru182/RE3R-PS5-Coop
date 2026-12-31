<p align="center">
  <img src="docs/images/banner.jpg" alt="RE3R PS5 Co-op: dos jugadores, un sillón, pantalla dividida">
</p>

<p align="center">
  <b>Co-op local en pantalla dividida para el remake de Resident Evil 3, nativo en PS5.</b><br>
  Una consola, dos controles, sin PC en el medio.
</p>

<p align="center"><a href="README.md">English</a></p>

---

Raccoon City es más fácil con compañía. El jugador 1 juega la campaña de siempre, el jugador 2 agarra el segundo control y se suma como Carlos, el mismo que se maneja en la campaña, con su propia cámara, sus armas y su inventario, y la pantalla se parte en dos. Cuando el jugador 2 se va, el juego vuelve a ser el de siempre.

<p align="center">
  <img src="docs/images/split-screen.webp" width="880" alt="Pantalla dividida capturada en PS5: Jill a la izquierda, Carlos disparando un rifle a la derecha">
  <br><sub>Capturado en una PS5 Pro. Brillo aumentado para que se vea mejor.</sub>
</p>

> [!WARNING]
> **Es una versión alfa.** El comienzo del juego ya se jugó de a dos, la campaña completa todavía no: las zonas siguientes, las escenas y los jefes están poco probados o sin probar. El mod modifica la memoria del juego abierto, así que puede cerrarlo o colgar la consola. **Usá una partida que no te importe perder.**

## Requisitos

- Una PS5 que ya pueda ejecutar payloads ELF. Probado en PS5 Pro con firmware 14.23.
- Resident Evil 3 de PS5, `PPSA03952`, en la versión compatible: un ejecutable descifrado con **87677 tipos**. Con cualquier otro, el programa avisa y no modifica nada.
- Dos controles, cada uno con un usuario distinto (puede ser un invitado).

## Cómo se usa

1. Bajá `re3coop.elf` de [Releases](../../releases), o [compilalo](docs/development.md#building).
2. Abrí el juego con los dos controles prendidos y quedate en el menú principal.
3. Mandá `re3coop.elf` a tu cargador de ELF, normalmente en el puerto 9021.
4. Esperá el aviso "Mod listo" y cargá una partida con el control del jugador 1. El otro es el del jugador 2.
5. El jugador 2 entra manteniendo el **panel táctil** y apretando **Options** en el segundo control.

Los pasos 2 a 5 se repiten cada vez que abrís el juego. Con el trazado de rayos prendido no se puede dividir la pantalla: el mod lo apaga mientras juega el jugador 2 y después lo vuelve a prender. Si cerrás el juego sin que haya salido el jugador 2, revisá esa opción la próxima vez: puede haber quedado apagada.

## Controles

El jugador 1 usa los controles de siempre.

| Acción | Quién | Botones |
|---|---|---|
| Entrar / salir | Jugador 2 | Mantener el **panel táctil** y apretar **Options** |
| Menú de opciones | Cualquiera | Mantener **L3 + R3** un segundo |
| Volver al lado del jugador 1 | Jugador 2 | Tocar **L3 + R3** |
| Moverse / mirar | Jugador 2 | **Stick izquierdo** / **stick derecho** |
| Apuntar / disparar / recargar | Jugador 2 | **L2** / **R2** / **Cuadrado** |
| Levantar un objeto | Jugador 2 | **X** |
| Inventario | Jugador 2 | **Triángulo**. La cruceta elige, **X** abre los comandos (equipar, usar, combinar, dar, acceso rápido), **Cuadrado** mueve un objeto y **Círculo** vuelve. El juego no se pausa |
| Darle algo al otro | Cualquiera | En el inventario, **X** sobre el objeto y después *Dar a Carlos* o *Dar a Jill*. Izquierda y derecha eligen cuántos. No importa a qué distancia estén |
| Accesos rápidos a armas y curas | Jugador 2 | **Cruceta**. Se asignan en el inventario |
| Arma siguiente / usar una cura | Jugador 2 | **L1 + flecha arriba** / **L1 + flecha izquierda** |
| Soltarse de un agarre | Jugador 2 | Tocar **X** varias veces |
| Abrir una puerta | Jugador 2 | Caminar contra ella |
| Pasar por una persiana a medio abrir o un hueco angosto | Jugador 2 | **X** al lado |
| Esquivar / media vuelta | Jugador 2 | **R1** / **stick izquierdo atrás + Círculo**, igual que el jugador 1. Como en la campaña, Jill se corre y Carlos embiste y, si es justo a tiempo, pega una piña |
| Centrar la cámara | Jugador 2 | **R3** |
| Levantar al jugador 2 | Jugador 1 | Quedarse al lado unos segundos |

**Quién es el jugador 2.** Carlos mientras el jugador 1 es Jill, y Jill mientras el jugador 1 es Carlos. Si en ese momento la historia tiene su propio acompañante, sigue por su cuenta, así que puede haber dos iguales por un rato.

**Qué se puede dar.** Balas, curas, lo que se mezcla, granadas y las armas que el otro sabe usar. Lo que necesita la historia queda siempre en el jugador 1. El arma que el jugador 2 tiene en la mano se da después de cambiar a otra, y siempre se queda con una. Cada uno tiene su cuchillo. Las primeras pistolas y el lanzagranadas de Jill no tienen animaciones para Carlos, así que se quedan con Jill.

## Opciones y problemas

Las opciones se cambian en el menú y quedan en `/data/re3core/data/coop_settings.json`. Las balas, las curas y los accesos del jugador 2 están en `player2.json`, en la misma carpeta, y son los mismos para todas las partidas. Qué significa cada valor y cada aviso está en la versión en inglés: [Settings](README.md#settings) y [Troubleshooting](README.md#troubleshooting).

Si el jugador 2 queda trabado o deja de moverse, por ejemplo después de una escena, que salga y vuelva a entrar. Vuelve como un personaje nuevo al lado del jugador 1.

Cada vez que corre escribe un informe en `/data/re3core/re3coop.txt`, y guarda el anterior como `re3coop_prev.txt`. Si algo falla, abrí un [issue](../../issues) y adjuntalo.

## Estado

La lista de lo que anda y lo que falta está en la [tabla en inglés](README.md#status), y los cambios de cada prueba en el [changelog](CHANGELOG.md).

## Licencia

[GPL-3.0](LICENSE). Proyecto de fans, sin relación con Capcom ni Sony Interactive Entertainment. Resident Evil es una marca de Capcom. Usalo bajo tu propio riesgo.
