<p align="center">
  <img src="docs/images/banner.jpg" alt="RE3R PS5 Co-op: dos jugadores, un sillón, pantalla dividida">
</p>

<p align="center">
  <b>Co-op local en pantalla dividida para el remake de Resident Evil 3, nativo en PS5.</b><br>
  Una consola, dos controles, sin PC en el medio.
</p>

<p align="center">
  <a href="LICENSE"><img alt="Licencia: GPL-3.0" src="https://img.shields.io/badge/licencia-GPL--3.0-b3262b"></a>
  <img alt="Plataforma: PS5" src="https://img.shields.io/badge/plataforma-PS5-2b2d33">
  <img alt="Firmware probado: 14.23" src="https://img.shields.io/badge/firmware%20probado-14.23-2b2d33">
  <img alt="Estado: alfa" src="https://img.shields.io/badge/estado-alfa-c98a1b">
</p>

<p align="center">
  <a href="#cómo-se-usa">Cómo se usa</a> ·
  <a href="#controles">Controles</a> ·
  <a href="#estado">Qué anda</a> ·
  <a href="#reportar-un-problema">Reportar un problema</a> ·
  <a href="docs/how-it-works.md">Cómo funciona (en inglés)</a> ·
  <a href="README.md">English</a>
</p>

---

Raccoon City es más fácil con compañía. El jugador 1 juega la campaña de siempre, el jugador 2 agarra el segundo control y se suma como Carlos, el mismo que se maneja en la campaña, con su propia cámara, sus armas y su inventario, y la pantalla se parte en dos. Cuando el jugador 2 se va, el juego vuelve a ser el de siempre.

<p align="center">
  <img src="docs/images/split-screen.webp" width="880" alt="Entra el jugador 2: la pantalla se parte en dos y Carlos pelea al lado de Jill">
  <br><sub>Capturado en una PS5 Pro. Brillo aumentado para que se vea mejor.</sub>
</p>

