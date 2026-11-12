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

## Las zonas de la historia en grupo (T266)

- El anfitrión abre combate en **cualquier zona generada de la historia** (no en campamentos ni, todavía, en arenas de
  jefe). `_open` dice además qué zona es, por qué entrada pasó y qué mecánica le salió; como la zona se genera con la
  semilla del anfitrión, todos ven la misma.
- **«¿Vamos?»** (`GroupPrompt`): el invitado que está en un campamento, o en la zona que el anfitrión acaba de dejar,
  recibe «Lain va a Sótano de Legacy. ¿Vamos?» con «Vamos» y «Me quedo» (25 s; sin contestar es «no»). Manda el
  anfitrión: él cambia de zona (por una salida o por waypoint) y los demás deciden si le siguen. El banco de oleadas
  sigue entrando solo, como antes.
- Si el anfitrión vuelve a un campamento, quien venía con él va al mismo (si ya lo conoce; si no, al suyo). Si entra
  donde aún no se puede ir en grupo (una arena de jefe), los invitados vuelven a su campamento. Si se cae, también, con
  lo ganado.
- **De invitado no avanza nada tuyo**: ni dónde te quedaste, ni zonas visitadas, ni waypoints, ni misiones, ni escenas
  (lo de las misiones en grupo es T267). Las salidas de la zona no te llevan a ningún sitio («cambia cuando pasa el
  anfitrión»); para irte por tu cuenta, un waypoint.
- **Tu mapa explorado** de cada zona del anfitrión es tuyo y se conserva si volvéis a entrar en la misma instancia.
- **Sucesos y mecánicas** (`_zone_state`, fiable y comprimido, hasta 10 por segundo y solo si algo cambió): los
  sucesos de `ZoneEvents` se simulan en el anfitrión y cada invitado los dibuja en modo espejo (caché, bombas, escolta,
  Garbage Collector, apagón, merge conflict, deploy de viernes, caché caliente…). En el anfitrión cuenta el jugador en
  pie más cercano: cualquiera dispara una emboscada, desactiva una bomba, acompaña al proceso o enciende una luz.
  Un invitado puede **usar** la caché, la consola del deploy, las bombas, el ticket y la escolta (`_use_event`; el
  anfitrión comprueba que está al lado); el santuario y el mercader los usa el anfitrión.
- Quien llega tarde recibe todos los enemigos y el estado de la zona al entrar; quien se va solo quita su títere.

Probado con dos juegos de verdad en este equipo (`tools/prueba_dos_juegos.ps1 -Historia`, en `run_checks` como
«dos_historia»): en 40 s el anfitrión recorre dos zonas y vuelve al campamento; al invitado se le pregunta dos veces,
sigue las dos, ve hasta 171 enemigos, le llegan 103 estados de zona y 23 premios, acaba en el campamento con el
anfitrión y su «dónde me quedé» sigue siendo su campamento. Envío: 2,4 KB/s.

Lo que **no** hace todavía: los efectos de una mecánica sobre un invitado que no pasan por los enemigos (el bono de una
baldosa de caché caliente o de un santuario es solo para el anfitrión; el merge conflict solo mira dónde está él); los
cofres y los objetos de misión son de cada juego; la prueba de estrés la pelea solo el anfitrión; un invitado no puede
pedir entrar en una zona que rechazó; arenas de jefe (T268).

## La historia en grupo: misiones, escenas y niveles (T267)

Manda la historia del anfitrión. Quien va **por la misma misión** la cumple con él; a los demás no se les adelanta nada.

- **¿Voy por su misma historia?** Al abrir la zona, el anfitrión dice por dónde iba su historia justo antes de entrar
  (su misión a la vista y el paso). El invitado va «a su par» si ya estuvo en esa zona, o si tiene esa misión en el mismo
  paso o más adelante (o hecha). Si no, va **por delante de su historia** (`World.remote_ahead`): en esa zona no avanzan
  sus misiones, no se apuntan zonas ni waypoints y no ve las escenas del anfitrión.
