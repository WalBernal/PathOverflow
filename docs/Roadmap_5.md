# Roadmap 5 — Path Overflow: El Último Commit (08-11-2026)

Sigue a `docs/roadmap2.md`, terminado en la versión 4.4.0 con T231. Allí queda el registro de todo lo hecho hasta entonces; en `docs/roadmap.md`, las tareas **fuera de la cola** que necesitan a una persona (equilibrio con partidas reales, arte final, música compuesta, cooperativo).

Las tareas van **en orden de prioridad**: se hacen de arriba abajo, una por vez. Cada una cabe en una sesión de trabajo (las grandes se parten en varias). Se numeran desde T232 y las fases desde la 47 para no chocar con los roadmaps anteriores.

**Tamaño:** S ≈ 1 sesión · M mediana · L grande (partida en varias tareas).

## De qué va este roadmap (10-11-2026)

Path Overflow deja de ser un juego de un solo dispositivo y de un solo jugador. Tres frentes, en este orden:

1. **Que parezca un solo juego en el celular**: actualizar sin salir de él (hecho, 4.5) y que ninguna ventana sea del sistema (4.6).
2. **Tu cuenta, tu partida en todas partes**: entrar con tu correo y seguir en el celular lo que dejaste en el PC (5.0), y después sin tener que pensar en ello (5.1).
3. **Jugar con alguien**: verse en el campamento (5.2), pelear juntos en la misma red (5.3), por internet con un código (5.4) y, al final, la historia entera en cooperativo (6.0).

**Cada fase es una versión que se publica y se prueba** en el celular y en el PC. Dentro de una fase, cada tarea deja algo que se puede ver o tocar (una pantalla, un flujo completo, una demo con captura), no solo código por dentro. Las fases de cimientos (la 53) dicen a las claras que lo son y terminan en una demo.

| Versión | Fase | Lo que el jugador nota |
|---|---|---|
| 4.5 ✔ | 47 | Actualizar desde el juego y panel «Nueva versión» |
| 4.6 | 48 | Todas las ventanas con el estilo del juego y a la medida del dedo |
| 5.0 | 49 | Cuenta: subir la partida desde el PC y traerla al celular |
| 5.1 | 50 | Se sincroniza sola; conflictos resueltos con una pantalla clara; clasificación en línea |
| 5.2 | 51–52 | Campamento compartido en la red local: te ves con tu amigo, emotes e inspeccionar |
| 5.3 | 53–54 | Incidente cooperativo (oleadas) en la red local: pelear juntos |
| 5.4 | 55 | Por internet con código de sala y lista de amigos |
| 6.0 | 56 | Historia cooperativa: zonas, misiones y jefes de 2 a 4 |
| 6.1 | 57 | Vida en común: comercio, chat rápido y reconexión |
| 6.2 | 58 | Mapas más anchos y más grandes |
| 6.3 | 59 | Fluido en el celular con muchos enemigos en pantalla |
| 6.4 | 60 | Pelear en lo abierto: menos agobio y multitudes que se leen |
| 6.5 | 61 | Cómodo en la mano: HUD despejado, «es mejor», recoger solo |

**Decisiones que son del usuario** (cada una es una tarea 🛑 con propuesta, prueba pequeña y recomendación; nada se construye encima hasta tener el visto bueno):
- **Servicio de cuentas** (T236). **Decidido: Supabase, con correo y contraseña**, una fila por personaje. (El código al correo, que era la recomendación de partida, pide un servicio de correo propio: Supabase no deja editar las plantillas con el envío incluido. Queda para después.) El usuario creó el proyecto `Path-Overflow`; Claude no crea cuentas ni maneja contraseñas.
- **Cómo es el cooperativo** (T247). **Decidido: todo lo recomendado** en `docs/coop_propuesta.md`: manda el anfitrión, de 2 a 4 jugadores, botín propio de cada uno, la historia del anfitrión sin adelantar a quien va más atrás, +70 % de vida y +25 % de enemigos por jugador extra con el mismo daño, caer y que te levanten, en grupo el mundo no se para, y primero las oleadas.
- **Cómo se conectan por internet** (T262). **Decidido: repetidor propio por WebSocket, alojado en Render** (el usuario ya tiene cuenta; plan gratis para empezar). Era la recomendación de partida: un repetidor pequeño por WebSocket con códigos de sala (funciona en datos móviles y sin tocar el router); necesita un alojamiento que el usuario contrata o crea.

**Lo que dice el código hoy** (revisión del 10-11-2026, para no descubrirlo a mitad de camino):
- Guardado: un JSON por personaje con id único, versión de formato y `last_played` (`character_saves.gd`, `character_data.gd:26`), alijo por espacio (`stash.gd`), tres espacios, clasificación global sin versión (`ladder.gd`). Buena base para la nube; falta un contador de revisión y saber en qué dispositivo se guardó.
- Mundo: un único `player` repartido a mano a todos los gestores (276 accesos `player.` en `scripts/game/`, 141 en `skill_controller.gd`), pausa con `get_tree().paused` en 7 sitios, golpe congelado con `Engine.time_scale`, azar global mezclado con el propio. No hay nada de red salvo la búsqueda de actualizaciones. El cooperativo exige abrir todo eso primero (fase 53).
- Ventanas: 11 `ConfirmationDialog`/`AcceptDialog` nativos (borrar personaje, salir, logros, crafteo, atlas, controles, clasificación, deuda técnica, registro, comparar y construcciones).

**Pilares:**
1. Cada build se siente distinta en las manos, no solo en los números.
2. Leer el combate de un vistazo.
3. El humor de programador en nombres, efectos, sonidos y textos.
4. Pixel art coherente: lo nuevo se dibuja en la rejilla de píxeles del filtro del mundo.
5. **Fluidez:** nada entra, sale ni cambia de golpe; todo lo que se mueve tiene anticipación, movimiento y asentamiento.

---

## Cómo se ejecuta (protocolo para Claude)

Estados: `[ ]` pendiente · `[~]` en curso · `[x]` hecha · `[!]` bloqueada (con el motivo en la línea siguiente) · 🛑 = punto de revisión: al terminarla, **parar y esperar el visto bueno del usuario** antes de seguir.

1. **Elegir**: la primera tarea `[ ]` de la cola, de arriba abajo. Si hay una `[~]`, retomarla primero (quedó a medias).
2. **Marcar** `[~]` antes de empezar.
3. **Entender**: leer los archivos que cita la tarea, `README.md` y los docs relacionados (`docs/estilo.md`, `docs/estilo_visual.md`, `docs/lore.md`, `docs/habilidades_y_ram.md`, `docs/voces.md`). Seguir el estilo del código existente.
4. **Hacer** lo que dice la tarea, sin ampliar el alcance. Si aparece trabajo extra, añadirlo como tarea nueva en la fase que toque, no hacerlo ahora.
5. **Comprobar**: `powershell -File tools/run_checks.ps1 -Rapida` debe terminar con las tres en `[OK]`. Si la tarea cambia zonas, enemigos o jefes concretos, además `-Zonas id1,id2`. La integración completa de 30 min no se corre en cada tarea. Añadir pruebas en `tests/test_core.gd` para la lógica nueva. Para lo visual, una captura en `docs/capturas/` (antes/después cuando sirva).
6. **Cerrar**: cambiar `[~]` por `[x]`, añadir una línea al **Registro** del final (fecha, ID, qué se hizo en una frase) y actualizar `README.md` si cambia algo visible para el jugador.
7. **Commit** con mensaje en español al estilo del repositorio. Sin push. Una versión solo se sube a GitHub con el visto bueno del usuario para esa versión.
   - Las tareas «Versión X» suben el número en `project.godot`, exportan con `tools/publicar_version.ps1` (mirar en el registro de la exportación que sale `REQUEST_INSTALL_PACKAGES`), rehacen Windows con `tools/build_release.ps1`, escriben `docs/prueba_celular_X.md` y la línea de la versión en `README.md`. Desde la 4.6, cada versión se instala **desde el propio juego**: eso también se prueba.
   - Secretos: ninguna clave privada, contraseña ni token entra en el repositorio ni en el APK. Las claves públicas del servicio van en un archivo de configuración con su ejemplo (como `export_presets.example.cfg`).
   - Lo que toca la red se prueba con un servidor de mentira dentro de `tests/` (respuestas lentas, cortes, errores): `run_checks` no depende de internet.
8. **Bloqueo**: si algo impide terminarla, marcarla `[!]`, escribir el motivo debajo, revertir lo que quede roto y pasar a la siguiente.
9. **Seguir** con la siguiente tarea, salvo que la recién hecha sea 🛑 o el usuario haya pedido solo una.

---

## Pendiente de la versión anterior

- Revisión de la 4.4.0 en el teléfono (T231 🛑), sobre todo el toque real con el dedo en la pantalla de habilidades: `docs/prueba_celular_4.4.md`.
- Revisión de la 4.5.0 (T232): `docs/prueba_celular_4.5.md`. La actualización desde el juego solo se puede probar de verdad al publicar la 4.6 encima.
- Revisión de la 4.6.0 (T235 🛑): `docs/prueba_celular_4.6.md`. Lo primero, actualizar de la 4.5 a la 4.6 desde el propio juego.
- Revisión de la 5.0.0 (T242 🛑): `docs/prueba_celular_5.0.md`. Actualizar de la 4.6.1 a la 5.0 desde el juego y traer al celular la partida guardada desde el PC.
- Revisión de la 5.1.0 (T248 🛑): `docs/prueba_celular_5.1.md`. Sincronización sola entre PC y celular, un conflicto a propósito y la pestaña «Mundo».
- Revisión de la 5.2.0 (T253 🛑), la 5.3.0 (T261 🛑) y la 5.4.0 (T265 🛑): `docs/prueba_celular_5.2.md`, `5.3.md` y `5.4.md`. Encontrarse en la wifi, pelear juntos, y jugar por internet con código y con amigos (dos cuentas; el celular por datos).
- Revisión de la 6.0.0 (T269 🛑): `docs/prueba_celular_6.0.md`. Un acto entero con otra persona, de principio a jefe.
- Revisión de la 6.1.0 (T273 🛑): `docs/prueba_celular_6.1.md`. Intercambiar y regalar, frases y chat (y **escuchar las 16 tomas de voz**), reconectar apagando la wifi del celular y relevar al anfitrión.
- Revisión de la 6.2.0 (T276 🛑): `docs/prueba_celular_6.2.md`. Las zonas donde se sintió estrecho, solo y en grupo; si agobia, si queda vacío y si va lento en el celular con multitud.
- Revisión de la 6.3.0 (T282 🛑): `docs/prueba_celular_6.3.md`. **Lo primero, pasar la «Prueba de rendimiento» en el teléfono y mandar el informe**; después, si va fluido con multitud y si la calidad automática molesta.
- Revisión de la 6.4.0 (T287 🛑): `docs/prueba_celular_6.4.md`. Si las manadas dormidas y los turnos se sienten bien o artificiales, si hay respiros, si se entiende qué te pega y si se sube de nivel más despacio.
- Revisión de la 6.5.0 (T293 🛑): `docs/prueba_celular_6.5.md`. Los arreglos de la escena de llegada y de las cejas, el mapa para el dedo, las flechas de guía, «Es mejor» y recoger solo.
- Del usuario, fuera del juego: cambiar la clave secreta de Supabase que pegó en el chat y la contraseña de su cuenta; variables `NUBE_URL` y `NUBE_CLAVE_PUBLICA` en GitHub y el flujo en la rama principal (`tools/nube/README.md`); borrar la tabla `prueba`.

---

## Cola

## Fase 47 — Actualizar sin salir del juego (versión 4.5.0)

### [x] T232 · Actualizar desde el juego y panel «Nueva versión» · M
Origen: usuario
- En Android el juego descarga el APK con barra de progreso y abre el aviso de instalación de Android; el permiso «instalar apps de esta fuente» se pide una sola vez, desde el juego.
- Panel grande con el estilo de las ventanas en el título, en lugar del botón pequeño. En PC abre la página de la última versión.
- Versión 4.5.0 publicada.

## Fase 48 — Ventanas del juego, no del sistema (versión 4.6.0)

Los avisos de «¿Borrar a Alf para siempre?» y «¿Salir del juego?» son ventanas nativas de Godot: grises, pequeñas y con otra letra, encima de una interfaz al 140 %. Lo mismo, en menor medida, las ventanas de la pausa.

### [x] T233 · Aviso propio para confirmar (borrar y salir) · M
Origen: usuario
- `UiModal`: tarjeta con `UiStyle.window_style` (raya del acento, grafo de tres nodos), título en turquesa, texto a 18-20, fondo oscurecido que tapa lo de detrás y entrada con `UiMotion`.
- Botones grandes (56 px de alto como mínimo con el dedo, 44 en PC), uno al lado del otro y a todo el ancho en el celular. La acción que destruye, en rojo (`UiStyle.DANGER`) y nunca la que queda bajo el pulgar por defecto; la segura, dorada.
- Sigue el tamaño de interfaz, respeta los márgenes seguros (muesca) y nunca se sale de la pantalla. Esc, Atrás de Android y tocar fuera = la opción segura. Mando y teclado: foco en la segura.
- Sustituye «Borrar personaje» (`main_menu.gd:221`) y «¿Salir del juego?» (`game_data.gd:188`, título y menú). El borrado enseña la tarjeta del personaje (retrato, nivel, clase) para que se vea qué se borra.
- Prueba: el aviso cabe a 100 %, 140 % y 200 % en 1600×900 y en 2400×1080; capturas antes/después en PC y celular.

### [x] T234 · Las ventanas de la pausa, con el mismo traje · M
Origen: usuario
- Logros, crafteo, atlas, controles, clasificación, deuda técnica, registro, comparar y construcciones dejan de ser `AcceptDialog`: pasan a ser ventanas del juego (`decorate_window`, `window_header` con su ✕ grande, desplazamiento con el dedo).
- `GameUI.show_popup` se queda como la única puerta para abrirlas (tamaño, márgenes y que quepan), ya sin `Window`.
- Prueba: no queda ningún `ConfirmationDialog` ni `AcceptDialog` en `scripts/`; cada ventana se abre y se cierra con el dedo, con Esc y con Atrás. Capturas de las nueve.

### [x] T235 · Versión 4.6.0 y primera actualización desde el juego · S 🛑
Origen: usuario
- Publicar la 4.6.0. Es la primera que llega por el camino nuevo: en el celular con la 4.5, el panel «Nueva versión» → descargar → permiso (una vez) → «Actualizar».
- Si algo de ese camino falla en el teléfono, se arregla aquí antes de seguir: todo lo demás del roadmap se reparte por él.

## Fase 49 — Tu cuenta, tu partida en todas partes (versión 5.0.0)

Al acabar esta fase: creas tu cuenta en el PC con tu correo, subes la partida, entras en el celular y la traes. A mano y con un resumen claro de qué hay en cada lado; la sincronización sola llega en la fase 50.

### [x] T236 · Elegir el servicio de cuentas · S 🛑
Origen: usuario
- `docs/cuentas_propuesta.md`: Supabase, Firebase y un servidor propio, comparados en lo que importa aquí: precio y límites del plan gratuito, entrar sin contraseña (código al correo) o con Google, cómo se protegen los datos de cada jugador, qué pasa si el servicio cierra o se queda sin cuota, y cuánto código pide desde Godot (solo `HTTPRequest`, sin plugins ni build de Gradle).
- Prueba pequeña con el recomendado: desde el juego en PC y en Android, entrar con un correo y escribir y leer una fila. Sin interfaz bonita todavía.
- Lo que hace el usuario: crear el proyecto en el servicio y pegar la dirección y la clave pública en el archivo de configuración. Recomendación de partida: Supabase con código al correo.

### [x] T237 · El paquete de partida · M
Origen: usuario
- Formato 3 del guardado: cada personaje y el alijo llevan `revision` (sube en cada guardado), `updated_at`, el dispositivo que guardó (un id al azar por instalación, con nombre legible: «PC de casa», «Celular») y un resumen para enseñar sin abrirlo todo (nombre, clase, nivel, zona, tiempo jugado). Migración desde el 2 con copia.
- `SavePackage`: empaqueta y desempaqueta un espacio (personajes, alijo, clasificación) con huella de cada pieza; al desempaquetar valida versión y huellas, y **siempre** deja una copia de lo que va a pisar (`user://copias/<fecha>/`).
- La clasificación (`ladder.json`) gana versión.
- Prueba: ida y vuelta sin perder un byte, un paquete roto o de una versión futura se rechaza con un mensaje claro, y la migración 2→3 conserva los personajes de prueba.

### [x] T238 · Cliente de la nube · M
Origen: usuario
- `CloudClient`: crear cuenta y entrar con correo y contraseña (decidido en T236), mantener la sesión (renovarla sola), salir, pedir el correo de «olvidé mi contraseña»; subir y bajar piezas del paquete. Todo sin bloquear el juego, con tiempo límite y errores con nombre (sin red, contraseña incorrecta, correo ya registrado, correo sin confirmar, sesión vencida, cuota). La contraseña nunca se guarda: solo la sesión.
- La sesión se guarda en `user://` cifrada con una clave del dispositivo; nunca en los guardados ni en la telemetría.
- Servidor de mentira para las pruebas (lento, con cortes, con errores).
- Prueba: cada error lleva a su mensaje; una sesión vencida se renueva sin que el jugador se entere.

### [x] T239 · Pantalla «Cuenta» · M
Origen: usuario
- En el menú de personajes, una tarjeta arriba a la derecha: «Sin cuenta · Entrar» o «leinh… · en la nube ✓». Con el estilo del juego y pensada para el dedo.
- «Entrar» y «Crear cuenta» con correo y contraseña: casillas grandes, teclado de correo en el celular, ver/ocultar la contraseña, mínimo de caracteres a la vista y «Olvidé mi contraseña». En un dispositivo se entra una sola vez (la sesión se queda). Mensajes con el humor de siempre («401: no eres tú, o sí pero escribiste mal»).
- Jugar sin cuenta sigue igual que hoy: nada obliga a entrar.
- Capturas en PC y celular; el teclado del celular no tapa la casilla en la que se escribe.

### [x] T240 · Subir y traer la partida · M
Origen: usuario
- «Guardar en la nube» y «Traer de la nube», cada uno con una pantalla de dos columnas: **este dispositivo** y **la nube**, personaje por personaje (nivel, zona, tiempo jugado, cuándo y dónde se guardó), marcando cuál es más nuevo.
- Nada se pisa sin confirmarlo con el aviso de T233, y lo pisado queda en `user://copias/`. «Deshacer» durante esa sesión.
- Los tres espacios siguen siendo locales; la cuenta guarda uno (el activo) y se dice a las claras.
- Prueba con el servidor de mentira: subir en un «dispositivo», traer en otro, seguir jugando, volver a subir.

### [x] T241 · Tus datos son tuyos · S
Origen: usuario
- Reglas en el servicio para que cada cuenta solo lea y escriba lo suyo, con límite de tamaño por pieza. Guardadas en `tools/nube/` para poder rehacer el proyecto desde cero.
- Desde el juego: «Cerrar sesión» y «Borrar mi cuenta y mis datos de la nube» (con el aviso serio de T233). Los guardados locales no se tocan.
- `docs/privacidad.md`, corto y claro: qué se guarda (correo y partidas), dónde y cómo borrarlo. Enlace desde la pantalla de cuenta.
- Prueba: con la sesión de una cuenta no se puede leer la partida de otra.

### [x] T242 · Versión 5.0.0 · S 🛑
Origen: usuario
- Publicar. Prueba del usuario: crear la cuenta en el PC, subir, entrar en el celular, traer, jugar un rato, subir y traer de vuelta en el PC.

