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

## El invitado dentro (T258b, `WorldNet`)

De momento solo en el **banco de oleadas** (las oleadas primero, T247).

- El anfitrión abre el banco (Aída → banco de oleadas) y con `_open` dice qué zona es, su nivel y su semilla. El
  invitado que esté libre en un campamento **entra solo** en la misma arena, con su gestor de enemigos en modo espejo.
  Si sale por su cuenta (portal o caída), no se le vuelve a meter en ese mismo banco. Si el anfitrión lo cierra o se
  va, el invitado vuelve a su campamento.
- Al entrar, el invitado manda **su personaje** (como un guardado, comprimido). El anfitrión lo convierte en un títere
  (`World.add_puppet`): está donde dice la posición que ya viajaba con la presencia y lanza lo que el invitado manda
  (`_cast(índice, objetivo, mantener)`, hasta 30 por segundo). El ritmo, el maná y los enfriamientos los lleva el
  invitado en su juego; el anfitrión no le hace esperar otra vez por lo que tardó el mensaje.
- El invitado **se mueve y lanza al instante** en su pantalla (sus efectos son los de siempre); el daño de verdad lo
  hace su títere en el anfitrión y vuelve como vida de los enemigos.
- **Su vida** es la que dice el anfitrión en cada instantánea; si cae allí, cae aquí. Las pociones se piden (`_flask`).
- **Su parte de cada baja** (`_reward`, fiable): la experiencia entera y su botín tirado con sus dados; los objetos
  viajan con `Item.to_dict` y caen en **su** suelo, con su filtro.
- El invitado ve al anfitrión (y a otros invitados) como a los compañeros del campamento; el anfitrión ve a cada
  invitado como su títere, con nombre y barra de vida.

Probado con dos juegos de verdad en este equipo, sin ventana (`tools/prueba_dos_juegos.ps1`, dentro de `run_checks`
como «dos_juegos»): en 30 s con 150 ms de retraso y un 2 % de pérdida, oleada 3, 29 bajas, 70 habilidades del
invitado ejecutadas en el anfitrión, y al invitado le llegan 29 premios (+652 de experiencia, 2 objetos, 82 tokens) y
su vida (mínimo 32 %). El envío fue de **1,2 KB/s** (oleadas de 8 a 12 enemigos). Para verlo:
`tools/dos_ventanas.ps1 -Piloto 60 -MalaRed "150,2"` (docs/capturas/red/258b_*.png).

## Ver pelear al compañero (T259 y T259b)

- Cada instantánea lleva, de cada jugador: vida, si está en pie, maná, escudo de energía y cuánto le falta para que lo
  reanimen (16 bytes por jugador).
- `_party` (fiable, comprimido): el anfitrión reparte los personajes de todos los que pelean. Cada invitado monta una
  **copia de verdad** de cada compañero (un títere con su personaje, como los del anfitrión): está donde dice su
  presencia y tiene la vida que dice el anfitrión.
- `_cast_seen(jugador, índice, objetivo, mantener)` (fiable): el anfitrión reenvía cada habilidad lanzada (las suyas y
  las de los demás invitados) y cada juego la lanza en su copia. Así se ven sus efectos completos y sus invocaciones;
  el daño lo sigue decidiendo solo el anfitrión.
- Los números de daño de un compañero se pintan más pequeños y grises. En el anfitrión se sabe de quién es cada golpe;
  en el invitado, la vida que pierde un enemigo cuenta como suya si le acaba de pegar él (0,7 s), y si no, del compañero.

## Incidente cooperativo (T260)

- `_ready_flag(sí/no)` (invitado → anfitrión): «Listo» en la sala de espera.
- `_lobby(estado)` (fiable, dos por segundo): la sala (quién está listo, cuenta atrás) y, ya en marcha, la oleada, los
  enemigos que quedan y el reloj.
- `_report(líneas)` (fiable): el informe de equipo al acabar, ya escrito, igual para todos.
- Si el anfitrión cierra el banco o se cae, el invitado se queda en la arena (vacía, con su botín) hasta que salga.

## Lo que todavía no viaja

- Los avisos de las habilidades de jefe mientras se cargan (`casting`), las fases de jefe y sus frases.
- Las invocaciones se simulan en cada juego por separado: las de verdad pelean en el anfitrión y las copias de los
  demás juegos las acompañan «a ojo» (mismo sitio de salida, sin sincronizar después).
- El maná del invitado lo lleva él (el anfitrión no se lo corrige; a su copia nunca le falta).
- El texto de la oleada («OLEADAS · 3 · Enemigos: 5») en la pantalla del invitado, la sala de espera y el informe de
  equipo (T260).
- Las zonas de la historia: solo el banco de oleadas admite invitados (T267).