> [!WARNING]
> **Es una versión alfa.** El comienzo del juego ya se jugó de a dos; la campaña completa, todavía no. El mod modifica la memoria del juego abierto, así que puede cerrarlo o colgar la consola. **Usá una partida que no te importe perder** y, si algo sale mal, [mandá el informe](#reportar-un-problema): para eso es esta versión.

## Qué es

Un programa que se carga en el juego ya abierto, trae Lua 5.4 y ofrece una API para scripts como la de [REFramework](https://github.com/praydog/REFramework), que en PS5 no existe. El co-op es un script original, escrito para este juego. No se instala nada ni se modifica ningún archivo del juego: al cerrarlo desaparece todo.

## Qué trae

- **Entrar y salir cuando quieras:** el jugador 2 se suma y se va en cualquier momento con el segundo control
- **Pantalla dividida de verdad**, con una cámara y una mira para cada uno, la iluminación completa del juego en las dos mitades y 60 fps en todas las sesiones medidas hasta ahora
- **Un segundo jugador completo:** uno de los personajes jugables del juego, con todos sus movimientos: esquivar, media vuelta, caminar de costado, retroceso y las animaciones de cada arma
- **Su propio inventario**, hecho con la interfaz y los sonidos del juego: combina, equipa y asigna accesos rápidos mientras el jugador 1 sigue jugando
- **Compartir lo que encuentran:** *Dar a Carlos* y *Dar a Jill*, en los dos inventarios, para balas, curas, armas y granadas, y un mismo baúl para los dos
- **Los enemigos van contra los dos**, esté donde esté cada uno, y pueden agarrar a cualquiera
- **Caído, no muerto:** si el jugador 2 se queda sin vida, el jugador 1 lo puede levantar, o se levanta solo después de un rato
- **Menú de co-op dentro del juego:** balas infinitas, daño, enemigos más resistentes, armas al entrar, velocidad de cámara, ayuda para apuntar, vibración y los botones del jugador 2 a mano
- **DualSense para el jugador 2:** la luz del control con su vida, gatillos adaptativos y vibración
- **En español y en inglés**, según el idioma del juego
- **Hecho para reportar:** marcás el momento en que algo se ve mal y el informe cuenta qué estaba pasando

<table>
  <tr>
    <td width="50%"><img src="docs/images/inventory.jpg" alt="Inventario del jugador 2, con Combinar, Acceso rápido y Dar a Jill"></td>
    <td width="50%"><img src="docs/images/menu.jpg" alt="Menú de co-op, en la página con los botones del jugador 2"></td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/item-box.jpg" width="880" alt="Jill y Carlos en el baúl: lo que hay adentro se ve en la mitad de Carlos, al lado de su inventario">
</p>

<p align="center">
  <img src="docs/images/exploring.webp" width="880" alt="Carlos corre por un callejón hasta una persiana a medio abrir, donde Jill lo ve llegar">
</p>

## Estado

Visto en una PS5 Pro, sobre todo en el comienzo del juego. El [historial de cambios](CHANGELOG.md), en inglés, dice qué se confirmó en cada versión.

| Qué | Cómo está |
|---|---|
| Pantalla dividida, cámaras, mira, iluminación, íconos | Anda |
| Entrar y salir, menú de co-op | Anda. No está confirmado que las partidas guardadas queden sin el personaje del jugador 2 |
| Moverse, apuntar, disparar, recargar, cambiar de arma | Anda |
| Carlos con la escopeta y la magnum de Jill, cuchillo y granadas | Anda. Los lanzacohetes y el Hot Dogger no se probaron |
| Inventario, accesos rápidos, cargar armas desde el inventario | Anda. Faltan *Desequipar* y *Examinar*. Combinar plantas y curar al jugador 1 no están confirmados |
| Darle cosas al otro | Anda |
| El baúl, el mismo para los dos | Anda. Que el jugador 2 pueda dejar todas sus armas menos una, y que se quede quieto mientras lo tiene abierto, es nuevo y está sin confirmar |
| Levantar cosas | Anda. Los objetos clave y las armas, menos las granadas, quedan para el jugador 1 |
| Puertas, rejas, persianas a medio abrir, huecos angostos | Anda, y pesan lo mismo para los dos. En escaleras, vallas y bordes el jugador 2 sigue el camino que hizo el jugador 1, y eso casi no se probó |
| Enemigos que persiguen y agarran al jugador 2, también lejos del jugador 1, soltarse, que lo levanten | Anda. Los jefes y Nemesis se quedan con el jugador 1 |
| Enemigos lejanos tan fluidos como los de cerca, también mientras mueren | Anda |
| Luz del control, gatillos adaptativos, vibración | Anda. No está confirmado que cada control vibre solo con lo de su jugador |
| Jugadores lejos uno del otro | Anda. Cuando el juego descarga la zona donde quedó el jugador 2, va con el jugador 1. Que quede cargado lo que cada uno tiene alrededor, hasta 60 m de distancia, es nuevo y está sin confirmar |
| Centrar la cámara con R3, media vuelta, pausa con el segundo control, marcar un momento para el informe | Anda |
| Que la cámara del jugador 2 gire sola cuando algo lo agarra y después de esquivar justo a tiempo | Sin confirmar |
| Enemigos más resistentes, levantarse solo en el tiempo elegido, ayuda para apuntar del jugador 2 | Sin confirmar |
| Escenas, jefes, zonas siguientes, sesiones largas | Casi sin probar |
| Jill como jugador 2, en los capítulos donde el jugador 1 es Carlos | Sin probar |

## Requisitos

| | |
|---|---|
| **Consola** | Una PS5 que ya pueda ejecutar payloads ELF. Probado en una PS5 Pro con firmware 14.23 |
| **Juego** | Resident Evil 3 de PS5, de cualquier región (`PPSA03952` a `PPSA03956`), con el ejecutable descifrado. Probado con la versión 1.000.004 de América |
| **Controles** | Dos, cada uno con un usuario distinto (puede ser un invitado) |

Lo que el mod necesita está en otro lugar en cada versión del juego. No hace falta averiguar cuál tenés, el payload mira antes de tocar nada:

| Tu copia | Qué hace el payload |
|---|---|
| Aquella con la que se hizo: `PPSA03952` (América), versión 1.000.004, **87677 tipos** | Arranca. Todo lo de [Estado](#estado) es de esta |
| Otra región u otro paquete con el mismo programa adentro | También arranca. Sin probar |
| Otra versión | Busca todo lo que necesita en el ejecutable instalado. Si está todo, avisa que esa versión es nueva para él, y la prueba recién cuando **mandás el payload otra vez**. Sin probar: [contanos cómo te fue](../../issues/new/choose), también si anda |
| Una versión donde falta algo | Avisa que no es compatible y no toca el juego. [Contanos cuál es](../../issues/new/choose) |

No se incluye ningún archivo del juego.

> [!CAUTION]
> No saques estos controles. Leer el código de una copia cifrada por la memoria física puede colgar toda la consola.

## Cómo se usa

1. **Conseguí el payload.** Bajá `re3coop.elf` de [Releases](../../releases), o [compilalo](docs/building.md).
2. **Abrí el juego** con los dos controles prendidos y quedate en el menú principal.
3. **Mandá `re3coop.elf`** a tu cargador de ELF (normalmente en el puerto 9021):
   ```sh
   nc -w 3 <ip-de-la-consola> 9021 < re3coop.elf
   ```
4. **Esperá el aviso "Mod listo"** y cargá una partida con el control del jugador 1. El otro es el del jugador 2. El número después de `re3coop` en cada aviso es la versión de prueba (build) que está corriendo.
5. **El jugador 2 entra** manteniendo el **panel táctil** y apretando **Options** en el segundo control.

Los pasos 2 a 5 se repiten cada vez que abrís el juego.

Con el trazado de rayos prendido no se puede dividir la pantalla: el mod lo apaga mientras juega el jugador 2 y después lo vuelve a prender. Si cerrás el juego sin que haya salido el jugador 2, revisá esa opción la próxima vez: puede haber quedado apagada.

## Controles

El jugador 1 usa los controles de siempre. Los del jugador 2 están también en el menú de co-op, en la página *Ayuda*.

| Acción | Quién | Botones |
|---|---|---|
| Entrar / salir | Jugador&nbsp;2 | Mantener el **panel táctil** y apretar **Options** |
| Menú de co-op | Cualquiera | Mantener **L3 + R3** un segundo. **L1 / R1** cambian de página y **Círculo** lo cierra |
| Volver al lado del jugador 1 | Jugador&nbsp;2 | Tocar **L3 + R3** |
| Moverse / mirar | Jugador&nbsp;2 | **Stick izquierdo** / **stick derecho** |
| Apuntar / disparar / recargar | Jugador&nbsp;2 | **L2** / **R2** / **Cuadrado** |
| Levantar un objeto | Jugador&nbsp;2 | **X** |
| Inventario | Jugador&nbsp;2 | **Triángulo**. La cruceta elige, **X** abre los comandos (equipar, usar, combinar, dar, acceso rápido), **Cuadrado** mueve un objeto y **Círculo** vuelve. El juego no se pausa |
| Darle algo al otro | Cualquiera | En el inventario, **X** sobre el objeto y después *Dar a Carlos* o *Dar a Jill*. Izquierda y derecha eligen cuántos. No importa a qué distancia estén |
| Baúl | Jugador&nbsp;2 | **X** al lado. La **cruceta** o el **stick izquierdo** recorren los casilleros y la lista del baúl, y pasan de unos a la otra. **X** saca o guarda, izquierda y derecha eligen cuántos y **Círculo** lo cierra. El juego no se pausa |
| Accesos rápidos a armas y curas | Jugador&nbsp;2 | **Cruceta**. Se asignan en el inventario |
| Arma siguiente / usar una cura | Jugador&nbsp;2 | **L1 + flecha arriba** / **L1 + flecha izquierda** |
| Esquivar / media vuelta | Jugador&nbsp;2 | **R1** / **stick izquierdo atrás + Círculo**, igual que el jugador 1. Como en la campaña, Jill se corre y Carlos embiste y, si es justo a tiempo, pega una piña |
| Centrar la cámara | Jugador&nbsp;2 | **R3** |
| Soltarse de un agarre | Jugador&nbsp;2 | Tocar **X** varias veces |
| Abrir una puerta | Jugador&nbsp;2 | Caminar contra ella y empujar |
| Pasar por una persiana a medio abrir o un hueco angosto | Jugador&nbsp;2 | **X** al lado |
| Levantar al jugador 2 | Jugador&nbsp;1 | Quedarse al lado unos segundos |
| Pausa | Cualquiera | **Options**. Con el mismo botón sigue el juego |

Los juegos nunca reciben el botón Create, por eso para entrar se usa el panel táctil.

### Quién es el jugador 2

Carlos mientras el jugador 1 es Jill, y Jill mientras el jugador 1 es Carlos. Si en ese momento la historia tiene su propio acompañante, sigue por su cuenta, así que puede haber dos iguales por un rato.

### Qué se puede dar

Balas, curas, lo que se mezcla, granadas y las armas que el otro sabe usar. Lo que necesita la historia queda siempre en el jugador 1. El arma que el jugador 2 tiene en la mano se da después de cambiar a otra, y siempre se queda con una. Cada uno tiene su cuchillo. Las primeras pistolas y el lanzagranadas de Jill no tienen animaciones para Carlos, así que se quedan con Jill.

Con el baúl es igual. Es el del jugador 1: los dos encuentran lo mismo adentro, lo haya guardado quien lo haya guardado, y queda en la partida. Lo que necesita la historia lo tiene que sacar el jugador 1. El jugador 2 puede dejar todas sus armas menos una. Las que el jugador 1 no sabe usar, o ya tiene, quedan ahí solo para el jugador 2, y se guardan con el resto de sus cosas. Si el jugador 1 abre el baúl mientras el jugador 2 está mirando adentro, el del jugador 2 se cierra.

## Opciones

Todo está en el menú de co-op y queda en `/data/re3core/data/coop_settings.json`:

| En el menú | Clave | Valores |
|---|---|---|
| Enemigos con dos jugadores | `enemies` | `100` normales, `150` más resistentes, `200` el doble: cuánto aguantan mientras juega el jugador 2 |
| Levantarse solo | `alone` | Segundos hasta que el jugador 2 se levanta sin ayuda: `30`, `60`, o `0` para nunca |
| Balas infinitas | `endless` | `0` no, `1` jugador 2, `2` los dos |
| Daño que recibe | `damage` | `2` normal, `1` la mitad, `0` nada |
| Armas al entrar | `start` | `0` todas, `1` solo las suyas: un rifle, una pistola, cuchillo y granadas para Carlos |
| Entrar automáticamente | `auto` | `true`, `false` |
| Velocidad de cámara, Velocidad al apuntar | `camera`, `aim` | `40` a `250`, en porcentaje de las velocidades elegidas en las opciones del juego |
| Ayuda para apuntar | `assist` | Cuánto se frena el stick sobre un enemigo: `-1` igual al jugador 1, `0` no, `50` a medias, `100` completa |
| Invertir eje vertical | `invert` | `true`, `false` |
| Vibración, Efecto de los gatillos | `vibration`, `triggers` | `true`, `false` |
| Mensajes de debug | `messages` | `true`, `false`: los avisos del mod arriba de la pantalla. Los problemas se muestran siempre |

Lo que lleva el jugador 2 está en `player2.json`, en la misma carpeta, y es lo mismo para todas las partidas. *Empezar de cero sus cosas*, en el menú, lo deja como la primera vez.

## Problemas

Los avisos del programa que carga el mod están siempre en inglés.

| Aviso | Qué hacer |
|---|---|
| *RE3 is not open* | Abrí el juego, esperá el menú principal y mandá el payload otra vez |
| *this version of RE3 (...) is new to the mod and nobody has tried it yet* | El payload encontró lo que necesita, pero en una versión que nadie jugó con él. Para probarla mandalo otra vez, con una partida que puedas perder, y después [mandá el informe](../../issues/new/choose) |
| *this version of RE3 is not supported*, *the installed eboot.bin is not the supported one* | Algo de lo que necesita no apareció en [tu versión](#requisitos). [Contanos cuál es](../../issues/new/choose) |
| *the installed RE3 is an encrypted copy* | El mod necesita un ejecutable descifrado |
| *the open game (...) is not RE3 for PS5* | Hay otro juego abierto |
| *the mod is already loaded* | Cerrá el juego, abrilo otra vez y mandá el payload una sola vez |
| *Falta el segundo control* | Prendelo e iniciá sesión con otro usuario |
| *En esta parte del juego no hay un personaje para el jugador 2* | Seguí jugando. Entra apenas el juego tenga uno |
| *Apagá el trazado de rayos en Opciones, Gráficos* | El mod no lo pudo apagar solo. Apagalo en las opciones del juego |
| *the last run ended in a crash*, *the last run was cut short* | [Mandá el informe](#reportar-un-problema) de esa vez. Es `re3coop_crash.txt` |

- **El jugador 2 queda trabado** o deja de moverse, por ejemplo después de una escena: que salga y vuelva a entrar. Vuelve como un personaje nuevo al lado del jugador 1. El mod se da cuenta solo después de cinco segundos de mover el stick, lo avisa en su mitad y lo anota en el informe.
- **Se cuelga la consola:** reiniciala, no repitas los mismos pasos y mandá el informe.
- **Para empezar de cero**, borrá `/data/re3core/data` con el juego cerrado. Ahí están las opciones y las cosas del jugador 2, nunca tus partidas.

## Reportar un problema

El mod escribe un informe mientras jugás, y con eso la mayoría de los problemas se encuentran sin haberlos visto.

1. **Marcá el momento.** Si el juego sigue andando, mantené **L3 + R3**, andá a la página *Informe* y elegí *Marcar este momento* apenas algo se vea mal. El informe va a decir dónde estaban los dos, qué hacían y qué enemigos tenían cerca.
2. **Cerrá el juego.** Hasta ese momento el informe no está completo.
3. **Copiá el informe** de la consola por FTP:

   | Archivo en `/data/re3core` | |
   |---|---|
   | `re3coop.txt` | La última vez que lo usaste |
   | `re3coop_prev.txt` | La anterior |
   | `re3coop_crash.txt` | La última que terminó con el juego cerrado de golpe o que quedó cortada |

4. **[Abrí un issue](../../issues/new/choose)**, contá qué estabas haciendo y arrastrá el archivo adentro. Podés escribir en español.

El informe tiene el firmware, la versión del juego, las opciones, el tipo de los controles y lo que hacían los jugadores y el mod. No tiene nombres, cuentas, direcciones ni identificadores de la consola. Las capturas y los videos sí los pueden tener, en los avisos de la consola: miralos antes de publicarlos.

## Créditos

- **praydog** y colaboradores, por [REFramework](https://github.com/praydog/REFramework), cuya API y estructuras de datos sigue este programa
- **John Törnblom** y colaboradores, por [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk)
- **Lua.org, PUC-Rio**, por [Lua](https://www.lua.org/)
- **Shopcreeper01**, cuyo mod de pantalla dividida para Resident Evil 2 dio el ejemplo para entrar con una combinación de botones y para el menú de opciones. Acá no se usa nada de su código ni de sus archivos

El programa base es el mismo que el de [RE2R-PS5-COOP](https://github.com/coru182/RE2R-PS5-COOP). Si querés ayudar con el código, mirá [Contributing](CONTRIBUTING.md), en inglés.

## Licencia

[GPL-3.0](LICENSE). Los componentes de terceros mantienen sus propias licencias, en [THIRD_PARTY.md](THIRD_PARTY.md).

Proyecto de fans, sin relación con Capcom ni con Sony Interactive Entertainment. Resident Evil es una marca de Capcom. Las capturas pertenecen a sus dueños. Usalo bajo tu propio riesgo.