## Fase 50 — Se sincroniza sola (versión 5.1.0)

### [x] T243 · Sincronizar sin pedirlo · M
Origen: usuario
- Al abrir el juego, al volver al menú y al pasar a segundo plano en Android: se compara la `revision` de cada personaje y del alijo y solo viaja lo que cambió. Durante la partida no se sube nada (sin tirones ni datos gastados).
- Indicador pequeño y constante en el menú y en la pausa: nube ✓, subiendo, pendiente, sin conexión. Tocarlo dice cuándo fue la última vez.
- Ajuste «Sincronizar solo con wifi» (por defecto, sí en el celular).
- Prueba: dos «dispositivos» que juegan por turnos quedan iguales sin tocar ningún botón.

### [x] T244 · Cuando los dos dispositivos cambiaron · M
Origen: usuario
- Si un personaje avanzó en dos sitios sin sincronizar, pantalla «Dos versiones de Alf»: dos tarjetas con nivel, zona, tiempo jugado, última vez y dispositivo; se elige una y la otra queda como copia recuperable, nunca borrada.
- El alijo se resuelve igual (entero, sin mezclar objetos: mezclar duplicaría o perdería).
- «Copias» en la pantalla de cuenta: las últimas 10, con «Restaurar».
- Prueba: ningún camino del conflicto pierde un personaje; restaurar una copia deja el juego como estaba.

### [x] T245 · Sin conexión y con mala conexión · S
Origen: usuario
- Lo que no pudo subir queda en cola y sale en cuanto hay red; un corte a mitad no deja nada a medias ni en la nube ni en el dispositivo.
- Sin red el juego arranca igual de rápido que hoy (el aviso de actualización ya lo hace: mismo tiempo límite).
- Prueba con el servidor de mentira: cortes en cada paso de una subida y de una bajada.

### [x] T246 · Clasificación en línea · M
Origen: Claude
- Las tablas de oleadas y de jefes (`ladder.gd`) con una pestaña «Mundo»: los mejores de todas las cuentas y tu puesto, por clase. Nombre público que eliges (con filtro de nombres) y que se puede cambiar.
- Solo cuentan las marcas hechas desde esta versión; el servidor rechaza lo imposible (oleada 500 en dos minutos).
- Es la primera vez que se ve a otros jugadores: tiene que lucir (podio, tu fila resaltada, entrada escalonada).

### [x] T247 · Cómo va a ser el cooperativo · S 🛑
Origen: usuario
- `docs/coop_propuesta.md`, con maquetas donde ayude. Decide, con una recomendación en cada punto:
  - **Quién manda**: el juego del anfitrión es el mundo; los demás envían lo que hacen y reciben lo que pasa (recomendado, sin servidor de juego que pagar).
  - **Cuántos**: de 2 a 4.
  - **Botín**: propio de cada jugador, cada uno ve el suyo (recomendado) frente a compartido.
  - **Historia**: se juega la del anfitrión; a los invitados les cuenta la misión si van por la misma.
  - **Dificultad**: más vida y más enemigos por jugador; cuánto.
  - **Muerte**: reanimar al compañero frente a volver al campamento.
  - **Pausa**: en línea el mundo no se para (el menú sí se abre). El golpe congelado, solo en lo visual.
  - **Primer modo**: el Incidente (oleadas) antes que la historia, porque es una sola arena sin misiones.
  - **Trampas**: es entre amigos; no se persigue, pero la clasificación en línea no acepta marcas de partidas en grupo hasta tener cómo validarlas.
- Esta tarea va en la 5.1 para que la revisión de la versión y la del diseño sean una sola parada.

### [x] T248 · Versión 5.1.0 · S 🛑
Origen: usuario

## Fase 51 — Dos juegos que se hablan

### [x] T249 · La sesión: anfitrión, invitados y la red local · M
Origen: usuario
- `NetSession`: crear partida, unirse, salir, quién está; versión del juego comprobada al entrar («tu amigo va en la 5.1, tú en la 5.2: actualiza», con el botón de actualizar). Un solo transporte para todo el roadmap (el que se pueda llevar luego a internet sin reescribir: WebSocket).
- Encontrar partidas en la misma wifi sin escribir direcciones: el anfitrión se anuncia y aparece en una lista («Partida de Alf · campamento · 1/4»).
- Herramienta de pruebas: `tools/dos_ventanas.ps1` abre dos juegos en el PC, uno anfitrión y otro invitado, y la integración aprende a hacer lo mismo sin ventanas.
- Prueba: entrar, salir, anfitrión que se va, versión distinta, sala llena.

### [x] T250 · Verse en el campamento · M
Origen: usuario
- En el campamento (sin enemigos, por eso va primero) cada jugador ve a los demás con su aspecto real: clase, peinado, equipo y arma (`student_hero.gd`), su nombre y su nivel encima, caminando con suavidad aunque la red vaya a saltos.
- Cada uno habla con los NPC, compra y usa su alijo por su cuenta; lo que hace uno no le abre ventanas al otro.
- Captura de dos ventanas con dos personajes distintos en el mismo campamento.

## Fase 52 — El campamento compartido (versión 5.2.0)

### [x] T251 · Pantalla «Jugar con alguien» · M
Origen: usuario
- Desde el menú de personajes y desde el campamento: «Crear partida» y «Unirse», la lista de partidas de la red, quién está dentro (retrato, clase, nivel) y «Salir del grupo». Grande y clara en el celular.
- En el juego, los compañeros aparecen arriba a la izquierda (retrato y nombre; la vida llegará con el combate).
- Avisos con humor en el registro: «Lain se ha unido (merge sin conflictos)».

### [x] T252 · Emotes, señales e inspeccionar · M
Origen: Claude
- Rueda de ocho emotes con humor de programador (👍 «LGTM», «funciona en mi máquina», café, facepalm…), con su animación y su sonido; con el dedo, mantener sobre el propio personaje.
- Señal en el suelo («por aquí», «cuidado», «botín») que los demás ven en el mundo y en el minimapa.
- Tocar a un compañero: ver su equipo, sus placas y sus RAM con los tooltips de siempre, y comparar con lo tuyo.

### [x] T253 · Versión 5.2.0 · S 🛑
Origen: usuario
- Prueba del usuario: PC y celular en la misma wifi, verse, saludarse, inspeccionarse. Primera vez que el juego deja de ser de uno solo.

## Fase 53 — El mundo admite a más de uno (cimientos, sin versión)

La fase más ingrata y la más importante: hoy todo el combate da por hecho que hay un solo `player`. Con un jugador el juego tiene que quedar **exactamente igual** (misma integración, mismos tiempos). Cada tarea termina con una demo de dos ventanas y su captura.

### [x] T254 · Azar con semilla y sin pausas globales · M
Origen: usuario
- La simulación (zona, enemigos, botín, eventos) usa generadores propios sembrados desde la semilla de la sesión; se acaban los `randi()`/`randf()` globales en `scripts/game/` y `scripts/items/` (lo visual puede seguir con el global).
- En una sesión con invitados, `get_tree().paused` y `Engine.time_scale` no tocan el mundo: los menús se abren encima y el golpe congelado es solo de cámara y de efectos.
- Prueba: la misma semilla da la misma zona, los mismos enemigos y el mismo botín dos veces; una prueba estática cuenta los `randi()` globales que quedan en simulación (cero).

### [x] T255 · Los enemigos conocen a todos los jugadores · L (1 de 3)
Origen: usuario
- Registro de jugadores de la partida; `EnemyManager`, `Zone`, `zone_events` y los acompañantes dejan de tener «el» jugador: eligen objetivo (el más cercano, con memoria de quién les pegó y sin cambiar a cada fotograma), y las áreas, auras y proyectiles afectan a todos.
- Jefes: sus fases y frases apuntan a quien toca; los ataques dirigidos avisan a su objetivo.
- Demo: un segundo jugador títere quieto en la zona; los enemigos se reparten entre los dos.

### [x] T256 · Cada jugador, sus habilidades · L (2 de 3)
Origen: usuario
- `SkillController` por jugador (hoy 141 accesos a `player.`): maná, enfriamientos, invocaciones, auras y estados son de quien lanza; las invocaciones saben de quién son y las auras alcanzan a los compañeros que estén dentro.
- Demo: el títere lanza una rotación fija de habilidades y mata enemigos sin tocar los números del otro.

### [x] T257 · Lo que es de cada uno · L (3 de 3)
Origen: usuario
- Botín según lo decidido en T247 (propio por jugador: cada uno genera y ve el suyo con su filtro), experiencia repartida a los que están cerca, muertes y rachas por jugador, informe de zona por jugador.
- El HUD, la cámara, el minimapa y el sonido son del jugador **local**; los demás se ven en el mundo con su barra de vida y su nombre.
- Prueba: la integración completa de un jugador da los mismos resultados que antes de la fase (botín, experiencia, tiempos), y una nueva con dos títeres termina una zona sin errores.

## Fase 54 — Pelear juntos (versión 5.3.0)

### [x] T258 · El combate viaja por la red: lo que viaja · L (1 de 3)
Origen: usuario
- El anfitrión simula; viajan las posiciones y los estados de los enemigos, sus proyectiles, sus avisos, las muertes y la vida de los jugadores, a un gestor de enemigos «espejo» en el invitado que lo enseña suavizado.
- Presupuesto: que funcione bien con 150 ms de retraso y un 2 % de pérdida, y que una oleada grande no pase de un ancho de banda razonable para datos móviles (medirlo y escribirlo): `docs/red_combate.md`.
- (Partida en dos al hacerla, 11-11-2026: lo del invitado dentro del mundo pasa a T258b.)

### [x] T258b · El combate viaja por la red: el invitado dentro · L (2 de 3)
Origen: usuario (salió de partir T258)
- El invitado sigue al anfitrión a su zona de combate (la misma zona, con su semilla) y vuelve con él al campamento; su mundo usa el gestor espejo en vez de simular.
- El invitado envía su personaje al entrar y sus habilidades al lanzarlas; el anfitrión las ejecuta con su títere (`World.add_puppet`, `SkillController.cast`) y mueve al títere con la posición que le llega. El invitado ve su propio personaje responder al instante (se mueve y lanza sin esperar al anfitrión).
- El anfitrión decide el daño: la vida del invitado llega con cada instantánea, y su experiencia y su botín (`World.loot_granted`) por el canal fiable; el botín cae en **su** suelo, con su filtro.
- `tools/dos_ventanas.ps1` gana «mala red» (retraso y pérdida simulados, `NetCombat.debug_delay`/`debug_loss`). Demo: dos ventanas limpiando una oleada, y la misma prueba con dos procesos sin ventana en `run_checks`.

### [x] T259 · Sentir al compañero · M (3 de 4)
Origen: usuario
- Vida y maná de los compañeros en sus retratos y sobre sus cabezas, flecha en el borde de la pantalla cuando están fuera.
- Caer y levantar: quien cae queda «en core dump» y un compañero lo reanima (lo decidido en T247); si caen todos, se acaba el intento.
- Dificultad por jugador según T247, a la vista («2 jugadores: +70 % de vida enemiga y +25 % de enemigos»).
- (Partida al hacerla, 11-11-2026: los efectos de habilidad y los números de daño de los compañeros pasan a T259b.)

### [x] T259b · Ver pelear al compañero · M (4 de 4)
Origen: usuario (salió de partir T259)
- En la pantalla del invitado, cada compañero es un jugador de verdad (un títere con su personaje, como ya pasa en el anfitrión) en vez de un dibujo de la presencia: el anfitrión reparte los personajes del grupo y reenvía cada habilidad lanzada (las suyas y las de los demás invitados), y cada juego la ejecuta en su copia para ver sus efectos completos (las 62 firmas) y sus invocaciones.
- Las invocaciones del propio invitado dejan de ser solo suyas: las de verdad pelean en el anfitrión; decidir si se ven desde ahí o se quedan como hoy.
- Los números de daño de los compañeros, más discretos que los tuyos: el anfitrión dice de quién es cada golpe.
- El escudo de energía y el maná del invitado, corregidos desde el anfitrión.

### [x] T260 · Incidente cooperativo · M
Origen: usuario
- El modo de oleadas, de 2 a 4: sala de espera con «Listo», cuenta atrás, oleadas que escalan con el grupo, informe final de equipo con forma de log de build (quién hizo más daño, quién reanimó más, «la muerte más tonta» del grupo) y tabla local de equipos.
- Si se cae el anfitrión, la partida termina con su informe, sin perder lo ganado hasta ahí.

### [x] T261 · Versión 5.3.0 · S 🛑
Origen: usuario
- Prueba del usuario: PC y celular en la misma wifi, un Incidente entero. Lo que haya que ajustar del tacto del combate en red se apunta aquí como tareas antes de salir a internet.

## Fase 55 — Por internet (versión 5.4.0)

### [x] T262 · Elegir cómo se conectan por internet · S 🛑
Origen: usuario
- `docs/internet_propuesta.md`: repetidor propio por WebSocket (recomendado: sin abrir puertos, funciona en datos móviles, un programa pequeño), conexión directa con ayuda para atravesar el router, o servicio de terceros. Precio, retraso añadido, qué pasa si se cae y cuánto cuesta mantenerlo.
- Prueba pequeña: el Incidente de la 5.3 entre el PC por cable y el celular por datos móviles a través del recomendado.
- Lo que hace el usuario: crear el alojamiento del repetidor.

### [x] T263 · Código de sala · M
Origen: usuario
- «Crear partida» da un código corto y fácil de dictar («KERNEL-42»); «Unirse» lo pide con casillas grandes. Botón de compartir el código por el sistema del celular.
- El repetidor (`tools/repetidor/`, con su guía de despliegue) solo deja entrar a cuentas con sesión, limita salas y tráfico, y no guarda nada de las partidas.
- Indicador de calidad de conexión por jugador (verde, ámbar, rojo) y aviso claro cuando la red no da para jugar.

### [x] T264 · Amigos · M
Origen: Claude
- Lista de amigos por cuenta: añadir con un código de amigo, ver quién está jugando y en qué («Lain · Incidente, oleada 12»), «Unirse» e «Invitar» con un toque, sin dictar códigos.
- Bloquear y quitar; nadie que no sea tu amigo ve si estás conectado.

### [x] T264b · Solicitudes de amistad · S
Origen: usuario
- Pedir amistad con el código de amigo **o con el nombre del personaje**; el otro la **acepta o la rechaza**. Nadie se hace amigo sin aceptar.

### [x] T265 · Versión 5.4.0 · S 🛑
Origen: usuario
- Prueba del usuario: una partida con alguien que está en otra casa.

## Fase 56 — La historia, juntos (versión 6.0.0)

### [x] T266 · Zonas de la historia en grupo · L (1 de 3)
Origen: usuario
- Las zonas generadas, sus mecánicas al azar y sus eventos, en sesión: todos ven la misma zona (semilla de la sesión), viajar por waypoint lleva al grupo con un «¿Vamos?» que cada uno acepta, y cada uno conserva su mapa explorado.
- Quien llega tarde entra a la zona en curso; quien se va no la rompe.

### [x] T267 · Misiones, escenas y diálogos en grupo · L (2 de 3)
Origen: usuario
- Según T247: avanza la historia del anfitrión y los invitados que van por la misma misión también la cumplen; a los demás no se les adelanta nada (sin destripes ni saltos).
- Escenas con cámara y diálogos con voz: las ve el grupo a la vez, con «saltar» por votación; los NPC de tienda y de alijo siguen siendo de cada uno.
- Niveles distintos: aviso al unirse si la diferencia es grande, y la experiencia se ajusta para que no se pueda «remolcar» sin jugar.

### [x] T268 · Jefes para un grupo · L (3 de 3)
Origen: usuario
- Los jefes de los cuatro actos con un grupo: vida y patrones por número de jugadores, ataques que obligan a repartirse o a juntarse, su barra y sus frases para todos, la entrada de jefe sincronizada.
- Reanimar en plena pelea; si cae el grupo, la arena se reinicia para todos.
- Botín de jefe propio de cada uno, y epílogo para todos.

### [x] T269 · Versión 6.0.0 · S 🛑
Origen: usuario
- Prueba del usuario: un acto entero con otra persona, de principio a jefe.

## Fase 57 — Vida en común (versión 6.1.0)

### [x] T270 · Comercio entre jugadores · M
Origen: Claude
- En el campamento: ventana de intercambio con dos mitades, «Aceptar» de los dos y una cuenta atrás si algo cambia a última hora. El anfitrión valida que el objeto existe y pasa de un inventario al otro una sola vez.
- Tirar un objeto al suelo para un compañero concreto, también en combate.

### [x] T271 · Hablar sin teclado · S
Origen: Claude
- Frases rápidas («voy», «espera», «necesito refrescos», «buen commit») en una rueda, con la voz del personaje donde haya toma; chat de texto opcional en PC, con filtro, silenciar y apagarlo del todo.

### [x] T272 · Reconectar · M
Origen: Claude
- Si a un invitado se le cae la red o cambia de wifi a datos, vuelve a la misma partida y a su sitio en menos de un minuto sin perder botín ni experiencia.
- Si se cae el anfitrión en la historia, lo ganado por cada uno está guardado y se ofrece seguir con otro del grupo como anfitrión desde el último waypoint.

### [x] T273 · Versión 6.1.0 · S 🛑
Origen: usuario

## Fase 58 — Mapas a la medida del grupo (versión 6.2.0)

Pedido por el usuario tras jugar la historia en grupo: con dos o más jugadores los pasillos se sienten muy chicos y los espacios, limitados. Hoy `ZoneLayout` no sabe cuántos juegan: los pasillos entre salas miden 2 celdas (160 px), los que unen puntos clave 3, el paso del rodeo 5, y la cueva deja gargantas de 1 celda.

### [x] T274 · El generador conoce el tamaño del grupo · M
Origen: usuario
- **Crece para todos, también con 1 jugador** (decidido por el usuario el 12-11-2026): el mapa de solitario deja de ser el de hoy. `ZoneLayout.generate(def, semilla, jugadores)`:
  - Salas y pasillos: pasillos de 2 → 4 celdas (5 con 3-4 jugadores) y salas más grandes (de 6-13 × 5-9 a 8-16 × 7-12).
  - Pasillos entre puntos clave: de 3 → 5 celdas. Paso del rodeo: de 5 → 8.
  - Racks: calles más anchas y más claros «para pelear». Plaza: menos islas y más separadas.
  - Cueva: una pasada que ensancha toda garganta de menos de 4 celdas.
  - La zona crece para que lo ancho no se coma las salas ni los rincones: ≈ +15 % de lado con 1 o 2 jugadores, hasta +30 % con 4.
- Las zonas ya visitadas de una partida guardada se regeneran con la forma nueva al volver (misma semilla, otro mapa): comprobar que el botín y las monedas guardados en el suelo caen en suelo alcanzable y que el mapa explorado guardado no queda desencajado (si no encaja, se borra el de esa zona).
- Garantía con prueba: con cualquier número de jugadores, entre dos puntos clave cualesquiera hay un camino por el que cabe un círculo de 2 celdas de radio (320 px de ancho libre), en 200 semillas por plantilla. Y lo de siempre (`check()`): todo alcanzable, salidas lejos de la entrada.
- El tamaño del grupo se fija **al crear la zona** y viaja con la semilla: el invitado y quien llega tarde generan el mismo mapa, y no cambia aunque alguien entre o salga a mitad. Se guarda con la instancia, para que volver a una zona ya visitada no la cambie.
- `capture_screens -- semillas` con la misma semilla antes (generador de hoy), en solitario y con 4 jugadores, lado a lado, de las cuatro plantillas (`docs/capturas/estetica/274_*.png`).