- **Misiones compartidas** (`_story`, fiable), solo para quien va a su par:
  - cada baja del grupo en la zona cuenta para su paso de «eliminar», si lo tiene;
  - cada bandera nueva de la historia del anfitrión (un objeto de misión recogido, un jefe caído, lo que deja una
    escena) le vale **solo si el paso en el que está pide justo eso** (`QuestLog.share_flag`);
  - llegar a la zona cuenta para su paso de «llegar a».
  Hablar con los NPC y entregar las misiones lo hace cada uno en su campamento: tiendas, alijo y recompensas son propias.
- **Escenas a la vez** (`_scene`, `_scene_end`): cuando el anfitrión empieza una escena, quien va a su par (o ya la
  vio) la ve también; cada uno pasa sus líneas a su ritmo y, cuando acaba la del anfitrión, acaba para todos. A quien
  va por delante se le dice que el anfitrión está viendo una escena, sin enseñársela.
- **Saltar por votación** (`_scene_vote`, `_scene_votes`): el botón pasa a ser un voto («Saltar escena · 1 de 2»); se
  salta cuando han votado el anfitrión y todos los que la están viendo. Jugando solo, salta como siempre.
- **Niveles distintos**: al juntarse dos jugadores con 8 niveles o más de diferencia, un aviso a cada uno; al entrar de
  invitado en una zona muy por encima de tu nivel, cuánta experiencia te va a llegar. Y para que no se pueda «remolcar»
  sin jugar: además del recorte por nivel que ya había, quien lleva **20 s sin pegar ni lanzar nada** recibe la cuarta
  parte de la experiencia de las bajas de los demás (las suyas, siempre enteras).

Probado con dos juegos de verdad (`prueba_dos_juegos.ps1 -Historia`): el invitado, con la misma historia que el
anfitrión, no es tratado como «por delante», le cuentan 13 bajas de misión, ve la escena del anfitrión, el voto del
anfitrión solo no la salta y con el del invitado sí.

Lo que **no** hace: las escenas de los campamentos (llegadas, reuniones) las ve cada uno en su juego, no a la vez; las
líneas de una escena no van sincronizadas una a una; los diálogos con NPC son de cada uno; quien llega tarde no recibe
las banderas que el anfitrión consiguió antes de que entrara.

## Jefes para un grupo (T268)

- **Las arenas de jefe admiten al grupo** (`World.boss_arena`): el anfitrión abre el combate, «¿Vamos?» y los demás entran.
- **Vida**: como todos los enemigos, +70 % por jugador de más. El jefe nace al entrar el anfitrión (solo); cuando entra
  o sale alguien y **aún no ha recibido un golpe**, pasa a tener la vida que toca (`rescale_fresh_bosses`). Empezada la
  pelea, ya no cambia.
- **Su barra, sus fases y lo que carga** viajan con el estado de la zona (`boss`, `casting`): el invitado ve la misma
  barra con sus fases y su escudo, y el aviso de cada habilidad mientras se carga (su nombre, el arco, las líneas de la nova).
- **Sus frases y sus fases** (`_boss`, fiable): el aviso de cada fase, la música que sube, y cada frase con su voz y su
  subtítulo, a la vez para todos. La **entrada de jefe** la ven todos cuando la ve el primero.
- **Dos ataques solo para grupos** (`BossGroup`, los decide el anfitrión; con dos o más en pie y la pelea empezada), que
  se turnan cada 16 s con dos jugadores, 14 con tres y 12 con cuatro, con 2,8 s de aviso:
  - **Fork bomb (repartirse)**: cada jugador lleva un anillo; al estallar, cada marca quita el 30 % de la vida a los
    **demás** que tenga dentro.
  - **Carga compartida (juntarse)**: un golpe del 90 % de la vida sobre uno, repartido entre los que estén en su anillo.
  Los anillos se ven sobre cada jugador en todos los juegos (`PartyMarkers.attack_rings`).
