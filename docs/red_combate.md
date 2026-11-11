# El combate por la red (T258)

Manda el anfitrión: su `EnemyManager` simula. Cada invitado enseña lo mismo en un `EnemyManager` **espejo**
(`mirror = true`), que no simula: ni IA, ni daño, ni muertes propias. Lo une `NetCombat`, que cuelga de la sesión
(`GameData.net().combat`), como `NetPresence`.

## Lo que viaja (del anfitrión a cada invitado que está en su zona)

| Mensaje | Canal | Qué lleva |
|---|---|---|
| `_open(zona)` | fiable | El anfitrión tiene un combate abierto en esa zona (o lo cerró: `""`) |
| `_spawned` | fiable, comprimido | Lo que hace falta para dibujar a un enemigo: id, tipo, rareza, nombre, vida máxima, tamaño, afijos y rol. Una vez por enemigo; todos de golpe al entrar |
| `_snap` | 10 por segundo | Posición (1 px), vida (1/255) y estado de cada enemigo: 10 bytes, 11 si prepara un ataque. Proyectiles enemigos (14 bytes), avisos en el suelo, charcos, destellos de impacto y la vida de cada jugador |
| `_died(id, tipo de daño)` | fiable | Murió, y de qué: en el invitado cae con su muerte de siempre |
| `_gone(ids)` | fiable | Se fueron sin morir (limpieza, cambio de zona) |

Del invitado al anfitrión: `_attend(zona)` y `_unattend()`.

Ahorros: un enemigo que **no ha cambiado** desde el último envío no viaja; uno **lejos de todos los jugadores**
(más de 1500 px) viaja uno de cada tres envíos; cada segundo va una instantánea completa que lo pone todo al día.

Cada instantánea dice el estado entero de lo que nombra y lleva su número: si una se pierde, la siguiente lo arregla;
si una llega tarde (más vieja que la última aplicada), se descarta. El espejo no salta a la posición que le llega:
va hacia ella con suavidad (y salta solo si la diferencia pasa de 260 px).

Todo lo que entra por la red se sanea antes de tocar el juego: tipos y afijos tienen que existir, los números se
recortan, una instantánea cortada o con basura se rechaza entera.

## Presupuesto medido (11-11-2026, `tests/test_net.gd`, anfitrión e invitado en el mismo proceso)

Oleada grande: **150 enemigos y 30 proyectiles**.

| Caso | Por invitado |
|---|---|
| Instantánea completa | 2333 bytes |
| Todos moviéndose a la vez (el peor caso) | **19,5 KB/s** (unos 70 MB por hora) |
| Todos quietos | 8,8 KB/s (casi todo son los 30 proyectiles; sin ellos, unos 3 KB/s) |

Con **150 ms de retraso y un 20 % de instantáneas perdidas**, el espejo sigue a los enemigos con un error medio de
menos de 45 px mientras se mueven a 76 px/s, y se pone al día (menos de 12 px) al volver la red buena.

Para datos móviles es razonable en una sesión corta y caro en una larga: una hora de oleadas grandes con tres
invitados son unos 200 MB de subida para el anfitrión. Si hace falta bajar: enviar a 5 por segundo a los enemigos que
no persiguen a nadie, o ids de 2 bytes.

**Ojo con el transporte:** la sesión va por WebSocket (TCP), así que en la red de verdad no se pierde nada: lo que
habría sido una pérdida llega **tarde**. El «canal no fiable» de la tabla es, en la práctica, fiable y ordenado. La
«mala red» de las pruebas (`NetCombat.debug_delay`, `debug_loss`) retrasa y descarta instantáneas antes de enviarlas.

## Lo que todavía no viaja

- Los avisos de las habilidades de jefe mientras se cargan (`casting`), las fases de jefe y sus frases.
- Los efectos de las habilidades de los compañeros (T259).
- Todo lo del invitado dentro del mundo: seguir al anfitrión a la zona, enviar sus habilidades, recibir su vida, su
  experiencia y su botín (T258b).