### [x] T275 · Lo que va dentro del mapa ancho · M
Origen: usuario
- Que lo ancho no quede vacío ni se vuelva a estrechar: las manadas se reparten por la superficie nueva (misma densidad por celda que antes de T274, también en solitario, sobre el ajuste por jugadores que ya existe), y los obstáculos y el decorado no taponan los pasillos (ancho libre medido **después** de colocarlos).
- Mecánicas de zona, salas temáticas, rincón del tesoro y eventos: caben y siguen alcanzables en las zonas de grupo de los cuatro actos (`-Zonas` con una por estilo).
- Que no se haga larga: el paseo de la entrada a la salida no crece más de un 20 % respecto al generador de antes de T274 (prueba; con 3-4 jugadores la zona es un 22-30 % mayor a propósito y el tope es 40 %).
- `dos_historia` y `dos_jefe` siguen en `[OK]`.

### [x] T275b · Pelear en lo ancho · M
Origen: usuario (separada de T275: toca el movimiento de los enemigos y pide sus propias pruebas)
- Los enemigos usan el ancho: se abren y rodean en vez de llegar en fila (hoy no se apartan unos de otros). Sin cambiar su daño ni su vida, y con el espejo del invitado viéndolos igual.
- La cámara, el minimapa y el mapa grande siguen leyéndose con la zona más grande (capturas en PC y celular de la zona mayor con 4 jugadores).
- Medir en el perfil de celular los FPS dentro de la zona más grande de grupo con sus manadas (hoy solo se miden las pantallas iniciales, `tools/bench_screens.gd`) y compararlos con la misma zona hecha con el generador de antes.

### [x] T276 · Versión 6.2.0 · S 🛑
Origen: usuario
- Prueba del usuario con otra persona: las mismas zonas donde se sintió estrecho. `docs/prueba_celular_6.2.md` con qué mirar (pasillos, salas, cueva, y si ahora queda vacío o largo).

## Jugar a gusto en el celular (fases 59-61, pedidas el 12-11-2026)

Pedido por el usuario tras la partida de prueba con interfaz de celular: jugabilidad, experiencia de usuario y **que no se sienta lento en el móvil con muchos enemigos en pantalla**. El punto de partida, medido con `tools/play_mobile.tscn` (un piloto que juega con toques simulados) en este PC con el renderizador de celular: 65 fps con 26 enemigos en pantalla, 52 con 40 y 28 con 66; el peor fotograma, de 94 a 218 ms; la simulación de enemigos, solo 2-5 ms (lo caro es dibujar). En un teléfono de verdad no hay ninguna medida todavía.

Orden: primero que vaya fluido (59), luego que la multitud se pueda jugar y leer (60) y al final las comodidades (61). Cada fase es una versión.

## Fase 59 — Fluido con multitud (versión 6.3.0)

### [x] T277 · Saber dónde se va el fotograma · M
Origen: usuario
- Banco de multitud (`scenes/game/perf_test.tscn -- banco movil`): 0, 30, 60, 100 y 150 enemigos en pantalla peleando, con el perfil de celular. Por cada tramo: FPS medios, percentil 1 %, peor fotograma, y el coste **por partes** apagando una cada vez (cuerpos de enemigos, avisos de ataque, nombres y barras de vida, números de daño, efectos de habilidades, luces, filtro de píxeles, suelo y decorado, HUD, simulación, habilidades).
- **Medir en el teléfono de verdad**: «Prueba de rendimiento» en Pausa → Ajustes (minuto y medio) que deja un informe de texto para copiar, con el modelo del teléfono y los mismos números. Sin esto todo lo demás se ajusta a ciegas.
- Presupuesto escrito en `docs/rendimiento.md`: qué se exige con 60 enemigos en pantalla en PC con perfil de celular; la lista de lo más caro, ordenada. Las tareas siguientes atacan esa lista en orden.
- **Resultado: la medida contradijo lo supuesto y T278-T279 se reescribieron.** Lo caro no son los enemigos (ni sus cuerpos, ni sus avisos, ni su inteligencia), sino el suelo y el decorado (3.700 llamadas de dibujo con la zona vacía) y resolver el combate en la física.

### [x] T278 · El suelo y el decorado, baratos · M
Origen: T277 (`docs/rendimiento.md`, punto 1)
- La zona vacía gastaba 9,5 ms y 3.700 llamadas de dibujo por fotograma. **Hecho**: el suelo, las variantes, la banda del borde, las marcas y la orilla van en mallas (473-532 llamadas, 4,4 ms), y las manchas en una capa que solo se redibuja al cambiar.
- **Antes de optimizar, el reparto por función** (`Prof`): salieron dos causas que nadie buscaba, los números de daño (4-6 ms: rasterizaban la letra a un tamaño nuevo en cada fotograma) y `GameSettings.get_value` leyendo `settings.cfg` del disco en cada llamada. Arregladas las dos.
- Resultado en el banco: 60 enemigos de 22,8 a 11,7 ms (de 44 a 85 fps); 150, de 35,5 a 19,2 ms; peor fotograma de 65 a 27 ms; sin deriva. Capturas del bosque y el pantano antes y después: se ven igual.
- **No se llegó** a la meta de 400 llamadas con la zona vacía (532) ni a los 4 ms (4,4). El HUD y el dibujo de `EnemyManager` pasan a T279.

### [x] T279 · Los enemigos y el HUD, baratos · M
Origen: T278 (`docs/rendimiento.md`, «Reparto que queda»)
- **Enemigos dormidos**: a más de 1,6 veces el alcance de alerta de su objetivo solo corre su reloj (un paso entero de cada 8), y los obstáculos se miran por celdas. La simulación de una zona entera sin pelear baja de 2,5 a 0,43 ms.
- Avisos de ataque sin adornos cuando hay más de 10 a la vista, proyectiles enemigos en el lote de formas y HUD redibujado como mucho 30 veces por segundo (los botones pulsados, al instante).
- Resultado en el banco: 60 enemigos 7,6 ms (132 fps) y 100, 9,3 ms (108 fps): **las metas de la fase (≤ 9 y ≤ 12 ms) se cumplen en el PC.** `dos_historia` y `dos_jefe` en `[OK]`.
- No se hizo: quitar los diccionarios por enemigo del bucle de dibujo (0,7 ms con 60) ni envolver los ~2 ms sin medir. Quedan anotados en `docs/rendimiento.md`; se retoman si el informe del teléfono los señala.
### [x] T280 · Que responda al dedo · M
Origen: usuario
- **Medido antes de tocar nada, y en el PC ya cumplía**: el joystick y el botón de habilidad responden en 1 fotograma a 60 y a 30 fps (17-19 y 35-36 ms), sin toques perdidos; ningún fotograma de más de 30 ms en el primer ni en el segundo combate; la carga de la zona bloquea 65 ms con su tarjeta delante.
- La prueba de rendimiento lleva ahora las dos medidas (lista de tirones con la función culpable y respuesta al toque a 60, a 30 y sin tope), para que el informe del teléfono las traiga.
- Con FPS bajos el juego no va a cámara lenta: el movimiento va en la física a paso fijo.
- **No se hizo** la precarga de sombreadores, partículas y sonidos ni la reutilización de proyectiles y efectos: sin un tirón que medir en el PC habría sido trabajo a ciegas. Se retoma si el informe del teléfono enseña tirones (queda como T280b en el banco, «Técnica»).
### [x] T281 · Calidad que se adapta sola · S
Origen: usuario
- **Calidad automática** (Pausa → Gráficos; encendida de entrada en el celular): si la partida va por debajo del 75 % del objetivo de FPS durante 2 s, baja un paso (calidad alta → media → baja y, ya en baja, el modo ligero: avisos sin adornos, estados simplificados y números de daño agrupados). Tras 20 s yendo bien devuelve un paso; si recae enseguida, tarda el doble en volver a probar. Un aviso la primera vez. La calidad elegida por el jugador no se toca.
- Solo cuando ya no queda nada que quitar pasa a 30 FPS (lo que antes hacía a la primera el «FPS: auto»).
- **Ahorro de batería**: 30 FPS, calidad baja y modo ligero fijos.
- **No se hizo**: «cuánto carga cada ajuste» con cifras (sin medida en un teléfono serían inventadas; el botón dice qué carga más) ni los ajustes recomendados al primer arranque (necesitan el primer informe del teléfono para calibrarse; al banco, «Comodidad», donde ya estaba).
- Probado con pruebas de lógica (`_test_adaptive_quality`); **en una partida real no se ha visto bajar ni subir**, porque en este PC nunca va lento.
### [x] T282 · Versión 6.3.0 · S 🛑
Origen: usuario
- `docs/prueba_celular_6.3.md`: pasar la «Prueba de rendimiento» en el teléfono y mandar el informe; jugar una zona de plaza con multitud y decir si se siente lento y dónde.

## Fase 60 — Pelear en lo abierto (versión 6.4.0)

En los mapas anchos ya no hay pasillos que dosifiquen a los enemigos: llegan 20-50 a la vez. La 6.2 lo alivió con un 20 % menos de manadas y más aire en las entradas; aquí se arregla de verdad.

### [x] T283 · El piloto táctil, en las comprobaciones · S
Origen: partida de prueba del 12-11-2026
- `tools/play_mobile.tscn` va a la salida peleando lo que se le cruza, reaparece en el campamento al morir y vuelve a entrar (como el juego), con equipo mágico de su nivel y semilla fija por zona. Entra en `run_checks` como `piloto`, con topes de muertes, atascos, FPS y avance.
- Tabla de partida en `docs/jugabilidad.md`: cuatro zonas (tres del acto I y una del II), con mapa de 1 y de 4 jugadores, y las metas para T284-T286.
- **No se hizo**: «una zona por plantilla y por acto» (son 8 pasadas, no 32: cada tabla tarda media hora) ni exigir la salida en las comprobaciones (hoy llega 5 de 8 veces). El piloto va sin pasivas y con tres habilidades: en el acto II sus 12-19 muertes no son de fiar.
### [x] T284 · Cuántos te persiguen a la vez · M
Origen: partida de prueba del 12-11-2026
- **Manadas dormidas** en las zonas generadas de la historia: no te persiguen hasta verte a 320 px (antes, todo lo que estuviera a 850), herirlas o avisarlas un vecino de su manada. Lo que aparece después (emboscadas, invocados) y los únicos nacen despiertos.
- **Turnos de ataque** de los enemigos normales: 3 golpes cuerpo a cuerpo por intervalo a cada jugador, 3 disparos cada 0,8 s y 2 embestidas o golpes de área por segundo. Los élites no esperan. Vida y daño de cada enemigo, sin tocar.
- Comparación con los mismos mapas (zona2 y zona3, tres pasadas de cada caso): **de 7 a 2 muertes, un 19 % menos de daño y un 28 % menos de enemigos encima a la vez**. El primer ajuste (ver a 430 px, 4 golpes) no hacía nada medible y se cambió. Cuesta un 26 % menos de bajas por minuto.
- **No se hizo**: el contagio entre manadas con retraso (subía la presión, que es lo contrario de lo que se busca) ni que los que esperan turno rodeen o amaguen (esperan pegados, como antes). Sin jugar a mano: no se sabe cómo se siente que una manada cercana no reaccione.
### [x] T285 · Multitudes que se leen · M
Origen: partida de prueba del 12-11-2026
- **El personaje, a la vista**: con 6 enemigos o más a 150 px, un aro claro a sus pies y una flecha sobre la cabeza, dibujada por encima de los números de daño y los nombres; y las etiquetas del botín que caen sobre él se atenúan.
- **Lo que va a pegar ya destaca**: al aviso de ataque al que le quedan menos de 0,3 s se le sube la intensidad y cambia a naranja; con multitud, los demás se apagan un 40 %.
- **Nombres y frases**: como mucho 6 nombres de élite a la vez (los más cercanos; los únicos, siempre), el que pisaría a otro sube un renglón, y solo habla un enemigo a la vez.
- Capturas del perfil de celular con 30 y 60 enemigos, antes y después: `docs/capturas/interfaz/285_multitud_*.png`.
- **No se hizo**: el contorno del personaje cuando lo tapan (hay flecha y aro en su lugar) ni las capturas en PC. Con 60 enemigos encima los números de daño siguen tapando el cuerpo del personaje, y los nombres todavía pueden pisar el bocadillo.
### [x] T286 · El ritmo de la zona · M
Origen: usuario
- **Claros de calma** (de 2 a 6 por zona, sin manadas a 600 px) y **dos encuentros grandes** por zona (una manada con dos más pegadas y un élite al frente siempre, lejos de la entrada), con su aviso al acercarse. Para no subir la presión, un 12 % menos de manadas sueltas: de 731 a 641 en total.
- **La meta no se cumple como estaba escrita**: el tiempo sin ningún enemigo a 700 px pasa del 2 al 5 % (la meta era 15-35 %). Contando solo a los despiertos (los dormidos de T284 no presionan) sale un 13-59 %, pero esa medida no existe de antes de la tarea.
- **No se hizo**: anunciar desde lejos la salida y los rincones (va con T289) ni que despejar un claro dé un respiro propio (los claros de calma hacen ese papel). El piloto no llega siempre a la salida.
- Sin jugar a mano: no se sabe si el respiro y el encuentro grande se notan.
### [x] T287 · Versión 6.4.0 · S 🛑
Origen: usuario
- `docs/prueba_celular_6.4.md`: una zona de cada plantilla en solitario y una en grupo; si agobia, si aburre, y si se entiende qué te está pegando.

## Fase 61 — Cómodo en la mano (versión 6.5.0)

Lo que la partida de prueba dejó a la vista y lo que hacen otros ARPG de móvil, consola y Steam Deck (la lista entera, en el banco: «Móvil y portátil»).

### [x] T288 · HUD táctil despejado y mapa para el dedo · S
Origen: partida de prueba del 12-11-2026
- **Casillas vacías fuera** en táctil: las habilidades y pociones sin equipar no se dibujan ni se pueden tocar; vuelven con el inventario o las habilidades abiertos, para ver dónde cae lo que equipas.
- **Mapa grande**: cuatro botones para el dedo sobre el mapa (cerrar, acercar, alejar y «Marca», que deja el siguiente toque para poner o quitar una marca) y la leyenda sin «Tab», «rueda» ni «clic derecho».
- **Tocar el minimapa** abre y cierra el mapa superpuesto sobre el juego.
- Comprobado con toques simulados (`capture_screens -- mapa_tactil`): capturas en `docs/capturas/interfaz/288_*.png`.
- **No se hizo**: pellizcar para acercar ni arrastrar para mover (hay botones «+» y «−», y el zoom sigue centrado en el jugador), ni recolocar los botones que quedan (se quedan en su sitio: moverlos al equipar despista al pulgar). El mapa sigue tapando el centro con la niebla de lo no explorado.
### [x] T289 · La salida y la misión, a la vista · S
Origen: partida de prueba del 12-11-2026
- **La salida se marca desde que entras** en el minimapa y en el mapa grande, más tenue hasta que la ves (antes no aparecía hasta explorarla).
- **Flechas de guía** en el borde de la pantalla hacia lo que no se ve: las salidas de la zona con su nombre (hasta tres, las cerradas en gris), el objeto de misión y los compañeros (con su nombre y el color de su clase, también en el campamento). Se apagan en Pausa («Flechas de guía»).
- Captura: `docs/capturas/interfaz/289_flechas_tactil.png`.
- **A medias**: por abajo las flechas dejan 250 px libres para no caer sobre los medidores y los botones, así que una salida que queda hacia abajo se señala desde media pantalla y no desde el borde. Las flechas de compañeros y de misión no se vieron en captura (solo las de salida); su lógica es la misma.
### [x] T290 · «Es mejor»: equipar con un toque · M
Origen: otros ARPG (Diablo III de consola)
- Al recoger una pieza de equipo que mejora lo puesto sale un aviso encima de las pociones («▲ Es mejor: …» con las dos cifras que más cambian); tocarlo la equipa y deja la vieja en la mochila. Se va solo a los 8 s y espera si estás rodeado de enemigos o hay una ventana delante.
- «Recogidos», al lado: los últimos diez objetos de equipo cogidos que siguen en la mochila, con ▲ si mejoran, a un toque.
- La nota de «mejor» sale de las mismas cifras que la comparación del detalle del objeto (`CharacterData.summary`), cada una con su peso (`scripts/items/item_upgrade.gd`): DPS y vida pesan más, las resistencias menos.
- Pruebas (`_test_item_upgrade`) y toques simulados; capturas en `docs/capturas/interfaz/290_*.png`.
- **Sin afinar**: los pesos son un primer reparto, sin probar con builds reales (una maga puede querer escudo antes que vida). No compara placas ni RAM (solo equipo). No se probó en PC con ratón, solo en la disposición táctil.
### [x] T291 · Recoger solo y vender en lote · M
Origen: otros ARPG (Diablo Immortal, Grim Dawn)
- **Casi todo existía ya**: recoger solo por rareza respetando el filtro (T134, Pausa → Controles), las monedas con imán, y en la tienda vender de un toque el equipo normal, el normal y mágico o lo marcado como basura, con cuántos son y cuánto dan, sin tocar lo bloqueado con candado (T79).
- Lo que faltaba: **en el celular viene encendido** («mágico o más»); **lo que no es equipo se recoge siempre** (placas, RAM, pociones, objetos clave) con cualquier mínimo; el alcance sube de 50 a 85 px; y con la **mochila llena** sale un aviso (como mucho cada 20 s) que recuerda la venta en lote del campamento.
- **No se hizo**: el botón «Vender chatarra» dentro del aviso (el aviso solo lo dice) ni la venta en lote de lo raro. No hay objetos apilables en el juego, así que «todo lo apilable» quedó en «todo lo que no es equipo».
- Cambia un valor por defecto: quien juegue en el celular sin haber tocado ese ajuste empezará a recoger solo lo mágico o mejor.
### [x] T292 · Letra grande, poción automática y pausa al salir · S
Origen: otros ARPG (Diablo IV, Undecember)
- **Texto del mundo extra grande**: el ajuste llega ahora al 175 y al 200 % (nombres, etiquetas del botín, números de daño y avisos; antes el tope era 150 %).
- **Poción de vida automática** (Pausa → Controles; apagada de entrada): por debajo del 25, el 35 o el 50 % de vida bebe sola la primera poción de vida con cargas, si no hay ya una haciendo efecto.
- **Al salir de la app**: en solitario ya se pausaba y guardaba (existía). En grupo, donde el mundo no se para, el personaje queda protegido 8 s y los demás ven «(sale un momento de la app)» en el chat.
- **Sensibilidad del apuntado a mano** (Pausa → Controles): baja, normal, alta o muy alta.
- **No se hizo**: subir el máximo del tamaño de la interfaz (sigue en 160 %: las ventanas se ajustan a ese tope y más allá se salen de la pantalla) ni el texto extra grande de las descripciones, que van con el tamaño de la interfaz. El aviso al grupo va por el chat de texto: quien lo tenga apagado no lo ve.
- Pruebas (`_test_comfort_options`); los dos botones nuevos de Controles y la protección en grupo no se vieron funcionando en partida.
### [x] T293 · Versión 6.5.0 · S 🛑
Origen: usuario
- `docs/prueba_celular_6.5.md`: una sesión corta con todo lo nuevo, a una mano y a dos.

## Después de la 6.1 (sin cola todavía)

Ideas grandes que este roadmap deja preparadas y que se pasan a tareas cuando el usuario las elija:
- **Incidente semanal en línea**: semilla fija para todos, clasificación de la semana por clase y por equipos.
- **Clanes** («repositorios»): nombre, emblema, alijo de clan y su clasificación.
- **Temporadas** con modificadores globales y cosméticos de recompensa.
- **Servidor dedicado** para partidas sin anfitrión y para validar marcas en la clasificación.
- **Publicar en Google Play**: actualizaciones sin ningún permiso y cuenta de Google como forma de entrar.