- **Reanimar** en plena pelea funciona como en el resto. **Si cae todo el grupo, la arena se reinicia para todos**
  (`World.reset_boss_arena`): todos en pie en la entrada y el jefe entero, en su primera fase.
- **Botín de jefe propio**: a cada compañero, sus cinco objetos tirados con sus dados, en su suelo. La bandera de «jefe
  caído» le vale a quien va por esa misión (T267), y el **epílogo** lo ven a la vez los que van a su par.

Probado con dos juegos de verdad (`prueba_dos_juegos.ps1 -Jefe`, en `run_checks` como «dos_jefe»): el invitado entra
en la arena, el jefe tiene ×1,7 de vida, ve su barra, ve el ataque de grupo con los dos anillos, la arena se reinicia
una vez para los dos (todos en pie, jefe entero) y al caer el jefe le llegan 6 objetos. Ojo: en la prueba al jefe lo
remata el propio piloto (sus fases le dan invulnerabilidad y no da tiempo), no los golpes.

Lo que **no** hace: los patrones propios de cada jefe no cambian con el número de jugadores (solo se añaden los dos
ataques de grupo, iguales para los jefes de los cuatro actos); el récord de tiempo contra el jefe solo se apunta al
anfitrión; los subjefes y élites de las zonas no tienen ataques de grupo.

## Comercio entre jugadores (T270, `NetTrade` y `TradeDeal`)

Cuelga de la sesión (`NetSession.trade`), no del combate: funciona también en el campamento, donde no hay combate abierto.
Cada jugador solo habla con el anfitrión, también cuando el trato es entre dos invitados.

**Intercambio** (los dos en el mismo campamento; «Jugar con alguien» → «Intercambiar» junto al compañero):

1. `_ask` → al otro le sale la pregunta del grupo («Lain quiere intercambiar objetos contigo»); `_answer`.
2. El anfitrión crea un `TradeDeal` y manda su estado (`_state`) a los dos cada vez que cambia: qué ofrece cada uno
   (hasta 8 objetos, con `Item.serialize`), quién ha aceptado y la cuenta atrás.
3. `_offer` cambia mi oferta: quita los dos «Aceptar». Si alguien ya había aceptado, nadie puede aceptar durante 3 s
   (cuenta atrás a la vista); si no, 0,6 s. `_accept` lleva la versión de la oferta que vi: una versión vieja no vale.
4. Con los dos «Aceptar», el anfitrión pregunta a los dos juegos (`_check`) si siguen teniendo en la bolsa lo ofrecido
   y les cabe lo que llega. Si uno dice que no (o no contesta en 6 s), se cierra sin mover nada.
5. Si los dos dicen que sí, el anfitrión **borra el trato y manda el cambio** (`_done`) a cada uno, una vez. Cada juego
   saca lo suyo y mete lo recibido (`TradeDeal.swap`); un `_done` de un trato que ya no es el mío se ignora.

Se cierra solo si uno se va del campamento o de la partida. No se pueden ofrecer objetos clave ni los que llevan
candado; las marcas de basura y candado no viajan con el objeto.

**Regalo** (cualquier zona, también en combate): en el inventario, con compañeros en mi zona, sale «Al tirar: [Al
suelo] [Para Lain]». Lo tirado para Lain sale de mi bolsa, pasa por el anfitrión (`_give`) y cae en el suelo de Lain
(`_gift`), donde estoy yo. Si Lain ya no está en mi zona, el anfitrión me lo devuelve (`_gift_back`). Tope: 12 en 10 s.

