<p align="center">
  <img src="docs/images/banner.jpg" alt="RE3R PS5 Co-op: dos jugadores, un sillón, pantalla dividida">
</p>

<p align="center">
  <b>Co-op local en pantalla dividida para el remake de Resident Evil 3, nativo en PS5.</b><br>
  Una consola, dos controles, sin PC en el medio.
</p>

<p align="center"><a href="README.md">English</a></p>

---

Raccoon City es más fácil con compañía. El jugador 1 juega la campaña de siempre, el jugador 2 agarra el segundo control y se suma como Carlos, con su propia cámara y su arma, y la pantalla se parte en dos.

<p align="center">
  <img src="docs/images/split-screen.webp" width="880" alt="Pantalla dividida capturada en PS5: Jill a la izquierda, Carlos disparando un rifle a la derecha">
  <br><sub>Capturado en una PS5 Pro. Brillo aumentado para que se vea mejor.</sub>
</p>

> [!WARNING]
> **En desarrollo.** Las primeras calles ya se juegan de a dos, pero la campaña completa todavía no: algunos cambios de zona, las escenas y los jefes todavía están a prueba. El programa modifica la memoria del juego, así que puede cerrarlo o colgar la consola. **Usá una partida que no te importe perder.**

## Requisitos

- Una PS5 que ya pueda ejecutar payloads ELF. Probado en PS5 Pro con firmware 14.23.
- Resident Evil 3 de PS5, `PPSA03952`, en la versión compatible: la que tiene **87677 tipos**. Con cualquier otra, el programa avisa y no modifica nada.
- Dos controles.

## Cómo se usa

1. Compilá `re3coop.elf`. Los pasos están en la [versión en inglés](README.md#getting-started); todavía no hay descargas.
2. Abrí el juego con los dos controles prendidos y quedate en el menú principal.
3. Mandá `re3coop.elf` a tu cargador de ELF, normalmente en el puerto 9021.
4. Esperá el aviso en pantalla y cargá una partida. El jugador 2 aparece al lado del jugador 1.

Los pasos 2 a 4 se repiten cada vez que abrís el juego. El trazado de rayos se apaga con la opción del propio juego; si lo querés para jugar solo, volvé a prenderlo en las opciones.

## Controles del jugador 2

| Acción | Botones |
|---|---|
| Moverse / mirar | **Stick izquierdo** / **stick derecho** |
| Apuntar / disparar | **L2** / **R2** |
| Recargar | **Cuadrado** |
| Levantar un objeto | **X** |
| Accesos rápidos a armas y curas | **Cruceta**. Se asignan desde el inventario |
| Usar una cura | **L1 + flecha izquierda** |
| Arma siguiente | **L1 + flecha arriba** |
| Inventario | **Triángulo**. Cruceta para elegir, **X** para los comandos (equipar, usar, combinar, acceso rápido), **Círculo** para volver, **Cuadrado** para mover un objeto, **L3** para alternar entre las piezas del juego y el dibujo del mod. El juego no se pausa |
| Volver al lado del jugador 1 | **L1 + flecha abajo** |
| Soltarse de un agarre | Tocar **X** varias veces |
| Abrir una puerta | Caminar contra ella |
| Pasar por una persiana a medio abrir o un hueco angosto | **X** al lado |

Para levantar al jugador 2, el jugador 1 se queda al lado unos segundos.

## Estado

La lista de lo que anda y lo que falta está en la [tabla en inglés](README.md#status), y los cambios de cada prueba en el [changelog](CHANGELOG.md).

## Licencia

[GPL-3.0](LICENSE). Proyecto de fans, sin relación con Capcom ni Sony Interactive Entertainment. Resident Evil es una marca de Capcom. Usalo bajo tu propio riesgo.