---

## Catálogo de habilidades sin hacer

Las 16 que quedaron del catálogo de T207. Cada una trae algo que hoy no existe en el juego (la **novedad**).

### Técnico de Soporte (cuerpo a cuerpo, físico)
- **¿Probaste apagarlo y prenderlo?** · attack, melee, area. Un golpe seco que aturde y le **quita los buffs y auras** al enemigo. Novedad: disipar.
- **Cable Ethernet** · attack, melee. Latigazo de alcance medio que engancha al enemigo y lo **atrae** hacia ti; con el botón mantenido, lo hace girar y lo lanza contra otros. Novedad: tirón.

### Tester QA (cuerpo a cuerpo preciso)
- **Caso Borde** · attack, melee. Estocada con **crítico seguro** contra enemigos con más del 90 % o menos del 10 % de vida. Novedad: crítico condicional.
- **Regresión** · attack, melee, duration. El enemigo golpeado **repite el último daño recibido** 1 s después, como un eco. Novedad: eco de daño.

### Desarrolladora Frontend (a distancia)
- **Diseño Responsive** · attack, projectile. El proyectil se divide en más fragmentos **cuanto más lejos** está el objetivo. Novedad: escala con la distancia.
- **Z-index 9999** · spell, movement. Saltas «por encima de la capa»: 1 s intocable y caes disparando una lluvia. Novedad: invulnerabilidad corta ofensiva.

### Ingeniera de Prompts (caos y cadenas)
- **Alucinación** · spell, duration. Crea dos copias falsas de ti que **atraen a los enemigos** y estallan en caos al romperse. Novedad: señuelo.
- **Ventana de Contexto** · spell, area, duration. Mientras estás dentro del círculo, las últimas tres habilidades que lanzaste **se repiten solas** a mitad de daño. Novedad: repetición.

### Científico de Datos (elemental)
- **Overfitting** · spell, curse, duration. El enemigo recibe cada vez más daño del tipo que más le han hecho. Novedad: maldición que aprende.
- **Clustering K-means** · spell, area. **Junta a los enemigos** en tres puntos y luego cae un rayo en cada uno. Novedad: agrupar.

### Ingeniero DevOps (invocaciones)
- **Kubernetes** · spell, minion, persistent. Un nodo orquestador que **reinicia las invocaciones caídas** a los 3 s y reparte entre ellas el daño que recibe una. Novedad: resurrección de esbirros.
- **Cron Job** · spell, duration. Cada 2 s lanza sola la habilidad enlazada, aunque no estés atacando. Novedad: disparador por tiempo.

### Full Stack y de cualquier clase
- **Hotfix** · spell, buff. Cura al instante el 40 % de la vida, pero el 30 % vuelve como **daño diferido** en 4 s (se puede anular matando enemigos). Novedad: deuda; encaja con el árbol de deuda técnica.
- **404 Not Found** · spell, movement, duration. Te vuelves invisible: los enemigos **pierden el objetivo** 2 s y el primer golpe al salir es crítico. Novedad: sigilo.
- **Merge Conflict** · spell, projectile. Lanzas dos proyectiles que se curvan y, si **chocan entre sí**, explotan con daño doble. Novedad: proyectiles que interactúan.
- **Garbage Collector** · spell, area. Aspira los restos de los enemigos muertos cerca y te da vida o una carga por cada uno. Novedad: usar cadáveres.

---

## Banco de ideas (sin cola)

Ideas que no están en la cola. Se pasan a tareas cuando el usuario las elija.

### Interfaz
- Códice de enemigos: los vistos, sus debilidades, sus ataques y una animación.
- Historial del botín recogido en la zona, con filtro por rareza.
- Logros y subidas de nivel con una notificación más vistosa y con sonido propio.
- Comparar un objeto del suelo al pasar por encima, sin recogerlo.
- Tooltips de pasivas con «qué cambia en tu build» (antes/después con tus cifras).

### Comodidad
- Recoger oro y fragmentos sin pulsar (con radio ajustable).
- Repetir el último crafteo con un botón.
- Exportar e importar una build como código de texto (árbol, habilidades y RAM).
- Ajustes de gráficos recomendados según el teléfono al primer arranque.

### Juego
- Nueva partida+ al acabar el acto IV, con modificadores y cosméticos.
- Incidente semanal con semilla fija y su ladder local.
- Jefes opcionales escondidos en zonas generadas (un «bug legendario» por acto).
- Mascotas cosméticas que siguen al jugador (reutilizando el motor de T200).
- Aspecto de armas y atuendos independiente de las cifras (transfiguración).

### En grupo (propuestas del 12-11-2026)
- **Combos entre jugadores**: los estados de uno potencian las habilidades del otro (mojado + descarga, marcado + crítico), con su aviso «¡Combo!».
- **Habilidades de apoyo**: curar, escudar o acelerar a un compañero apuntándole; hoy todo es daño propio.
- **Mecánicas que piden a dos**: dos interruptores a la vez, escoltar un paquete, defender un servidor mientras el otro lo repara. Solo salen en grupo.
- **Encontrarse**: flecha hacia el compañero fuera de pantalla, marcar un punto en el minimapa e «Ir con…» desde un waypoint.
- **Resumen de zona del grupo**: daño, reanimaciones, botín y un «mejor commit» al terminar.
- **Mirar al compañero al caer**: la cámara sigue a quien queda vivo en vez de quedarse sobre tu cuerpo.
- **Severidad elegible**: el anfitrión sube la dificultad de la historia (P3 → P0) a cambio de mejor botín.
- **Incidente mayor**: un jefe opcional pensado para 3-4, con fases que obligan a repartirse.
- **Duelo amistoso** en el campamento y **carrera de incidente** (dos equipos, misma semilla).
- **Partidas abiertas**: lista pública de salas para quien no tiene con quién (pide moderación y denunciar).
- **Calidad de la conexión a la vista**: latencia de cada uno en «Jugar con alguien» y aviso cuando va mal.
- **Primera vez en grupo**: una guía corta de dos minutos (reanimar, frases, intercambio, botín de cada uno).

### Para llegar a más gente
- **Mando** en PC y en Android.
- **Inglés** (textos; las voces, con subtítulos), paso previo a Google Play.
- **Accesibilidad**: modo para daltonismo, texto más grande en combate, vibración, menos destellos.
- **«Enviar informe»** desde la pausa: registro y datos del dispositivo en un archivo para compartir, sin cuenta.
- **Tickets del día**: tres encargos diarios cortos con recompensa.

### Móvil y portátil (propuestas del 12-11-2026)

Lo que salió de la partida de prueba con la interfaz de celular (`tools/play_mobile.tscn`, un piloto que juega con toques simulados):
- **Presión de enemigos en lo abierto**: en los mapas anchos llegan 20-50 enemigos a la vez sobre el jugador (antes los pasillos los dosificaban). Tope de perseguidores a la vez, radio de alerta más corto y una zona de calma a la entrada.
- **Multitudes legibles**: los avisos de ataque (conos rojos) de treinta enemigos se apilan y tapan al personaje; fundirlos en una sola mancha y limitar los nombres de élite que se pisan.
- **Rendimiento con multitudes**: 28 fps en PC con 50 enemigos encima (perfil de celular); medir qué cuesta (avisos, nombres, sombras) y recortarlo.
- **Mapa grande para el dedo**: la leyenda habla de Tab, rueda y clic derecho; pellizcar para acercar, tocar para marcar y un botón de cerrar.
- **Casillas vacías fuera**: las habilidades y pociones sin equipar ocupan media esquina en táctil; no dibujarlas.
- **La salida, a la vista**: icono de la salida en el minimapa desde que se entra y flecha en el borde de la pantalla hacia la salida o la misión (Diablo IV tuvo que añadirlo en un parche).

Lo que hacen otros ARPG de móvil, consola y Steam Deck:
- **«Es mejor»**: al recoger algo mejor que lo puesto, aviso con flecha verde y equipar con un toque, sin abrir el inventario (Diablo III de consola).
- **Recogida automática por rareza** y de todo lo apilable, elegible en ajustes (Diablo Immortal, Grim Dawn).
- **Reciclar o vender en lote por rareza** con un botón (Diablo Immortal).
- **Ir solo al objetivo**: tocar la misión lleva al personaje; cualquier toque lo cancela. Opcional (Diablo Immortal).
- **Mapa superpuesto**: tocar el minimapa lo abre translúcido sobre el juego, sin parar de jugar (Path of Exile, Diablo).
- **Poción automática** por debajo de un porcentaje de vida, opcional (Undecember).
- **Rueda rápida**: mantener un botón abre una rueda con frases, emotes y consumibles (Diablo IV).
- **Texto extra grande** y escala del HUD con un máximo de verdad grande (queja repetida en Diablo IV, Last Epoch y Titan Quest móvil).
- **Sensibilidad del apuntado a mano** y poder apuntar también el ataque principal (Diablo Immortal).
- **Ventanas que no tapan en grupo**: inventario y hoja como panel lateral, con el combate a la vista (Path of Exile 2; la pantalla completa es la gran queja de Diablo III en Switch).
- **Ahorro de batería**: tope de 30 fps y brillo de efectos reducido, con aviso de cuánto carga cada ajuste (Diablo Immortal).
- **Pausa al salir de la app** (llamada, bloqueo) y volver donde estabas; en grupo, quedar protegido unos segundos.

### Técnica
- **T280b · Precarga**: sombreadores, partículas, sonidos y hojas de sprites al entrar en la zona, y reutilizar proyectiles y efectos. Solo si el informe del teléfono enseña tirones (en el PC no los hay).
- **Suavizado de la cámara**: probar en la mano si el position_smoothing del jugador se siente como retraso y ofrecerlo en Ajustes.
- Piloto táctil (`tools/play_mobile.tscn`) dentro de `run_checks`, con topes de muertes y de FPS por zona.
- Capturas automáticas de pantallas clave para detectar cambios visuales sin querer.
- Medidor de FPS por pantalla en las pruebas del perfil de celular.

---

## Registro