**Lo que el anfitrión comprueba y lo que no:** que lo ofrecido es un objeto de verdad que se puede dar, que los dos
están donde deben y que el cambio pasa una vez. **No** puede comprobar que el otro lo tenía de verdad: los inventarios
viven en el dispositivo de cada uno, así que un juego modificado puede ofrecer lo que no tiene (igual que puede
inventarse objetos jugando solo). Y si a un jugador se le cae la red justo entre su «sí, lo tengo» y el cambio, el
cambio puede hacerse en un juego y no en el otro.

Pruebas: lógica (`_test_trade`), red (tres jugadores: anfitrión–invitado, invitado–invitado, cambio a última hora,
objeto que ya no está, decir que no, irse, regalos) y dos juegos de verdad (`prueba_dos_juegos.ps1 -Comercio`,
chequeo «dos_comercio»): un intercambio hecho una vez en cada juego y un regalo en cada sentido.

Lo que **no** hace: no se intercambian tokens ni materiales de crafteo, solo objetos de la bolsa; no hay historial.

## Reconectar y relevar al anfitrión (T272, `NetSession`)

**Detectar el corte.** El invitado: su conexión se cierra, o lleva `LINK_TIMEOUT` (10 s) sin respuesta a sus pings (cada
2 s), o el anfitrión le manda una lista de jugadores en la que ya no está. El anfitrión: un invitado lleva
`GUEST_TIMEOUT` (15 s) sin mandar pings y lo quita. Un fotograma largo (cargar una zona) no cuenta como silencio.

**Volver.** `State.RECONNECTING` durante `RECONNECT_TIME` (60 s): un intento cada 3 s a la misma dirección (wifi) o a la
misma sala del repetidor (pidiendo otra vez la sesión de la cuenta con `token_provider`). `active()` es falso y la lista
de jugadores está vacía, pero `NetCombat` conserva el espejo y `WorldNet` no saca al invitado de su zona. Al entrar,
`link_restored(same)`: `same` si la semilla de la partida es la de antes. El anfitrión vuelve a anunciar su combate
(`_open`); si es el mismo en el que estaba (`_attended_key`), `combat.attend` otra vez y sigue en su sitio (para el
anfitrión es un invitado nuevo, con otro id y otro títere). Si en 4 s no lo anuncia, a su campamento.

**Relevo.** `successor()`: de la lista de justo antes del corte, el invitado de id más bajo (los ids los reparte la
conexión, así que no es «el más antiguo», pero es el mismo para todos). `can_take_over()` cuando el repetidor contesta
«sala» (ya no existe: `host_gone`) o pasan `offer_after` (15 s). `take_over()`: `host_relay` con el mismo código, o
`host()` en la wifi (los demás buscan en los anuncios una partida con el nombre del relevo). Semilla nueva: para los
demás es `link_restored(false)` y vuelven a su campamento.

**Cerrar a propósito.** `leave()` del anfitrión manda `_bye` y cierra la conexión 0,4 s después, para que salga.

**Repetidor.** Señal de vida `{"t":"vivo"}` cada 3 s (`RelayPeer`); `staleMs` (8 s) de silencio para que una cuenta que
vuelve sustituya a su conexión anterior o para que otro reabra la sala de un anfitrión colgado que mandaba señales.

Lo que **no** hace: lo repartido durante el corte no se recupera; no se retoma la zona tras un relevo; un solo candidato
a relevo; el anfitrión no «reconecta» (si se le cae la red, para los demás se cayó).

## Lo que todavía no viaja

- Las invocaciones se simulan en cada juego por separado: las de verdad pelean en el anfitrión y las copias de los
  demás juegos las acompañan «a ojo» (mismo sitio de salida, sin sincronizar después).
- El maná del invitado lo lleva él (el anfitrión no se lo corrige; a su copia nunca le falta).
- El texto de la oleada («OLEADAS · 3 · Enemigos: 5») en la pantalla del invitado, la sala de espera y el informe de
  equipo (T260).
- Los avisos de habilidades que se cargan solo viajan en las zonas de la historia y las arenas de jefe (no en el banco de oleadas).