- 2026-11-08 · — · Creado este roadmap: protocolo, catálogo de habilidades sin hacer y banco de ideas heredados de `docs/roadmap2.md`. Cola vacía, a la espera de lo que elija el usuario.
- 2026-11-10 · T232 · Actualizar desde el juego en Android (UpdatePanel: descarga con barra, permiso de una sola vez con OS.request_permission y aviso de instalación de Android abriendo el APK con OS.shell_open) y panel «Nueva versión» grande en el título; en PC abre la página de la última versión. El permiso va en `permissions/custom_permissions` del preset (Godot 4.7 no lo trae en su lista: la primera exportación salió sin él). Versión 4.5.0 publicada (código 36). Capturas docs/capturas/interfaz/232_*.png; pendiente la prueba en el teléfono (docs/prueba_celular_4.5.md).
- 2026-11-10 · T233 · Aviso de confirmación propio (`UiModal`, una capa encima de todo): tarjeta con el estilo de las ventanas, fondo oscurecido, la opción segura dorada y con el foco y la que destruye en rojo; botones de 56 px con el dedo y 44 en PC; sigue el tamaño de interfaz, respeta la muesca y se encoge hasta caber (`fit_scale`). Esc, Atrás de Android y tocar fuera = la opción segura. Sustituye «Borrar personaje» (con la tarjeta de a quién se borra) y «¿Salir del juego?» en el título y el menú. Modo `-- avisos` de capture_screens: 12 combinaciones (PC y celular, 100/140/160 %), todas caben. Capturas docs/capturas/interfaz/233_*.png.
- 2026-11-10 · T234 · Ventana emergente propia (`UiWindow`, capa por debajo de los avisos): tarjeta con cabecera y ✕ grande, fondo oscurecido, «Cerrar» a la medida del dedo y contenido que se desplaza si no cabe; a la escala de interfaz, bajando hasta el 100 % si hace falta. La heredan logros, récords, controles (sigue reasignando teclas por `window_input`), deuda técnica, archivos, atlas y crafteo, y la usan comparar y construcciones de Habilidades. `GameUI.show_popup` sigue siendo la puerta. Prueba: no queda `AcceptDialog` ni `ConfirmationDialog` en `scripts/`. Modo `-- ventanas` de capture_screens: las siete en PC y celular al 140 %, todas caben y se cierran (docs/capturas/interfaz/234_*.png). Comparar y construcciones no tienen captura; el toque real con el dedo queda para la revisión de la 4.6.
- 2026-11-10 · T235 · Versión 4.6.0 publicada con el visto bueno del usuario: APK (código 37, 78 MB, con `REQUEST_INSTALL_PACKAGES` en el registro de la exportación) y latest.json en la release `v4.6.0`; Windows e instalador rehechos (205 MB, sin subir, como siempre). Lista docs/prueba_celular_4.6.md, con la actualización desde el juego como lo primero a probar. Pendiente de la revisión del usuario en el teléfono 🛑.
- 2026-11-10 · T235b · Versión 4.6.1 (código 38), tras la prueba del usuario en el teléfono. **Arreglo**: el panel de actualización se quedaba en «DAR PERMISO» después de dar el permiso, porque `OS.get_granted_permissions` nunca lista el de instalar; ahora «DAR PERMISO» instala si `OS.request_permission` dice que ya está dado, al volver de los ajustes se abre el instalador solo, y el permiso se recuerda cuando arranca la versión que se mandó instalar (`UpdateCheck.confirm_installed`). La 4.5 y la 4.6 ya instaladas tienen el fallo: hay que pasar a la 4.6.1 por el navegador una última vez. **Pedido por el usuario**: el título ya no sale con cualquier tecla o toque (las de volumen contaban): botones «Continuar», «Entrar», «Opciones» (sonido, tamaño de interfaz y avisos de versión, en una UiWindow) y «Salir»; en la lista de personajes, «◀ Inicio» (y Esc y Atrás) vuelven al título, y de allí se quitó «Salir». Capturas docs/capturas/interfaz/461_*.png. Publicada en la release `v4.6.1` con el visto bueno del usuario (APK de 78 MB y latest.json; Windows e instalador rehechos, 206 MB). Pendiente de su prueba en el teléfono 🛑: el arreglo del permiso solo se verá al actualizar desde la 4.6.1 a la versión siguiente.
- 2026-11-10 · T236 (en curso) · docs/cuentas_propuesta.md: Supabase, Firebase y servidor propio comparados con los límites de sus planes gratuitos (comprobados ese día) y el tamaño real de las partidas (25-39 KB por personaje); recomendación, Supabase con código al correo, con sus dos pegas y su arreglo (pausa tras una semana sin actividad; 2 correos por hora con el envío incluido). Prueba pequeña sin interfaz `tools/prueba_nube.gd` (pedir código, entrar, escribir y leer una fila propia, y comprobar que sin sesión no se ve nada), `tools/nube/prueba.sql` con la regla por fila y `nube.example.cfg` (`nube.cfg` fuera de git). Probados solo los caminos de error: falta el proyecto del usuario 🛑.
- 2026-11-10 · T236 · Decidido por el usuario: **Supabase con correo y contraseña** (el código al correo pide un servicio de correo propio: Supabase no deja editar las plantillas con el envío incluido). Proyecto `Path-Overflow` creado por el usuario, tabla de prueba y regla por fila ejecutadas, «Confirm email» desactivado y `nube.cfg` con la URL y la clave pública (fuera de git). El usuario corrió `tools/prueba_nube.gd`: **PRUEBA OK** (cuenta creada, fila escrita y leída, y sin sesión no se ve ninguna). Pendiente para T241: borrar la tabla y la cuenta de prueba, y que el usuario cambie la clave secreta que pegó en el chat.
- 2026-11-10 · T237 · Paquete de partida. Formato 3 del guardado: personaje, alijo y clasificación llevan `sync` (revisión que sube en cada guardado, fecha, id y nombre del dispositivo; `SaveMeta`, con el id al azar por instalación en settings.cfg → [device]); los del formato 2 se cargan igual y empiezan en la revisión 0 (la copia de antes queda en los `.bak` de siempre). `SavePackage` empaqueta un espacio con el resumen y la huella de cada pieza (la huella no depende del orden ni de enteros leídos como decimales), valida antes de tocar nada (formato o pieza de una versión futura, pieza cambiada, id que se sale de la carpeta), deja siempre una copia en `user://copias/<fecha>/` (se conservan 10), puede traer solo algunas piezas, no borra lo que no viene y sabe restaurar una copia. Prueba `_test_save_package` (ida y vuelta por texto, rechazos, pisar y restaurar). Nota para T243: comparar solo revisiones no detecta todos los cambios en paralelo; hará falta recordar la última revisión sincronizada de cada pieza.
- 2026-11-10 · T238 · Cliente de la nube (`CloudClient`): crear cuenta, entrar, salir y «olvidé mi contraseña» con correo y contraseña; la sesión se guarda cifrada con una clave del dispositivo (nunca la contraseña), se renueva sola antes de caducar y ante un 401, y sin red al renovar no se pierde; listar (resumen y sello, sin datos), subir, bajar y borrar piezas en la tabla `piezas` (`tools/nube/esquema.sql`: regla por fila, tope de 2 MB por pieza y de 64 piezas por cuenta). 15 fallos con nombre y mensaje. Una clave secreta en `nube.cfg` no arranca. `nube.cfg` entra en las exportaciones (include_filter). Servidor de mentira `tests/fake_cloud.gd` y prueba `_test_cloud_client` (cuentas, cifrado de la sesión, renovaciones, cortes, espera agotada, 429, 500, tope, sesión revocada, «cada cuenta ve lo suyo»). **Sin probar contra Supabase de verdad**: falta ejecutar `esquema.sql` en el proyecto (con el visto bueno del usuario) y entrar desde la pantalla de cuenta de T239.
- 2026-11-10 · T239 · Pantalla «Cuenta»: tarjeta arriba a la derecha del menú de personajes («Cuenta · Entrar» o el correo con «en la nube ✓»; sin `nube.cfg` no aparece) y ventana `AccountPanel` (UiWindow) con «Entrar» y «Crear cuenta» (casillas de 52 px, teclado de correo, ver/ocultar la contraseña, mínimo a la vista, Enter pasa de casilla y envía), «Olvidé mi contraseña», mensajes de CloudClient, y con la sesión abierta el correo, el nombre de este dispositivo y «Cerrar sesión». `GameData.cloud()` da el cliente único del juego. UiWindow se aparta del teclado del celular (se queda en lo que sobra de pantalla y lleva a la vista la casilla con el foco). Prueba con el servidor de mentira dentro de `_test_cloud_client`; modo `-- cuenta` de capture_screens (PC y celular al 140 %, con el teclado simulado: la contraseña se ve). Capturas docs/capturas/interfaz/239_*.png. Sin probar contra Supabase de verdad ni con un teclado real de Android.
- 2026-11-11 · T240 · Subir y traer la partida. `CloudSync` compara pieza a pieza (iguales por huella; si no, más nueva aquí, más nueva en la nube, cambiadas las dos, solo aquí o solo en la nube), sube solo lo que cambió y, al traer, baja y comprueba todo antes de escribir nada, con copia de lo pisado y «deshacer»; nunca borra lo que solo está en un lado. Ventana `SyncPanel` «Partida en la nube» (desde Cuenta): dos columnas alineadas, este dispositivo y la nube, con nombre, nivel, clase, zona, tiempo jugado y cuándo y dónde se guardó cada pieza; «GUARDAR EN LA NUBE» y «TRAER DE LA NUBE» confirman con UiModal nombrando lo que se pisaría (en rojo si pisa algo más nuevo o distinto); al traer, la lista de personajes se vuelve a leer. La huella usa 10 cifras significativas en los decimales y el cliente envía los números con toda la precisión. Prueba `_test_cloud_sync` (dos «dispositivos» con la misma cuenta: subir, traer, jugar, volver a subir, conflicto, deshacer, corte a mitad); modo `-- nube` de capture_screens con los seis estados (docs/capturas/interfaz/240_*.png). Sin probar contra Supabase de verdad: falta ejecutar `tools/nube/esquema.sql` en el proyecto.
- 2026-11-11 · — · `tools/nube/esquema.sql` ejecutado en el proyecto `Path-Overflow` con el visto bueno del usuario («Success»). Comprobado desde fuera con la clave pública: la tabla `piezas` existe con todas sus columnas, sin sesión se lee una lista vacía y escribir se rechaza (401). Pendiente la prueba del usuario con su cuenta en el PC antes de seguir con T241.
- 2026-11-11 · — · **Primera prueba contra Supabase de verdad**, hecha por el usuario en el PC con el ejecutable rehecho (`Jugar.bat` abría el de la 4.6.1, sin cuenta): entró con su cuenta desde «Cuenta · Entrar» y guardó sus personajes en la nube con «GUARDAR EN LA NUBE». Falta la vuelta (traer en otro dispositivo), que se prueba con la 5.0 en el celular.
- 2026-11-11 · T241 · Tus datos son tuyos. «Borrar mi cuenta…» en la ventana de cuenta (aviso en rojo con UiModal) llama a la función `borrar_mi_cuenta()` del esquema, que borra solo la cuenta de quien la pide y, en cascada, sus piezas; los guardados locales no se tocan. «Qué se guarda» abre el texto de privacidad dentro del juego (el mismo de `docs/privacidad.md`). `tools/nube/README.md` explica cómo rehacer el proyecto desde cero. `.github/workflows/mantener_nube.yml` hace una consulta mínima lunes y jueves contra la pausa por inactividad. Pruebas con el servidor de mentira (borrar se lleva lo de esa cuenta y no lo de otra; sin red no borra nada) y del contenido del esquema. **Pendiente del usuario**: volver a ejecutar `esquema.sql` en el proyecto (añade `borrar_mi_cuenta`; hasta entonces el botón dará error), crear las variables `NUBE_URL` y `NUBE_CLAVE_PUBLICA` en GitHub y llevar el flujo a la rama principal, borrar la tabla `prueba`, cambiar la clave secreta que pegó en el chat y la contraseña de su cuenta de prueba. Sin comprobar con dos cuentas reales que una no lee lo de la otra (sí sin sesión).
- 2026-11-11 · — · Función `borrar_mi_cuenta()` creada en el proyecto `Path-Overflow` con el visto bueno del usuario («Success»). Comprobado desde fuera: sin sesión se rechaza («permission denied for function», 401) y las piezas siguen sin verse sin cuenta. No se ha probado a borrar una cuenta real desde el juego.
- 2026-11-11 · T242 · Versión 5.0.0 publicada con el visto bueno del usuario: APK (código 39, 78 MB; con `REQUEST_INSTALL_PACKAGES` y `assets/nube.cfg` solo con la clave pública, sin las pruebas dentro) y latest.json en la release `v5.0.0`; Windows e instalador rehechos (207 MB). Lista docs/prueba_celular_5.0.md: actualizar desde el juego (primera prueba real del arreglo de la 4.6.1) y traer al celular lo guardado desde el PC. Pendiente de la revisión del usuario 🛑.
- 2026-11-11 · — · Prueba del usuario de la 4.6.1 → 5.0 en su Samsung: **el arreglo del permiso funciona** (descarga, permiso y el instalador de Android se abre solo), pero One UI corta la instalación con «Aplicaciones desconocidas bloqueadas»: el **Bloqueador automático** de Samsung impide instalar lo que no venga de Play Store o Galaxy Store aunque «Instalar aplic. desconocidas» esté permitido. Ninguna app puede saltárselo ni saber si está encendido. En los Samsung (`UpdatePanel.is_samsung`) el panel explica ahora dónde se apaga (irá en la siguiente versión). La salida de verdad es publicar en una tienda: pasa de «Después de la 6.1» a decisión del usuario.
- 2026-11-11 · T243 · Sincronizar sin pedirlo. `CloudSync.plan` decide con la «base» (la huella de cada pieza la última vez que estuvo igual en los dos lados, `user://sync_base.json`): cambió solo aquí → sube; solo en la nube → se trae con copia; los dos → conflicto, no se toca; borrado aquí → se borra de la nube; borrado allí → se queda aquí sin volver a subir. `AutoSync` (`GameData.auto_sync()`) corre al abrir el juego, al llegar a la lista de personajes, al entrar en la cuenta y al dejar la app en segundo plano; mientras se juega solo sube. Indicador en la tarjeta del menú («Nube ✓», «Sincronizando…», «Sin conexión», «Nube: 1 conflicto», «Nube: 1 por traer»), botón en la pausa (tocar = subir ahora y decir cuándo fue la última vez) y, en Cuenta, el detalle, «Sincronizar sola: sí/no» y «Sincronizar ahora». Si trae algo, la lista de personajes se vuelve a leer. Las pruebas, las capturas y la integración no sincronizan con la cuenta de verdad del equipo (`AutoSync.suspended`). **«Solo con wifi» no se hizo**: Godot no distingue wifi de datos sin un plugin nativo; una pasada mueve decenas de KB. Prueba `_test_auto_sync` (turnos entre dos dispositivos, jugar sin traer, conflicto, borrados, sin red). Sin probar contra Supabase de verdad ni en el celular.
- 2026-11-11 · T244 · Cuando los dos dispositivos cambiaron. En «Partida en la nube», la fila en conflicto tiene «Elegir…», que abre `ConflictPanel` «Dos versiones de X»: dos tarjetas (este dispositivo y la nube) con nivel, clase, zona, tiempo jugado, cuándo y dónde se guardó y el número de guardado, y «QUEDARME CON ESTA» en cada una. `CloudSync.resolve`: si se queda la de aquí, antes baja la de la nube y la guarda como copia (`SavePackage.backup_pieces`) y luego sube; si se queda la de la nube, la de aquí va a la copia de siempre. El alijo se resuelve igual, entero y sin mezclar. `BackupsPanel` «Copias» (desde Cuenta): las últimas 10 con fecha, origen y qué personajes llevan, y «Restaurar» con su aviso (deja otra copia de lo que había). Las copias llevan número de secuencia en el nombre para ordenarse bien aunque sean del mismo segundo. Una ventana abierta desde otra se dibuja por encima. Las capturas ya no cargan la sesión guardada del equipo. Prueba `_test_conflicts` (ninguna elección pierde una versión; sin red no se resuelve ni se pierde nada; restaurar deja el dispositivo como estaba y lo restaurado sube después). Capturas docs/capturas/interfaz/244_*.png.
- 2026-11-11 · T245 · Sin conexión y con mala conexión. No hay cola aparte: lo pendiente es lo que aún es distinto en los dos lados y cada pasada lo recalcula. `AutoSync` reintenta sola cuando se quedó sin red (30 s, 60, 120... hasta 5 min; un temporizador de `GameData` la despierta cada 10 s), y el título y el menú no esperan a la nube para arrancar. Prueba `_test_offline` con `FakeCloud.cut_after`: se corta **cada una** de las peticiones de una subida de tres piezas y de una bajada de tres piezas; en todos los casos los guardados siguen sanos (sin `.tmp`, cargables), una bajada cortada no cambia nada hasta que llega todo, y la pasada siguiente deja los dos dispositivos iguales. También espera agotada y reintentos. Sin probar con una red mala de verdad.
- 2026-11-11 · T246 · Clasificación en línea. `tools/nube/clasificacion.sql`: `perfiles` (nombre público, único sin distinguir mayúsculas), `marcas` (la mejor de cada cuenta por tabla y clase; el servidor rechaza lo imposible —una oleada no dura menos de 2 s, un jefe no cae en menos de 5— y solo acepta mejoras), la vista `clasificacion` con los permisos de quien pregunta y la función `puesto()`. `OnlineLadder`: nombre público con filtro, enviar las marcas de los personajes de este dispositivo (solo las hechas desde esta versión: `Ladder` las marca al registrarlas), leer los mejores de una tabla o de una clase y tu puesto. Récords gana la pestaña «Mundo»: podio de tres, lista hasta 20 con tu fila resaltada, «Tu puesto: n.º N», selector de tabla (oleadas y cada jefe), «Todas las clases / solo la mía» y el nombre público editable; sin cuenta, explica cómo entrar. Prueba `_test_online_ladder` y modo `-- tabla` de capture_screens (docs/capturas/interfaz/246_*.png). **Pendiente**: ejecutar `clasificacion.sql` en el proyecto con el visto bueno del usuario; hasta entonces «Mundo» dará error. Sin probar contra Supabase de verdad.
- 2026-11-11 · T247 (en curso) · docs/coop_propuesta.md: diez puntos con lo que hace hoy el juego, las opciones y una recomendación en cada uno (manda el anfitrión; de 2 a 4; botín propio; la historia del anfitrión sin adelantar a quien va más atrás; +70 % de vida y +25 % de enemigos por jugador extra con el mismo daño; caer y que te levanten; en grupo el mundo no se para; marcas de grupo fuera de la clasificación individual; primero campamento, luego oleadas, luego internet y al final la historia), lo que cuesta de verdad y las ocho decisiones juntas para responder de un tirón. Pendiente de la decisión del usuario 🛑.
- 2026-11-11 · T247 · Decidido por el usuario: **todo lo recomendado** de docs/coop_propuesta.md (las ocho decisiones). Las fases 51 a 57 quedan desbloqueadas tal como están escritas.
- 2026-11-11 · T248 · `tools/nube/clasificacion.sql` ejecutado en el proyecto `Path-Overflow` con el visto bueno del usuario («Success»; comprobado desde fuera: sin sesión no se lee la clasificación ni se escribe una marca; el nombre público se valida en el servidor solo por largo y caracteres de control, las letras las decide el juego). Versión 5.1.0 publicada con su visto bueno: APK (código 40, 78 MB, con el permiso de instalar y `nube.cfg` solo con la clave pública) y latest.json en la release `v5.1.0`; Windows e instalador rehechos. Lista docs/prueba_celular_5.1.md. Todo lo de la fase 50 se probó contra el servidor de mentira: **esta es la primera prueba contra la nube de verdad**, pendiente del usuario 🛑.
- 2026-11-11 · T249 · La sesión de red. `NetSession` (`GameData.net()`): crear partida, unirse, salir y la lista de jugadores, con WebSocket como único transporte y su propio MultiplayerAPI (dos sesiones pueden convivir en un proceso). El invitado se presenta con su versión: si no coincide o la sala está llena (4), el anfitrión se lo dice y lo corta. Si el anfitrión se va, la partida termina para todos con su aviso. Encontrar partidas en la misma wifi: el anfitrión se anuncia cada segundo por la red local y quien busca las ve aparecer y desaparecer en una lista, sin escribir direcciones. Todo lo que llega por la red se sanea (un dato del tipo equivocado tiraba al anfitrión: lo encontró la prueba). `tests/test_net.gd` (anfitrión e invitados en el mismo proceso por 127.0.0.1) entra en `run_checks` como «red». `tools/dos_ventanas.ps1` abre dos juegos en el PC, anfitrión e invitado (`-- red=anfitrion|invitado`), con el estado en el título de la ventana; comprobado con dos procesos sin ventana. **Sin probar entre dos dispositivos de verdad**: que el anuncio por la red local llegue al celular depende del router y de Android, y se verá en la 5.2.
- 2026-11-11 · T250 · Verse en el campamento. `NetPresence` (cuelga de la sesión): cada juego envía unas 10 veces por segundo su zona, posición, hacia dónde mira y qué hace, y su aspecto (apariencia y lo que lleva puesto) solo cuando cambia; lo de los demás se enseña con 0,16 s de retraso interpolando entre muestras, y todo lo que llega se sanea. `PeerAvatars` dibuja a los compañeros dentro de la zona, como los NPC: el alumno con su peinado y su equipo, el anillo del color de su clase y su nombre y nivel encima; solo en los campamentos (`GameData.is_town`), que no tienen enemigos. La red y los compañeros no se paran con la pausa del juego (lo encontró la captura: con un menú abierto no llegaban las posiciones). Cada uno habla con los NPC, compra y usa su alijo en su propio juego. Pruebas en `tests/test_net.gd` (interpolación, verse, cambiar de zona, salir); modo `-- companeros` de capture_screens: el mundo de verdad con dos invitados conectados por 127.0.0.1 (docs/capturas/red/250_*.png). Sin probar entre dos dispositivos.
- 2026-11-11 · T251 · Pantalla «Jugar con alguien» (`PartyPanel`, desde la lista de personajes y desde la pausa): sin partida, «CREAR PARTIDA», las partidas de la red que van apareciendo solas («Partida de Lain · 2 de 4 jugadores», con «Unirse»; llena o de otra versión lo dice y no deja) y una casilla para escribir la dirección del anfitrión si el router no deja pasar los anuncios; dentro, quién está en el grupo (retrato, clase, nivel, anfitrión), la dirección para dictar y «Salir del grupo» o «Cerrar la partida». `PartyHud`: los compañeros a la izquierda de la pantalla de juego, con su retrato, su nivel y dónde están si no es donde tú. Avisos con humor al entrar y salir alguien («Lain se ha unido (merge sin conflictos)») y al cerrar el anfitrión. La ficha de cada jugador se pone al día para todos (`NetSession.set_me`) y al volver al menú los compañeros dejan de verte en el campamento. Pruebas en `tests/test_net.gd`; modo `-- grupo` de capture_screens (docs/capturas/red/251_*.png).
- 2026-11-11 · T252 · Gestos, señales e inspeccionar. La **rueda de gestos** (`EmoteWheel`: tecla G, el botón «Gestos» bajo los compañeros o mantener el dedo sobre tu personaje): ocho frases de oficina («LGTM», «Funciona en mi máquina», «¿Café?», «git blame…», «¡Ship it!», «F», «404: ni idea», «¡Gracias!») que salen en un bocadillo sobre quien las dice, y tres **señales** («Por aquí», «Cuidado», «Botín») que se clavan 7 s en el suelo —donde apunta el ratón o a tus pies con el dedo— y en el minimapa, donde ahora también salen los compañeros. Tope de 4 cada 5 s, aplicado al enviar y al recibir. **Inspeccionar**: tocar a un compañero en el campamento, o «Ver equipo» en la ventana del grupo, pide su equipo y sus placas y los enseña en una ventana (`InspectPanel`) con las mismas fichas del inventario y la comparación con lo tuyo; lo que llega se sanea. Pruebas en `tests/test_net.gd`; modo `-- gestos` de capture_screens (docs/capturas/red/252_*.png). Sin probar entre dos dispositivos.
- 2026-11-11 · T253 · Versión 5.2.0 publicada con el visto bueno del usuario: APK (código 41, 78 MB) y latest.json en la release `v5.2.0` (comprobado desde fuera: latest.json dice 5.2.0); Windows e instalador rehechos. Lista docs/prueba_celular_5.2.md. Todo lo de las fases 51 y 52 se probó con sesiones en el mismo equipo: **esta es la primera prueba entre dos dispositivos de verdad** (que el anuncio por la wifi llegue al celular, el cortafuegos de Windows), pendiente del usuario 🛑. De T252 quedan fuera, anotado en la guía: el sonido y la animación de los gestos.
- 2026-11-11 · T254 · Azar con semilla y sin pausas globales. `Sim` (`scripts/core/sim.gd`): el azar de la simulación (`Sim.randf()`, `randi()`, `pick()`, `shuffle()`, `derive()`), sembrado con la semilla de la sesión, y `Sim.fx` aparte para lo que solo se ve o se oye (no gasta números de la simulación). En `scripts/game/` y `scripts/items/` no queda azar global: 150 llamadas pasadas a `Sim` (enemigos, habilidades, botín, oleadas, eventos, evasión y bloqueo del jugador) o a `Sim.fx` (chispas, fases de animación, temblor, tono de los sonidos); los generadores propios del mundo, del botín, de los grupos de enemigos y de los eventos de zona se siembran desde ahí. La semilla la elige el anfitrión al abrir la partida (`NetSession.session_seed`) y llega a cada invitado con la lista de jugadores; jugando solo es una al azar por sesión. **En grupo el mundo no se para** (`NetSession.shared()`: hay alguien más): los menús se abren encima sin `get_tree().paused` (la pausa lo dice: «En grupo el mundo no se para»), si entra alguien con un menú abierto el mundo se suelta, y el golpe congelado sacude la cámara en vez de frenar `Engine.time_scale`. Jugando solo, o solo en tu partida, todo sigue igual. Pruebas: la misma semilla da la misma zona, los mismos enemigos (nombres, vida, afijos), el mismo golpe y el mismo botín dos veces, y otra semilla da otra cosa; una prueba estática cuenta el azar global que queda en simulación (cero); la semilla viaja al invitado. Demo `-- sin_pausa` de capture_screens con una invitada en el mismo proceso (docs/capturas/red/254_pausa_en_grupo.png). Era ya así y no se tocó: `tests/test_core.gd` avisa al cargar de que `hud.gd` nombra a `GameData`, sin efecto en las pruebas.
- 2026-11-11 · T255 · Los enemigos conocen a todos los jugadores. `EnemyManager.players` (el local primero; `add_player`/`remove_player`) y `World.players` con `add_puppet`: un segundo `Player` títere (`Player.puppet`: sin teclado, ratón, mando ni cámara, sin sus sonidos ni vibración). Cada enemigo elige objetivo con `target_of(i)`: el jugador más cercano que se pueda perseguir, se lo replantea cada 0,8 s (escalonado), solo lo suelta si otro está a menos del 70 % de distancia, y quien le acaba de pegar «está más cerca» durante 5 s (`attacker`, que pone quien lanza el golpe; de momento solo las espinas, el resto llega con T256). El bucle de la IA, los afijos (teletransporte, invocación), los ataques dirigidos y las habilidades de jefe usan ese objetivo; el golpe pesado, el porrazo, el cono, las novas, los charcos, los rayos, las zonas seguras, la canalización y los proyectiles (los perseguidores, al más cercano) alcanzan a **todos** los jugadores que pillen, y la barrida del recolector de basura pasa por todos. El daño reflejado y el empujón salen de quien pegó. Con un solo jugador todo va por el camino de antes (`target_of` devuelve al local sin apuntar nada). Se quedan del jugador local, a propósito: los clics y recados de `Zone` (PNJ, salidas, alijo), el temblor de cámara, el «qué me mató» y los acompañantes, que siguen a su dueño. Pendiente para T256-T257: que las frases de jefe y los avisos del HUD lleguen a cada objetivo. Pruebas en `tests/test_core.gd` (reparto, no cambiar a cada momento, memoria de agresor, áreas y proyectiles a todos, jugador caído, volver a uno); demo `-- titere` de capture_screens en el Bosque de Cables: 20 enemigos, 13 a por mí y 7 a por el títere, los dos reciben golpes y ningún cambio de objetivo en 3,5 s (docs/capturas/red/255_*.png). También: arregladas dos tildes rotas en comentarios de `net_session.gd` que entraron con T254.
- 2026-11-11 · T256 · Cada jugador, sus habilidades. Un `SkillController` por jugador (`World.skills_of(jugador)`; el del local sigue siendo `skills`): el del títere es `remote` —no lee teclado, ratón, mando ni pantalla— y lanza con `cast(índice, objetivo, mantener)`, que es lo que hará el anfitrión con lo que le llegue de cada invitado. Maná, reserva, ritmo, enfriamientos, invocaciones, torretas, auras y estados ya eran de la instancia; lo que se compartía a través del `EnemyManager` ahora lleva dueño: cada controlador firma sus golpes (`_own()` pone `attacker` y sus reglas de golpe antes de pegar; también al reaccionar a un golpe recibido o a una esquiva), los aliados y los campos de aura de todos se suman en vez de pisarse (`set_allies`, `set_aura_fields`, `drop_owner` al irse), los críticos de un compañero no cargan lo mío, y la baja es de quien la hizo (`last_killer`/`killer_of`: quien pegaba o, si murió de un daño en el tiempo, quien le pegó por última vez), así que los efectos «al matar» van a su controlador. **Las auras alcanzan a los compañeros** que estén dentro: llevan sus bonos como un efecto que se renueva mientras siguen dentro y caduca medio segundo después de salir. Con un jugador, el camino es el de antes. Pruebas en `tests/test_core.gd` (invocación y reserva del que invoca, lanzar gasta lo suyo, el golpe llega y deja memoria, críticos, aura compartida que entra y sale, irse). Demo `-- rotacion` de capture_screens: el títere enciende un aura, invoca un golem y dispara; 14 bajas suyas y 0 mías, mi maná, mi reserva y mis enfriamientos intactos, su aura me alcanza y su golem se va con él (docs/capturas/red/256_*.png). Visto en la demo y pendiente para T257: la experiencia, los logros y el botín de las bajas del compañero siguen yendo al jugador local.
- 2026-11-11 · T257 · Lo que es de cada uno. `PartyMember` (`World.members`, el local primero): el personaje, las habilidades, la racha, la visita a la zona y el botín de cada jugador. Una baja es de quien esté a menos de 1400 px y de quien la hizo: **experiencia entera para cada uno** (sin dividir; en grupo se recorta si vas más de 6 niveles por debajo de la zona, un 15 % por nivel con un mínimo del 10 %), sus cargas de poción, su racha y **su botín, tirado con sus propios dados** (tokens, parches, objetos y chips). El del jugador local cae al suelo como siempre; el de los demás no se dibuja aquí: se apunta en `drops` y sale por la señal `loot_granted`, que es lo que T258 enviará a cada invitado. Las muertes son de cada uno (la de un compañero no abre mi pantalla de muerte ni crea némesis; sale en el registro) y el daño se apunta a quien lo hace (`EnemyManager.damage_by`), así que el informe de zona de cada jugador (`member_report`) y el mío en grupo cuentan lo propio. Al cambiar de zona los compañeros llegan conmigo con la visita a cero. `PartyMarkers`: nombre, nivel y barra de vida sobre cada compañero («core dump» si ha caído) y su punto en el minimapa; HUD, cámara y sonido siguen siendo del jugador local. La historia (misiones, tutorial, banderas de zona) es la del anfitrión y cuenta siempre. Jugando solo, el camino es el de antes. Pruebas en `tests/test_core.gd` y, en la integración, una zona nueva «grupo» (`zonas=grupo`): el jugador y dos títeres de otras clases con su piloto; en 40 s, 31 bajas, cada uno con su experiencia (233, 227 y 213), sus objetos y sus tokens, compañeros que caen y se levantan, sin errores (docs/capturas/red/257_companero.png). **No hecho tal como estaba escrito:** no hay una comparación numérica «antes y después de la fase» de la integración de un jugador (el azar de cada pasada es distinto); lo que hay es que la integración de un jugador sigue pasando y que con un jugador el código va por las mismas ramas. Tampoco se limpia una zona entera con los títeres: la prueba dura lo que dure la integración. Pendiente para la fase 54: que el invitado reciba de verdad su botín y su experiencia por la red, las frases de jefe por objetivo y la dificultad por jugador.
- 2026-11-11 · T258 · El combate por la red, primera mitad: lo que viaja. **La tarea se partió en dos al hacerla** (era demasiado para una sesión): esta deja el protocolo y el espejo probados; el invitado dentro del mundo es T258b. `NetCombat` (`GameData.net().combat`): el anfitrión abre el combate de su zona y a cada invitado que asiste le manda la ficha de cada enemigo una vez (fiable, comprimida), diez instantáneas por segundo (posición, vida y estado en 10-11 bytes por enemigo, proyectiles, avisos, charcos, destellos y la vida de los jugadores), y las muertes y las salidas por el canal fiable. `EnemyManager.mirror`: el gestor del invitado no simula (ni IA, ni daño, ni muertes propias; un golpe local solo hace parpadear), va con suavidad hacia donde dice la última instantánea y hace caer a cada enemigo con su muerte de siempre cuando lo dice el anfitrión. Ahorros: lo que no cambió no viaja, lo que está lejos de todos va uno de cada tres envíos, y cada segundo una instantánea completa. Todo lo que entra se sanea; una instantánea rota, cortada o atrasada se descarta. Medido (docs/red_combate.md): 150 enemigos y 30 proyectiles son 2333 bytes la instantánea completa, **19,5 KB/s por invitado con todos moviéndose** y 8,8 con todos quietos; con 150 ms de retraso y un 20 % de instantáneas perdidas el espejo sigue a menos de 45 px de media. Aviso: la sesión va por WebSocket (TCP), así que en la red real las pérdidas son retrasos. Pruebas en `tests/test_net.gd` (anfitrión y espejo unidos por la sesión, en el mismo proceso). No viajan todavía: los avisos de las habilidades de jefe mientras se cargan, ni nada del invitado como jugador (T258b). Sin demo de dos ventanas en esta mitad.
- 2026-11-11 · T258b · El invitado dentro del combate, **en el banco de oleadas** (las historias llegan en T267). `WorldNet` une el mundo con `NetCombat`. Anfitrión: al abrir el banco abre el combate y dice qué zona es, su nivel y su semilla; cada invitado que asiste manda su personaje y se convierte en un títere que está donde dice su posición y lanza lo que él manda; el anfitrión decide el daño y le entrega a cada uno su experiencia y su botín. Invitado: si está libre en un campamento entra solo en la misma arena (misma semilla) con el gestor de enemigos en espejo; se mueve y lanza al instante en su pantalla, su vida es la que dice el anfitrión, y su botín cae en su suelo con su filtro; ve al anfitrión como a un compañero del campamento. Si sale por su cuenta no se le vuelve a meter; si el anfitrión cierra, vuelve a su campamento (al reaparecer, al suyo, no al del anfitrión). La zona de otro no se guarda ni lanza sus sucesos en el invitado. `tools/prueba_dos_juegos.ps1` (nuevo chequeo «dos_juegos» de `run_checks`): dos juegos de verdad sin ventana, anfitrión e invitado con piloto; con 150 ms y un 2 % de pérdida: oleada 3, 29 bajas, 70 habilidades del invitado ejecutadas, 29 premios (+652 exp, 2 objetos, 82 tokens), vida mínima 32 %, 1,2 KB/s. `tools/dos_ventanas.ps1` gana `-MalaRed` y `-Piloto` (docs/capturas/red/258b_*.png, docs/red_combate.md). Encontrado al mirar las capturas y arreglado: el invitado no veía al anfitrión dentro de la arena. Pendiente (anotado en docs/red_combate.md): los efectos e invocaciones de los compañeros (T259), el texto de la oleada y la sala de espera en el invitado (T260), el escudo y el maná del invitado, los avisos de las habilidades de jefe. **Sin probar entre dos dispositivos de verdad** ni jugado a mano: solo con los pilotos.
- 2026-11-11 · T259 · Sentir al compañero. **Partida al hacerla:** los efectos de habilidad y los números de daño de los compañeros pasan a T259b. Hecho: **caer y reanimar** (`PartyMember.tick_down`, `World._update_downed`, manda quien simula): quien cae en grupo queda «en core dump» y no acaba el intento; un compañero vivo que se queda 3 s a menos de 90 px lo levanta con el 40 % de la vida y un momento de respiro (si se aparta, se pierde deprisa); a los 30 s sin ayuda, a su campamento; si cae todo el grupo, se acaba el banco de oleadas. El caído ve en su volcado que pueden reanimarle; el que ayuda ve un anillo que se llena alrededor del caído. Por la red: el invitado cae y se levanta cuando lo dice el anfitrión, y cuenta sus 30 s. **Decisión distinta de lo escrito en T247:** se reanima quedándose al lado, sin botón que mantener (no hay tecla de «usar» y así vale igual con el dedo); si se prefiere un botón, es un cambio pequeño. **Dificultad por jugador** (T247): +70 % de vida a los enemigos que nacen y +25 % de enemigos normales en las oleadas por cada jugador de más, dicho en pantalla al entrar o salir alguien («2 jugadores: +70 % de vida enemiga y +25 % de enemigos»). **A la vista:** vida y maná de cada compañero bajo su retrato (y su reanimación, en ámbar), barra sobre su cabeza también en la pantalla del invitado, y una flecha con su nombre en el borde cuando sale de la pantalla. Las instantáneas llevan ahora el maná y la reanimación de cada jugador. Pruebas: lógica en `tests/test_core.gd`; en la integración «grupo», un títere cae y otro lo levanta; en «dos_juegos», a media prueba el invitado cae y el anfitrión va a levantarlo (levantó 1, el invitado cayó 1 y se vio levantado 1, también con 150 ms y 2 %). Capturas docs/capturas/red/259_*.png. Sin probar entre dos dispositivos ni jugado a mano.
- 2026-11-11 · T259b · Ver pelear al compañero. En la pantalla del invitado cada compañero es ahora un jugador de verdad (un títere con su personaje, como en el anfitrión) y no un dibujo de la presencia: el anfitrión reparte los personajes del grupo (`_party`) al entrar o salir alguien y reenvía cada habilidad lanzada, las suyas y las de los demás invitados (`_cast_seen`); cada juego la lanza en su copia, con sus efectos completos y sus invocaciones (el daño lo sigue decidiendo solo el anfitrión). Las copias están donde dice la presencia y tienen la vida y la reanimación que dice el anfitrión. Los **números de daño de un compañero** salen más pequeños, grises y apilados aparte de los tuyos; en el invitado la autoría se deduce (es tuyo si acabas de pegarle a ese enemigo). El **escudo de energía** del invitado es el que dice el anfitrión. Decidido aquí: las invocaciones del propio invitado se quedan como estaban (las ve en su pantalla; las de verdad pelean en el anfitrión y no se sincronizan después de salir), y el maná lo lleva cada uno. Pruebas: `tests/test_core.gd` (cifras apiladas aparte, cada golpe dice de quién es); «dos_juegos»: el invitado tiene 1 copia del anfitrión y le ve lanzar 81 habilidades en 30 s con 150 ms y 2 %. Capturas docs/capturas/red/259b_*.png (en la del anfitrión se ven las cifras grises del invitado junto a las suyas). No probado con tres o cuatro jugadores de verdad: el reenvío entre invitados solo está probado con uno. Sin jugar a mano ni entre dos dispositivos.
- 2026-11-11 · T260 · Incidente cooperativo. Cuando el anfitrión abre el banco de oleadas con alguien más en la partida, la arena carga en **sala de espera** (`CoopLobby`, arriba al centro): quién está, quién ha dicho «LISTO» y un botón grande para decirlo (o «AÚN NO»); cuando lo están todos, cuenta atrás de 3 s y empiezan las oleadas; el anfitrión puede «Empezar ya». El invitado dice «Listo» por la red y ve la misma sala y, ya en marcha, el texto de la oleada («OLEADAS · 3 · Enemigos: 5 · 1:42»), que el anfitrión reparte dos veces por segundo. Las oleadas escalan con el grupo (T259). Al acabar (caída de todo el grupo, o el anfitrión sale): **informe de equipo** con forma de log de build (`CoopReport`, en la consola del informe de zona y en el registro, igual en todos los juegos): oleadas y tiempo, equipo, quién hizo más daño y qué parte, quién reanimó más, las caídas de cada uno y «la muerte más tonta» del grupo (la del enemigo más flojo, con quién y en qué oleada), y el puesto en la **tabla local de equipos** (`user://ladder_equipos.json`, los diez mejores; se ve en Récords → «Este equipo»). Las marcas en grupo no van a las individuales ni a la clasificación en línea (T247). **Si se cae el anfitrión** (o cierra el banco), el invitado no sale despedido: la arena se queda vacía y suya, con su botín en el suelo, hasta que salga por el portal; si fue una caída, con un informe de lo ganado hasta ahí (la experiencia y lo recogido ya eran suyos). Arreglado de paso: al perderse el anfitrión la sesión no avisaba del cambio de lista (los retratos de los compañeros se habrían quedado en pantalla). Pruebas: `tests/test_core.gd` (informe, muerte más tonta, tabla de equipos, sala); «dos_juegos»: sala de espera vista en los dos, informe de 8 líneas en los dos, y el invitado ve irse al anfitrión; el piloto ablanda a los enemigos para que haya bajas en una prueba corta. Capturas docs/capturas/red/260_*.png. De la tarea no se hizo: nada pendiente que no esté dicho; **no probado**: tres o cuatro jugadores a la vez, ni a mano, ni entre dos dispositivos. Arreglada también una prueba inestable de la integración (un personaje seguía andando hacia el caído durante la comprobación de reanimar).
- 2026-11-11 · T261 · Versión 5.3.0 publicada con el visto bueno del usuario («Publica la versión 5.3 y continua en /loop»): APK (código 42, con el permiso de instalar) y latest.json en la release `v5.3.0` (comprobado desde fuera: latest.json dice 5.3.0); Windows e instalador rehechos. Lista docs/prueba_celular_5.3.md. Toda la fase 54 se probó con dos juegos en el mismo PC y pilotos automáticos: **la prueba del usuario es la primera a mano y la primera entre dos dispositivos** (y sigue pendiente la de la 5.2, de la que depende encontrarse por la wifi) 🛑. El usuario pidió seguir con el loop sin esperar a esa prueba.
- 2026-11-11 · T262 · Propuesta de cómo conectarse por internet (docs/internet_propuesta.md), **pendiente de la decisión del usuario 🛑**. Tres opciones comparadas (repetidor propio por WebSocket, conexión directa con WebRTC, tiempo real de Supabase) con lo que cuesta, lo que añade de retraso, qué pasa si se cae y qué hay que mantener; recomendación: **repetidor propio**, alojado para empezar en Render gratis (se duerme a los 15 min y tarda un minuto en despertar) o en Fly.io por unos 2 USD al mes; precios mirados hoy. Prototipo para probar lo recomendado: `tools/repetidor/servidor.js` (Node, sin dependencias: salas con código, hasta 4, reenvía sin entender nada), `RelayPeer` (un `MultiplayerPeer` que habla con el repetidor) y `NetSession.host_relay`/`join_relay`. **Prueba hecha:** `tools/prueba_dos_juegos.ps1 -Repetidor`, dos juegos de verdad conectados solo a través del repetidor en este PC: el Incidente cooperativo entero (sala, oleada 4, 47 bajas, reanimar, informe, caída del anfitrión), igual que en directo. **Prueba no hecha:** la que pide la tarea (PC por cable y celular por datos a través de un repetidor en internet): necesita el alojamiento, que crea el usuario. La tarea se queda `[~]` hasta su decisión.
- 2026-11-11 · T262 · Decidido por el usuario: **repetidor propio alojado en Render** («Sería en render, ya tengo cuenta»). Con su permiso: subida a GitHub la rama `repetidor` (solo `servidor.js`, `package.json` y `README.md`, sacada con `git subtree split`; la rama del juego no se subió) y, a petición suya («Hazlo tú»), creado en su cuenta de Render el servicio web **`path-overflow-repetidor`** (Node, rama `repetidor`, `npm install` / `npm start`, región Ohio, plan gratis de 0 USD al mes): `https://path-overflow-repetidor.onrender.com` (en el juego, `wss://path-overflow-repetidor.onrender.com`; no es un secreto). Probado a través de él: `tools/prueba_dos_juegos.ps1 -RepetidorUrl wss://path-overflow-repetidor.onrender.com`, dos juegos de este PC conectados **por internet**: el Incidente entero (oleada 4, 56 bajas, 50 habilidades del invitado ejecutadas, 56 premios, reanimar, informe, caída del anfitrión). **Sin hacer de lo que pedía la tarea:** la prueba con el PC por cable y el celular por datos móviles: en el celular no se puede elegir el repetidor hasta que exista la pantalla del código de sala (T263), así que esa prueba pasa a T263/T265. El retraso que añade el repetidor no está medido (lo medirá el indicador de calidad de T263). Ojo: Render vuelve a desplegar (y corta las partidas en curso) cada vez que cambie la rama `repetidor`.
- 2026-11-11 · T263 · Código de sala. En «Jugar con alguien», una sección **«Por internet»**: «CREAR CON CÓDIGO» abre la partida en el repetidor con un código corto (`RoomCode`: palabra de programador y dos cifras, «KERNEL-42»; si ya está cogido, prueba otro) y lo enseña grande con «Copiar» (copia un mensaje listo para pegar); «Unirse» lo pide en una casilla grande y lo entiende como se dicte («kernel 42», «Kernel42»). Antes de conectar despierta al repetidor («Despertando el servidor…»). Hace falta haber entrado con la cuenta (lo explica si no): el juego se presenta al repetidor con su sesión (`CloudClient.fresh_token`) y el repetidor, con `NUBE_URL` y `NUBE_CLAVE_PUBLICA` puestas, la comprueba con el servicio de cuentas, no la guarda, y rechaza a quien no la tenga, a la misma cuenta dos veces en una sala y a quien intente mandar datos sin presentarse; sin esas variables entra cualquiera (para probar en un equipo). **Calidad de conexión:** cada invitado mide su ida y vuelta hasta el anfitrión cada 2 s y todos la ven (punto verde, ámbar o rojo con los ms junto a cada jugador, en la ventana y bajo su retrato); si va mal 6 s seguidos, un aviso claro. La dirección del repetidor va en `application/config/relay_url`. `tools/repetidor/prueba.js` (nuevo chequeo «repetidor» de `run_checks`, si hay Node): quién entra y quién no y a quién llega cada mensaje, con un servicio de cuentas de mentira. Capturas docs/capturas/red/263_*.png. A petición del usuario, creado en su cuenta de **UptimeRobot** un monitor que pide la página del repetidor cada 5 min para que Render no lo duerma (ojo: gasta casi todas las 750 h gratis al mes de su espacio de Render). **No hecho:** el botón de compartir por el sistema del celular (Godot no lo trae sin una extensión nativa: queda «Copiar»). **Pendiente del visto bueno del usuario:** subir a la rama `repetidor` la versión que pide cuenta y poner las dos variables en Render; hasta entonces el repetidor desplegado deja entrar a cualquiera con un código. **Sin probar:** con una cuenta de verdad contra el repetidor desplegado, y el PC por cable con el celular por datos (necesita un APK nuevo: T265).
- 2026-11-11 · T263 · Con el visto bueno del usuario («Has las dos»): subida a la rama `repetidor` la versión que pide cuenta y puestas en Render `NUBE_URL` y `NUBE_CLAVE_PUBLICA` (la clave pública la pegó él). Comprobado desde fuera: la página dice «Solo con cuenta.» y quien llega sin sesión o con una inventada recibe el rechazo «cuenta». Consecuencia: `prueba_dos_juegos.ps1 -RepetidorUrl` contra el desplegado ya no entra (no inicia sesión); la prueba automática sigue con `-Repetidor` (local). **Sin probar:** que entra una cuenta de verdad.
- 2026-11-11 · T264 · Amigos. Cada cuenta tiene un **código de amigo** (8 letras y cifras sin las que se confunden, «K7QM-2XRT»; se puede cambiar por otro); con que uno escriba el del otro, los dos se ven. Ventana **«Amigos»** (botón en «Jugar con alguien», con cuántos hay conectados): mi código con «Copiar», añadir, y la lista con quién está jugando y en qué («Incidente, oleada 12», la zona, «desconectado»), **«Unirse»** a su partida por internet con un toque (si va en la misma versión) e **«Invitar»** (si no tengo partida, la crea y manda la invitación); «⋯» para quitar o bloquear, y la lista de bloqueados para desbloquear. Al invitado le sale un **aviso** arriba, en la partida o en la lista de personajes, con «Unirse» y «Ahora no». Por dentro: `Friends` (un latido cada 30 s apunta qué hago y trae lo de mis amigos; desconectado a los 90 s sin latido; invitaciones que caducan a los 3 min), `FriendsPanel`, `FriendInvite`, `World.activity_text` y `tools/nube/amigos.sql` (cuatro tablas cerradas a todo acceso directo y seis funciones que solo enseñan a cada cuenta lo de sus amigos: quien no lo es no ve si estás conectado; el bloqueado no puede volver a añadirte ni invitarte y no nota la diferencia con un código que no existe). `docs/privacidad.md` y «Qué se guarda» del juego dicen lo nuevo que se apunta. Pruebas con el servidor de mentira (`_test_friends`) y capturas docs/capturas/red/264_*.png. **Decisión mía, a revisar:** tener el código de alguien basta para ser su amigo (sin solicitud que aceptar); a cambio, el código se cambia y se puede quitar o bloquear. **Pendiente del visto bueno del usuario:** ejecutar `amigos.sql` en su proyecto de Supabase; hasta entonces la ventana dice «todavía no están activados» y lo demás funciona igual. **Sin probar:** contra el Supabase de verdad (el SQL no se ha ejecutado nunca: puede traer un error que el servidor de mentira no ve) y entre dos dispositivos.
- 2026-11-11 · T264 · Con el visto bueno del usuario («Sí, ejecútalo»): `tools/nube/amigos.sql` ejecutado en el SQL Editor de su proyecto de Supabase («Success. No rows returned»; el texto pegado era idéntico al archivo, comprobado por su huella). Prueba contra la nube de verdad, `tools/prueba_amigos.gd` (nueva; no crea cuentas ni pide contraseñas): sin sesión no se leen las cuatro tablas ni se pueden llamar las funciones (401); con la sesión guardada en este PC las tablas tampoco se leen directamente, el código de amigo sale válido y es el mismo al pedirlo otra vez, el latido devuelve la lista, y añadir el código propio, uno que no existe o invitar a quien no es amigo se rechazan como deben. Efecto: la cuenta del usuario ya tiene su código de amigo. **Sin probar todavía:** lo que necesita dos cuentas (hacerse amigos, verse conectados, invitar, quitar y bloquear) contra la nube de verdad: solo con el servidor de mentira. Queda para la prueba de la 5.4 con dos dispositivos.
- 2026-11-11 · T265 · Versión 5.4.0 publicada con el visto bueno del usuario («Sí, publícala»): APK (código 43, misma clave; lleva `REQUEST_INSTALL_PACKAGES`) y `latest.json` en la release `v5.4.0` de WalBernal/PathOverflow (comprobado que `latest.json` ya dice 5.4.0), y Windows rehecho (`build/PathOverflow.exe` y el instalador). Guía: `docs/prueba_celular_5.4.md`. **🛑 Pendiente del usuario:** la prueba con alguien en otra casa (o el celular por datos móviles), con dos cuentas. Es la primera vez que alguien entra al repetidor con una cuenta de verdad y que dos cuentas reales se hacen amigas: nada de eso está probado.
- 2026-11-11 · T264b · A petición del usuario («varias formas de agregar amigos… algo para aceptar o rechazar»): **solicitudes de amistad**. En «Amigos», una sola casilla admite el código de amigo o el **nombre del personaje** del otro (el último con el que jugó con la cuenta abierta, o su nombre público; sin distinguir mayúsculas) y «Pedir amistad» manda una solicitud; al otro le sale el aviso «… quiere ser tu amigo» (Aceptar / Ahora no), el botón «AMIGOS · 1 solicitud» y, en la ventana, «Quieren ser tus amigos» con **Aceptar, Rechazar y Bloquear**; las enviadas se ven abajo con «Retirar». Si los dos se la piden, quedan amigos. Al rechazado no se le avisa; al bloqueado se le dice «enviada» y no se manda nada; si hay dos cuentas con ese nombre de personaje, pide el código. Tope de 30 solicitudes sin contestar. En `amigos.sql`: tabla `solicitudes`, `amigo_agregar` ahora pide en vez de añadir, `amigo_agregar_nombre`, `amigo_responder`, y dos funciones internas que nadie puede llamar desde fuera. Pruebas con el servidor de mentira y capturas 264_* rehechas (más 264_solicitud_*). **Ojo:** la 5.4.0 publicada no sabe de solicitudes: en cuanto el SQL nuevo esté en la nube, en la 5.4.0 «Añadir» manda la solicitud pero dice «error» y no hay dónde aceptarla; hace falta publicar la 5.4.1 a la vez. **Pendiente del visto bueno del usuario:** ejecutar el SQL nuevo y publicar la 5.4.1. **Sin probar:** contra la nube de verdad.
- 2026-11-11 · T264b · Con el visto bueno del usuario («Sí, las dos»): el `amigos.sql` nuevo ejecutado en su Supabase («Success. No rows returned», texto idéntico al archivo por su huella) y **versión 5.4.1 publicada** (APK código 44 con `REQUEST_INSTALL_PACKAGES`, `latest.json` comprobado, Windows rehecho). `tools/prueba_amigos.gd` contra la nube de verdad, todo en OK: sin sesión no se toca ninguna de las cinco tablas ni ninguna función; con sesión las tablas tampoco se leen y las dos funciones internas dan «permission denied»; pedirse amistad a uno mismo, con un código o un nombre que no existen, o aceptar una solicitud que no existe se rechazan como deben, y nada de eso deja solicitudes. La 5.4.0 queda sin amigos útiles (no sabe de solicitudes). **Sin probar:** lo que necesita dos cuentas reales (pedir, aceptar, rechazar, verse, invitar, bloquear): queda para la prueba de `docs/prueba_celular_5.4.md`.
- 2026-11-11 · T266 · Zonas de la historia en grupo (1 de 3). El anfitrión abre combate en cualquier zona generada de la historia (campamentos y arenas de jefe, no) y dice qué zona es, por dónde entró, su semilla y su mecánica: todos ven la misma. **«¿Vamos?»** (`GroupPrompt`): al invitado que está en un campamento o en la zona que el anfitrión acaba de dejar le sale «Lain va a Sótano de Legacy. ¿Vamos?» con «Vamos» y «Me quedo» (25 s); manda el anfitrión, por salida o por waypoint, y cada uno decide. Si el anfitrión vuelve a un campamento, el grupo va con él; si entra donde no se puede ir en grupo o se cae, cada invitado vuelve a su campamento con lo ganado. De invitado **no avanza nada tuyo** (ni dónde te quedaste, ni zonas visitadas, ni waypoints, ni misiones, ni escenas: eso es T267), las salidas no te llevan a ningún sitio y **tu mapa explorado** de cada zona se conserva si volvéis. **Sucesos y mecánicas en sesión**: se simulan en el anfitrión contando al jugador en pie más cercano (cualquiera dispara una emboscada, desactiva una bomba o acompaña al proceso) y cada invitado los ve en modo espejo (`ZoneEvents.mirror`, `NetCombat._zone_state`, solo cuando cambian); un invitado puede usar la caché, la consola del deploy, las bombas, el ticket y la escolta (`_use_event`). Quien llega tarde entra a la zona en curso; quien se va solo quita su títere. Pruebas: red (estado de zona saneado, usar un suceso, pasar de una zona a otra sin cierre en medio), lógica (`GroupPrompt`) y **dos juegos de verdad** (`prueba_dos_juegos.ps1 -Historia`, nuevo chequeo «dos_historia» de `run_checks`): el invitado sigue al anfitrión por dos zonas, pelea, cobra y vuelve con él. Captura docs/capturas/red/266_vamos_*.png; detalle en `docs/red_combate.md`. **No hecho (apuntado allí):** los bonos de santuario y de caché caliente son solo del anfitrión, cofres y objetos de misión son de cada juego, la prueba de estrés la pelea solo el anfitrión, y no se puede volver a pedir entrar en una zona que se rechazó. **Sin probar:** a mano, con tres o cuatro jugadores, y cada mecánica una por una con un invitado (la prueba automática vio las que salieron: 2 sucesos).
- 2026-11-11 · T267 · Misiones, escenas y niveles en grupo (2 de 3). **Misiones**: el anfitrión dice por dónde iba su historia al entrar en la zona; el invitado que ya estuvo allí o lleva esa misión en el mismo paso o más adelante va «a su par», y entonces las bajas del grupo cuentan para su paso de eliminar, llegar a la zona cuenta, y cada bandera nueva de la historia del anfitrión (objeto de misión, jefe caído, lo que deja una escena) le vale solo si su paso pide justo eso (`QuestLog.main_progress`, `reached`, `share_flag`; `NetCombat._story`). Quien no, va «por delante de su historia» y no se le adelanta nada (ni misiones, ni zonas, ni waypoints, ni escenas). Hablar con NPC y entregar, cada uno en su campamento. **Escenas**: la del anfitrión la ve a la vez quien va a su par (a los demás se les avisa sin enseñársela); acaba para todos cuando acaba la suya; **saltar es un voto** («Saltar escena · 1 de 2») y se salta cuando votan el anfitrión y todos los que la ven (`CutscenePlayer.skip_gate`). **Niveles**: aviso al juntarse con 8 niveles o más de diferencia y al entrar en una zona por encima de tu nivel; y quien lleva 20 s sin pegar ni lanzar recibe la cuarta parte de la experiencia de las bajas ajenas (`PartyMember.effort`). Corregido de paso un fallo que destapó la prueba: el invitado que iba justo detrás del anfitrión quedaba como «por delante» porque la misión de él avanza al entrar (ahora se compara con el paso de antes de entrar). Pruebas: lógica (`_test_group_story`), red (mensajes de historia y escena saneados) y dos juegos de verdad (escena vista por los dos, el voto del anfitrión solo no la salta, 13 bajas de misión compartidas). Detalle en `docs/red_combate.md`. **No hecho:** las escenas de los campamentos siguen siendo de cada juego; las líneas de una escena no van sincronizadas una a una; quien llega tarde no recibe las banderas anteriores. **Sin probar:** a mano; una misión entera de principio a fin con dos personajes; «ir por delante» con dos juegos de verdad (solo en las pruebas de lógica).
- 2026-11-12 · T268 · Jefes para un grupo (3 de 3). Las arenas de jefe admiten al grupo («¿Vamos?» como en las demás zonas). **Vida**: +70 % por jugador; el jefe que aún no ha recibido un golpe se ajusta cuando entra o sale alguien. **Barra, fases, frases y entrada para todos**: la barra con sus fases y su escudo y el aviso de cada habilidad que carga viajan con el estado de la zona; cada fase (con su música) y cada frase (voz y subtítulo) llegan a la vez; la entrada de jefe la ven todos cuando la ve el primero. **Dos ataques solo para grupos** (`BossGroup`), que se turnan cada 16/14/12 s según sean 2/3/4, con 2,8 s de aviso y un anillo sobre cada jugador marcado: «Fork bomb» (repartirse: cada marca quita el 30 % a los demás que tenga dentro) y «Carga compartida» (juntarse: un 90 % sobre uno, repartido entre los que estén a su lado). **Si cae todo el grupo, la arena se reinicia para todos** (en pie en la entrada, jefe entero en su primera fase); reanimar funciona como siempre. **Botín de jefe propio** de cada uno (sus cinco objetos, con sus dados) y epílogo a la vez para quien va por esa historia (T267). Pruebas: lógica (`_test_boss_group`), red (mensajes del jefe y su barra, saneados) y dos juegos de verdad (`prueba_dos_juegos.ps1 -Jefe`, nuevo chequeo «dos_jefe»): vida ×1,7, barra vista, ataque de grupo con dos anillos, un reinicio de arena para los dos y 6 objetos para el invitado. **Corto respecto a lo pedido:** «patrones por número de jugadores» se quedó en la vida y en esos dos ataques, iguales para los jefes de los cuatro actos; los patrones propios de cada jefe no cambian. **Sin probar:** a mano; los jefes de los actos II a IV (la prueba automática usa el del acto en que está el personaje de prueba, el I); si los dos ataques son justos o demasiado duros con personajes de verdad; con tres o cuatro jugadores. En la prueba al jefe lo remata el piloto, no los golpes.
- 2026-11-12 · T269 · Versión 6.0.0 publicada con el visto bueno del usuario («Si, publícala y continua en /loop»): APK (código 45, misma clave; lleva `REQUEST_INSTALL_PACKAGES`) y `latest.json` en la release `v6.0.0` de WalBernal/PathOverflow (comprobado desde fuera que `latest.json` dice 6.0.0), y Windows rehecho (`build/PathOverflow.exe` y el instalador). Guía: `docs/prueba_celular_6.0.md`. **🛑 Pendiente del usuario:** un acto entero con otra persona, de principio a jefe. Toda la fase 56 se probó solo con dos juegos en este PC y pilotos automáticos: nadie la ha jugado a mano, los jefes de los actos II a IV no se han probado en grupo, ni con tres o cuatro jugadores; y sigue pendiente la prueba de la 5.4 (repetidor con cuenta de verdad y amigos con dos cuentas), de la que depende juntarse por internet. El usuario pidió seguir con el loop sin esperar a esa prueba.
- 2026-11-12 · T270 · Comercio entre jugadores. **Intercambio** en el campamento: «Jugar con alguien» → «Intercambiar» junto al compañero (los dos en el mismo campamento); al otro le sale «… quiere intercambiar objetos contigo» y, si acepta, se abre la ventana (`TradePanel`): «Tú ofreces» y «… ofrece» (hasta 8 objetos cada uno), mi bolsa al lado para tocar qué doy, el detalle del objeto tocado (con la comparación) y «Aceptar». Cada cambio quita los dos «Aceptar»; si alguien ya había aceptado, cuenta atrás de 3 s antes de poder aceptar otra vez. Ni objetos clave ni con candado. El trato lo lleva el anfitrión (`NetTrade`, `TradeDeal`), también entre dos invitados: con los dos «Aceptar» pregunta a los dos juegos si siguen teniendo lo ofrecido y les cabe lo que llega, y solo entonces manda el cambio, una vez (el trato se borra antes de mandarlo; un cambio repetido se ignora). Se cierra si uno se va del campamento o de la partida. **Tirar para un compañero**: en el inventario, con compañeros en mi zona, «Al tirar: [Al suelo] [Para Lain]»; lo tirado cae en el suelo de Lain, a mis pies, también en combate; si Lain ya no está, vuelve a mi bolsa. Pruebas: lógica (`_test_trade`), red con tres jugadores (anfitrión–invitado, invitado–invitado, cambio a última hora, objeto que ya no está, decir que no, irse, regalos) y dos juegos de verdad (`prueba_dos_juegos.ps1 -Comercio`, nuevo chequeo «dos_comercio»): un intercambio hecho una vez en cada juego y un regalo en cada sentido. Capturas docs/capturas/red/270_*.png; detalle en `docs/red_combate.md`. De paso, la prueba de integración ya no falla si el jugador de prueba sale de la zona a media prueba de grupo (falló una vez; no tenía que ver con el comercio). **Límite, dicho claro:** «el anfitrión valida que el objeto existe» se queda en que es un objeto de verdad que se puede dar: los inventarios viven en el dispositivo de cada uno y el anfitrión no puede ver si el otro lo tenía (un juego modificado puede ofrecer lo que no tiene); y si a uno se le cae la red justo entre el «lo tengo» y el cambio, puede hacerse en un juego y no en el otro. **No hecho:** tokens y materiales no se intercambian, solo objetos de la bolsa. **Sin probar:** a mano (ni la ventana con el dedo, ni la fila «Al tirar»), entre dos dispositivos, y el regalo en pleno combate (la prueba automática lo hace en el campamento).
- 2026-11-12 · T271 · Hablar sin teclado. **Frases rápidas**: la rueda tiene ahora dos páginas, gestos y frases, con un botón en el centro para cambiar («Ver frases» / «Ver gestos»); se abre en las frases con la tecla V, con el botón «Frases» del grupo o manteniendo el dedo sobre tu personaje. Ocho frases (`Chat.PHRASES`): «¡Voy!», «¡Espera!», «Necesito refrescos.», «¡Buen commit!», «¡Necesito un hotfix!», «¡Rollback, atrás!», «Listo para el deploy.» y «Culpa mía, lo arreglo.». Salen en un bocadillo sobre quien la dice y en el registro («Lain: ¡Voy!»), **con la voz de su personaje**: las 16 tomas (ocho frases, voz masculina y femenina) se generaron hoy en local con las mismas voces del egresado y la egresada (`tools/voces/lineas_frases.json` → `audio/voces/frase_*.ogg`). De paso, los bocadillos (también los de los gestos) se ven ya **en combate**, sobre el títere del compañero; antes solo en los campamentos. **Chat de texto** (solo con teclado): Enter abre una casilla abajo a la izquierda, Enter manda, Esc cancela; 120 caracteres, sale en el registro y en un bocadillo recortado. **Filtro** (`Chat.clean`): una línea, sin caracteres de control ni invisibles, y tapa una lista corta de palabrotas en español e inglés aunque vengan con acentos, números o letras repetidas; se aplica al mandar y otra vez al recibir. Tope de 5 mensajes cada 10 s. **Silenciar**: en «Jugar con alguien», junto a cada compañero; de un silenciado no llegan gestos, señales, frases ni chat, y se recuerda por nombre entre partidas. **Apagarlo del todo**: Pausa → Diálogos → «Chat de texto del grupo: no» (ni ves ni escribes; las frases rápidas siguen). Pruebas: lógica (`_test_chat`: frases y tomas, filtro con lo que tapa y lo que no, tope, silenciar) y red (frase, chat limpio al mandar y al recibir, bocadillos, tope, silenciado). Capturas docs/capturas/red/271_*.png. **Sin verificar: nadie ha escuchado las 16 tomas** (yo no puedo oírlas; solo sé que duran entre 0,5 y 2 s; una salió de 4,4 s y la regeneré): hay que oírlas y rehacer las que suenen mal. **Límites:** el filtro es una lista corta y se esquiva con poco esfuerzo (es un chat entre conocidos, no moderación); silenciar es por nombre de personaje (si se lo cambia, vuelve a oírse); el chat no sale en el celular (allí, frases). **Sin probar:** a mano, y escribir en el chat con el juego en marcha (que ninguna tecla del juego se cuele mientras se escribe).
- 2026-11-12 · T272 · Reconectar. **Invitado**: si se corta la conexión (o el anfitrión lleva 10 s sin contestar: la wifi que se va sin avisar), la sesión ya no se da por perdida: pasa a «reconectando» y vuelve a llamar a la misma partida cada 3 s durante un minuto (`NetSession.RECONNECTING`, `link_lost`, `link_restored`). Mientras tanto **el invitado se queda donde está** (su zona, su botín en el suelo, su experiencia, que ya eran suyos y se guardan al momento) con el aviso «Conexión perdida. Reconectando… 42 s»; al volver, si el anfitrión sigue en ese combate, se reengancha sin moverse («De vuelta en la partida, donde estabas»); si el anfitrión ya está en otra zona, lo de siempre («¿Vamos?» o a su campamento). Pasado el minuto, como antes: a su campamento con lo ganado. El anfitrión quita de la lista a un invitado que lleva 15 s sin dar señales (si era solo un corte, vuelve a entrar solo). Por internet se presenta otra vez al repetidor con la sesión de la cuenta. **Si se cae el anfitrión**: a uno de los que quedan (el mismo para todos) le sale «Se perdió a …. ¿Sigues tú como anfitrión? El grupo se reúne en tu campamento.» («Seguir yo» / «Esperar»), en cuanto el repetidor dice que la sala ya no existe o, si no se sabe, a los 15 s; si acepta, vuelve a su campamento con lo ganado y reabre la partida (por internet, con el mismo código; en la wifi, los demás lo encuentran por su anuncio), y los demás, que seguían llamando, entran con él y se reúnen en el campamento. Desde ahí sigue la historia del nuevo anfitrión por waypoint. Un anfitrión que **cierra a propósito** se despide (`_bye`): nadie se queda un minuto intentando volver. «Jugar con alguien» enseña «Reconectando…» con «Dejar de intentarlo». **Repetidor** (`tools/repetidor/servidor.js`): los juegos mandan una señal de vida cada 3 s; una cuenta que vuelve sustituye a su conexión anterior si lleva 8 s callada (antes se la rechazaba como «repetida» hasta un minuto), y si quien se quedó colgado es el anfitrión, otro puede reabrir la sala con el mismo código (solo si ese anfitrión mandaba señales de vida: uno de una versión anterior no pierde su sala por estar callado). Pruebas: repetidor (`prueba.js`), red (corte y vuelta a la misma partida, invitado callado, anfitrión callado, anfitrión caído con relevo y el otro entrando con él, cierre a propósito, minuto agotado) y dos juegos de verdad (`prueba_dos_juegos.ps1 -Reconectar`, nuevo chequeo «dos_reconectar»): el invitado vuelve a su zona en 0,6 s, le siguen llegando el combate y los premios, y al caerse el anfitrión de verdad lo releva y acaba de anfitrión en su campamento. Detalle en `docs/red_combate.md`. **Pendiente del visto bueno del usuario:** subir el repetidor nuevo a la rama `repetidor` (Render lo despliega y corta las partidas en curso). Hasta entonces, por internet: volver tras un corte funciona si el repetidor ya notó la desconexión, pero si la conexión vieja se quedó colgada (lo típico al pasar de wifi a datos) rechaza la vuelta como «repetida» hasta que la descarta, que puede pasar del minuto; y el relevo del anfitrión solo funciona si su caída cerró la sala. **Corto respecto a lo pedido:** «seguir desde el último waypoint» es volver al campamento del nuevo anfitrión y seguir su historia, no retomar la zona donde estaba el grupo; lo que el anfitrión reparte mientras estás cortado (experiencia y botín de esas bajas) no llega; el relevo se ofrece a uno solo: si dice que no o también se cayó, la partida termina al minuto. **Sin probar:** a mano; el paso de wifi a datos en un celular de verdad (aquí el corte es simulado); por internet con cuentas reales y el repetidor nuevo; el relevo en la wifi entre dispositivos distintos (encontrar al nuevo anfitrión por su anuncio solo está probado en un equipo, donde no hace falta); con tres o cuatro jugadores de verdad.
- 2026-11-12 · T273 · Con el visto bueno del usuario («Sí, las dos. Luego continuas en /loop»): **repetidor nuevo subido** a la rama `repetidor` (`8bcd8a1..5662788`, avance directo, sacado con `git subtree split`; la rama del juego no se subió) y desplegado solo por Render («Deploy live for 5662788» en su panel; su página responde «Solo con cuenta.»); y **versión 6.1.0 publicada**: APK (código 46, misma clave; lleva `REQUEST_INSTALL_PACKAGES`) y `latest.json` en la release `v6.1.0` de WalBernal/PathOverflow (comprobado desde fuera que `latest.json` dice 6.1.0), y Windows rehecho (`build/PathOverflow.exe` y el instalador). Guía: `docs/prueba_celular_6.1.md`. **🛑 Pendiente del usuario:** la prueba de la 6.1 (y siguen las de la 5.4 y la 6.0). Toda la fase 57 se probó solo con juegos en este PC y pilotos automáticos: nada a mano, nada entre dos dispositivos, el corte de conexión es simulado, nadie ha reconectado por internet con una cuenta de verdad y nadie ha escuchado las 16 tomas de voz de las frases. Con esto la cola del Roadmap 5 queda vacía.
- 2026-11-10 · — · Llenada la cola a petición del usuario: fases 48-57 (T233-T273), de las ventanas con el estilo del juego (4.6) a las cuentas con partida en la nube (5.0-5.1) y el cooperativo en línea (5.2-6.1). Tres decisiones del usuario marcadas 🛑: servicio de cuentas (T236), diseño del cooperativo (T247) y conexión por internet (T262).
- 2026-11-12 · — · A petición del usuario: fase 58 en la cola (T274-T276, mapas generados más anchos y más grandes cuando juegan dos o más; el generador hoy no sabe cuántos juegan) y 17 ideas nuevas en el banco («En grupo» y «Para llegar a más gente»), sin cola hasta que el usuario elija.
- 2026-11-12 · T274 · Mapas más anchos y más grandes, también con un jugador. `ZoneLayout.generate(def, semilla, jugadores)`: pasillos entre salas de 4 celdas (5 con 3-4 jugadores; antes 2), salas de 8-16 × 7-12, pasillo de 5 entre puntos clave pintado a lo largo de todo el camino (antes 3 y solo donde cavaba) sin comerse la cresta del rodeo, paso del rodeo de 8, racks con calles de 6-8 y más claros, plaza con menos islas, y una pasada final (`_widen`) que ensancha lo estrecho y tapia lo que aun así no quepa en un cuadrado de 4 celdas; la zona crece un 15 % de lado con 1-2 jugadores, 22 % con 3 y 30 % con 4. El tamaño del grupo se fija al crear la zona, se guarda con su instancia y viaja con la semilla (`players` en la apertura del combate, acotado): el invitado y quien llega tarde generan el mismo mapa. `jugadores = 0` conserva el generador de antes, solo para comparar. Prueba `_test_zone_width`: 200 disposiciones por plantilla con 1-4 jugadores sin ningún paso de menos de 4 celdas y todo conectado; el de antes sí los tenía. Las instancias de zona solo viven en memoria y el mapa explorado de las zonas generadas no se guarda en el personaje, así que no hay zonas guardadas que regenerar. Capturas antes / 1 jugador / 4 jugadores: docs/capturas/estetica/274_*.png. **Sin jugar a mano**; la densidad de enemigos y los obstáculos en el mapa más grande son de T275.
- 2026-11-12 · T275 · Lo que va dentro del mapa ancho. Medido: el mapa nuevo tiene un 71 % más de suelo que el de antes con 1-2 jugadores y un 120 % más con 4. `ZoneLayout.content_scale()` (por plantilla y por tamaño del grupo) multiplica manadas, obstáculos y accidentes (`Zone.scaled_count`): en 39 zonas, 489 manadas antes → 914 con 1 jugador (×1,10 por celda) → 1134 con 4 (×1,08). **Consecuencia: una zona trae casi el doble de enemigos que antes, también en solitario** (más experiencia y botín por zona, y dura más); si es demasiado, es una sola tabla. Los obstáculos que no dejan pasar a un cuerpo de 45 px de radio hasta todos los puntos clave se quitan (`_ensure_reachable` con `WIDE_BODY`). Paseo de la entrada a la salida: ×1,10 con 1-2 jugadores y ×1,25 con 4 (topes 1,20 y 1,40). Prueba `_test_wide_content`; cajas y salas temáticas caen en suelo con 1 y con 4. La zona más lenta de montar tarda 174 ms en PC. Pasados a T275b: que los enemigos rodeen (hoy no se apartan entre sí), capturas de cámara y mapas con la zona mayor, y FPS dentro de la zona en el perfil de celular (no hay con qué medirlos todavía). Sin jugar a mano.
- 2026-11-12 · T275b · Pelear en lo ancho. **Los enemigos ya rodeaban**: la premisa de la tarea («no se apartan») era falsa; se separan por empujones y doce que llegan en fila ocupan 5 de 8 sectores alrededor del jugador en 200 fotogramas (3,3 s). Se probó un paso lateral para flanquear en cuatro variantes: entre un 7 % antes y un 15 % después, sin mejora clara, así que **el movimiento de los enemigos no se tocó**; queda la prueba `_test_flanking` que lo documenta. Medidor nuevo `tools/bench_zone.tscn` (FPS, ms por fotograma y ms de simulación de enemigos dentro de la zona generada más grande, con el generador de antes, para 1 y para 4 jugadores; `ZoneLayout.force_players` solo para medir). En este PC con el renderizador y el perfil de celular, zona3: antes 78 fps (173 enemigos, 1,73 ms de enemigos), 1 jugador 100 fps (232 enemigos, 2,11 ms), 4 jugadores 70 fps (389 enemigos, 3,81 ms). **Con 4 jugadores baja un 10 % y la simulación de enemigos cuesta el doble; en un teléfono de verdad no está medido.** Cámara, minimapa y mapa grande se leen con la zona de 8720 × 4240 px (docs/capturas/estetica/275b_*.png).
- 12-11-2026 · Partida de prueba con interfaz de celular antes de la 6.2.0 (`tools/play_mobile.tscn`): sin atascos en los mapas anchos, pero llegan 20-50 enemigos a la vez y el piloto muere mucho más que con el generador de antes; 28 fps con multitud. Ideas de móvil y portátil al banco.
- 2026-11-12 · T276 · Versión 6.2.0 publicada (APK código 47, release v6.2.0, `latest.json` comprobado; Windows e instalador rehechos). Antes, con el visto bueno del usuario («bájala un poco y luego publícalo»): `ZoneLayout.PACK_EASE` 0,8 (manadas ×0,88 por celda respecto a antes de T274: 489 → 731 con 1 jugador, 926 con 4) y `WIDE_KEY_GAP` 650 px de las manadas a entradas y salidas. El piloto táctil pasó de 6/24/36 muertes por zona a 0/8/2 (una sola pasada, otras semillas y plantillas: indicio, no medida). `run_checks -Rapida` 10 de 10. Nadie lo ha jugado a mano. Cola nueva: fases 59-61 (T277-T293), fluidez con multitud, pelear en lo abierto y comodidad en la mano.
- 2026-11-12 · T277 · Prueba de rendimiento con multitud (`scripts/game/perf_test.gd`): banco en el PC y botón en Pausa → Ajustes que deja un informe para copiar. Medido en este PC con perfil de celular: zona vacía 9,5 ms y 3.764 llamadas de dibujo; 60 enemigos 22,8 ms (44 fps); 150, 35,5 ms (28 fps); GPU 2-3 ms. **Lo caro es el suelo y el decorado (−6 a −9 ms al apagarlo) y la física del combate (10-15 ms; la IA de los enemigos, 0,7)**; cuerpos, avisos, barras y números, dentro del ruido (±4 ms). T278 y T279 reescritas con eso. `docs/rendimiento.md` con la tabla, la lista y las metas. Sin medida en un teléfono; el botón del juego no se pulsó a mano (sí se ejecutó la escena y se capturó el informe: docs/capturas/interfaz/277_informe.png).
- 2026-11-12 · T278 · Cronómetro por función (`Prof`: 47 envoltorios en 27 archivos; la prueba de rendimiento escribe el reparto) y cuatro arreglos: números de daño con una sola medida de letra escalada (4,2 → 0,2 ms), `GameSettings` lee `settings.cfg` una vez en vez de en cada consulta, suelo/bordes/marcas en mallas (3.764 → 532 llamadas de dibujo) y manchas en una capa que solo se redibuja al cambiar (adiós a la deriva). Banco en este PC con perfil de celular: 0 enemigos 9,5 → 4,4 ms; 60, 22,8 → 11,7 ms (44 → 85 fps); 150, 35,5 → 19,2 ms; peor fotograma 65 → 27 ms; ningún fotograma de más de 50 ms. No se llegó a las 400 llamadas ni a los 4 ms de la meta. T279 reescrita (enemigos y HUD). Sin medida en un teléfono.
- 2026-11-12 · T279 · Enemigos dormidos lejos de su objetivo y obstáculos por celdas (simulación de una zona sin pelear: 2,5 → 0,43 ms), avisos de ataque sin adornos con más de 10 a la vista, proyectiles enemigos en el lote y HUD a 30 redibujos por segundo. Banco en este PC con perfil de celular: 0 enemigos 2,8 ms; 60, 7,6 ms (132 fps; en la 6.2.0, 22,8 ms y 44 fps); 100, 9,3 ms; 150, 12,6 ms. El piloto táctil pasa de 52 a 256 fps de media en zona2 y de 28 a 162 en zona3 (mapa de 4). Pruebas nuevas (`_test_cheap_crowd`). Los avisos sin adornos no se miraron en captura con multitud. Sin medida en un teléfono.
- 2026-11-12 · T280 · Medidos los tirones y la respuesta al toque (la prueba de rendimiento los lleva ahora en el informe): joystick y habilidad responden en 1 fotograma a 60 y a 30 fps, sin toques perdidos; ningún fotograma de más de 30 ms en combate; la carga de zona bloquea 65 ms. **El juego no se tocó**: en el PC ya cumplía. La precarga queda en el banco (T280b) hasta que un informe del teléfono enseñe tirones.
- 2026-11-12 · T281 · Calidad automática (baja por pasos si va por debajo del 75 % del objetivo de FPS durante 2 s, devuelve un paso tras 20 s bien, tarda el doble si recae; al final, 30 FPS) y ahorro de batería (30 FPS, calidad baja y modo ligero), los dos en Pausa → Gráficos; encendida de entrada en el celular. `GraphicsQuality.watch` con sus pruebas. No visto en una partida real (este PC no va lento). Sin cifras de coste por ajuste ni ajustes recomendados al primer arranque: faltan medidas de un teléfono.
- 2026-11-12 · T282 · Versión 6.3.0 publicada con el visto bueno del usuario (APK código 48, release v6.3.0, `latest.json` comprobado; Windows e instalador rehechos). `docs/prueba_celular_6.3.md`: lo primero, la prueba de rendimiento en el teléfono. Nada medido en un teléfono ni jugado a mano.
- 2026-11-12 · T283 · Piloto táctil rehecho (a la salida, reaparece en el campamento, equipo de su nivel, semilla fija, deja al enemigo que no cae) y dentro de `run_checks` como `piloto`. Tabla de partida en `docs/jugabilidad.md`: en el acto I, de 1 a 5 muertes en 4 minutos, de 13 a 56 enemigos a 300 px a la vez, menos del 12 % del tiempo sin pelea y llega a la salida 5 de 8 veces; la plaza abierta es la peor plantilla. Las cifras bailan de una pasada a otra.
- 2026-11-12 · T284 · Manadas que duermen hasta verte a 320 px (o heridas, o avisadas por su manada) y ataques por turnos de los enemigos normales (3 cuerpo a cuerpo por intervalo, 3 disparos cada 0,8 s, 2 embestidas o áreas por segundo), solo en las zonas generadas de la historia. Con los mismos mapas y tres pasadas por caso: de 7 a 2 muertes del piloto, −19 % de daño y −28 % de enemigos a 300 px; un primer ajuste más suave no daba nada medible. Cuesta un 26 % menos de bajas por minuto. Nadie lo ha jugado a mano.
- 2026-11-12 · T285 · Multitudes que se leen: flecha y aro del jugador cuando lo rodean (por encima de números y nombres), botín atenuado sobre él, avisos inminentes más fuertes y los demás apagados con multitud, tope de 6 nombres de élite que no se pisan y una sola frase a la vez. Capturas con 30 y 60 enemigos (perfil de celular). Con 60 encima los números de daño aún tapan el cuerpo.
- 2026-11-12 · T286 · Ritmo de la zona: de 2 a 6 claros de calma sin manadas y dos encuentros grandes por zona (tres manadas juntas con un élite, con aviso), con un 12 % menos de manadas sueltas (731 → 641). Con el piloto y los mismos mapas, el tiempo sin ningún enemigo a 700 px sube del 2 al 5 %: **la meta del 15-35 % no se cumple**; sin nadie despierto cerca, 13-59 % (medida nueva, sin dato previo). Pruebas `_test_zone_rhythm`.
- 2026-11-13 · T287 · Versión 6.4.0 publicada con el visto bueno del usuario (APK código 49, release v6.4.0, `latest.json` comprobado; Windows e instalador rehechos). `docs/prueba_celular_6.4.md`. Nadie la ha jugado a mano.
- 2026-11-13 · Arreglos tras la prueba del usuario en el celular (6.4.0): en las escenas con bandas de cine el HUD se aparta (las bandas lo cortaban por la mitad y parecía un marco negro; pasaba en la llegada al campamento), el tutorial no se queda detrás de la escena, y las cejas de los retratos tenían el signo al revés (la sorpresa de Aída salía como enfado; ahora «sorprendida» las sube). En táctil la escena dice «Toca: siguiente» y «Saltar escena». Las pruebas con ventana corren en segundo plano (`tools/fondo.ps1` y el piloto de `run_checks`): ventana oculta y fuera de pantalla, sin robar el foco. Captura: docs/capturas/interfaz/287b_llegada_campamento.png. Sale en la próxima versión.
- 2026-11-13 · T288 · En táctil no se dibujan las casillas de habilidad y poción vacías (vuelven con el inventario o las habilidades abiertos); el mapa grande tiene botones para el dedo (cerrar, + y −, «Marca») y leyenda de toques, y se abre tocando el minimapa. Comprobado con toques simulados; sin pellizco ni arrastre.
- 2026-11-13 · T289 · La salida se marca en el minimapa y en el mapa desde que entras (tenue hasta verla), y flechas de guía en el borde hacia las salidas, el objeto de misión y los compañeros que no se ven, con ajuste para apagarlas. Prueba `_test_edge_arrows` y captura. Las de compañero y misión, sin captura.
- 2026-11-13 · T290 · «Es mejor»: aviso al recoger una pieza que mejora lo puesto, con equipar de un toque (la vieja, a la mochila), y «Recogidos» con los últimos diez. La nota sale de las cifras del resumen del personaje con pesos (`item_upgrade.gd`). Pruebas y toques simulados; pesos sin afinar con builds reales.
- 2026-11-13 · T291 · Recoger solo: encendido de entrada en el celular («mágico o más»), siempre lo que no es equipo, alcance de 85 px y aviso de mochila llena. La recogida por rareza y la venta en lote ya existían (T134, T79). Prueba `_test_auto_pickup`.
- 2026-11-13 · Piloto y segundo plano: con el perfil de celular el juego se pausa al perder el foco (la pausa al salir de la app), y las pruebas con la ventana oculta lo sufrían a veces (el piloto falló una vez por eso). `World.background_ok` lo desactiva solo en las herramientas de prueba; 8 de 8 pasadas limpias después. El piloto además rodea mejor cuando se encaja contra un obstáculo.
- 2026-11-13 · T292 · Texto del mundo hasta el 200 %, poción de vida automática (25/35/50 %, apagada de entrada), 8 s de protección y aviso por chat al salir de la app en grupo, y sensibilidad del apuntado a mano. Pruebas `_test_comfort_options`. El tamaño de la interfaz sigue con tope en 160 %.
- 2026-11-14 · T293 · Versión 6.5.0 publicada con el visto bueno del usuario (APK código 50, release v6.5.0, `latest.json` comprobado; Windows e instalador rehechos). `docs/prueba_celular_6.5.md`. Nadie la ha jugado a mano. Con esto la cola del roadmap queda vacía (fases 58-61 hechas).
