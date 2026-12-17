# Roadmap 8 — «Producción» (propuesta)

Objetivo: que alguien con cientos de horas en Path of Exile se siente, entienda el juego en cinco minutos **y quiera quedarse**.

Es una propuesta: nada de esto está empezado. Sale de jugar desde cero la rama `feature/rediseno-v7` (`757fe9b`, T302) el 16-12-2026 y de contrastarla con lo que un jugador de PoE da por hecho. Continúa la numeración en `T319` y dice qué hacer con lo pendiente del Roadmap 7 (`T303`–`T318`).

- **Estados:** `[ ]` pendiente · `[~]` en curso · `[x]` hecha · `[!]` bloqueada · `🛑` lo decides tú.
- **Tamaños:** `S` · `M` · `L`, como en los roadmaps anteriores.

---

## 1. La idea en una frase

**El juego por dentro ya es un PoE; por fuera todavía es un juego de celular en una pantalla grande.**

Los sistemas difíciles están hechos: un árbol de unos 1.370 nodos, 68 placas, 82 RAM, placas de hasta 7 ranuras, RAM que lanzan habilidades solas, afijos con tier, filtro de botín con reglas, tres dificultades. Lo que falla es lo que se toca: el ratón no ataca, no hay WASD, el mapa tapa la pantalla, el crafteo va por listas desplegables y el final del juego es una lista de casillas.

## 2. Las cinco apuestas

| # | Apuesta | Qué cambia | Qué cuesta |
|---|---|---|---|
| 1 | **El PC deja de ser «el celular grande»** | Dos perfiles, Escritorio y Táctil, con controles, ventanas y densidad de enemigos propios | Rompe el pilar «móvil primero» del Roadmap 7, y cada pantalla se prueba dos veces |
| 2 | **Ratón y WASD de verdad** | Habilidades en los botones del ratón, apuntado con el cursor, ajustes «Estilo PoE» y «Estilo PoE 2» | Cambia la memoria muscular de quien ya juega; se conserva el esquema actual |
| 3 | **El objeto es el protagonista** | Mano secundaria, dos juegos de armas, parches que se aplican sobre el objeto, corrupción, el triple de afijos | Hay que migrar guardados y rebalancear el daño |
| 4 | **Un final de juego que sea otro juego** | Mapa de nodos, jefe en cada mapa, árbol propio del atlas, jefes cumbre | Es la parte más grande del plan |
| 5 | **Semestres** | Temporadas con personaje nuevo, una mecánica estrella y retos | Compromete a publicar con regularidad |

## 3. Qué encontré jugando

Personaje: **Científico de Datos**, elegido por sorteo. Prólogo, Sandbox, campamento, Bosque de Cables y Ruinas del Monolito hasta el nivel 4. Después, un **Full Stack** de nivel 15 con el Reto de Aula: jefe del Acto I, un incidente y el banco de oleadas.

### 3.1 Lo que ya está a la altura (no tocar)

- Orbes, cinco pociones, barra de experiencia y minimapa: se reconocen al instante.
- El árbol, con modo plan, buscador, ruta sugerida y copiar/pegar construcción.
- El filtro de botín, con ajustes, vista previa y reglas finas.
- El *post-mortem*: «Tu resistencia a Rayo está en −8 %, busca anillos». **Mejor que el de PoE.**
- El informe de zona con forma de *log* y la tienda de Nacho dentro de la gabardina.
- El jefe: fases en la barra y áreas de peligro que se llenan antes de golpear.
- El humor. Es lo que ningún otro ARPG tiene.

### 3.2 Lo que está roto

| Gravedad | Fallo | Cómo lo sé |
|---|---|---|
| 🔴 Crítico | **Tras una escena desaparecen el HUD, el minimapa, las misiones y el registro**, hasta recargar | Visto en la llegada al Sandbox y al Campamento, con valores medidos (`bars() = 1`, opacidad 0), y otra vez al entrar al Reto de Aula. Está desde el 13-11, así que la 6.5 publicada lo lleva |
| 🔴 Crítico | **F1-F4 son trucos activos**: crear 30 enemigos, borrarlos, sacar un jefe o soltar botín único. Hay clasificación en línea | Leído en `world.gd:2190`: no hay ningún filtro de versión. No lo probé en el `.exe` |
| 🔴 Crítico | **102 commits existen solo en este PC** | GitHub tiene `feature/acto-3` en la 4.4; `main` solo tiene el README y las etiquetas de versión apuntan a él |
| 🟠 Alto | El diálogo de las escenas sale pegado a la esquina superior izquierda | Dos escenas. `_reposition` quedó detrás de un `return` (`cutscene_player.gd:313`) |
| 🟠 Alto | El tutorial se atasca en el paso 5 («equípate algo») porque el juego ya lo equipó solo | Se quedó en 5/12 toda la partida |
| 🟠 Alto | El Reto de Aula promete «equipo raro» y da arma y pecho: siete ranuras vacías y cuatro RAM que no encajan en la placa seleccionada | Visto en el inventario y en el panel de habilidades |
| 🟡 Medio | El atlas tiene 10 niveles, pero con 22 zonas solo se llega al 8 | Contado con el propio juego |
| 🟡 Medio | Al subir la interfaz a 110 % o más con la pausa abierta, los botones de guardar se salen de la pantalla | Se arregla al reabrir |
| 🟡 Medio | Informe, consejo, rótulo de zona y contador de oleadas se enciman arriba al centro | Banco de oleadas |
| ⚪ Menor | «La muerte más tonta: un «» normal» (nombre vacío); la ficha dice «botón derecho» y es la Q; «tokens» en la tienda y «fichas» en la mesa; efectos con «?» y «9999» s; nombres de raros cortados; caja «Recogidos» vacía | Vistos en pantalla |

**Arreglados en esta rama (T319 y T320):** el HUD tras las escenas, el sitio del diálogo y los trucos F1-F4. Publicados en la 6.5.1 (16-12-2026), junto con el cierre al arrancar en Windows (T367).

**Arreglado después (T322), aún sin publicar:** tutorial, Reto de Aula, atlas, pausa y la fila de menores. Los avisos encimados van en T332.

| HUD perdido tras la escena | Avisos encimados |
|---|---|
| ![HUD perdido](capturas/roadmap8/hud_perdido_tras_escena.png) | ![Avisos](capturas/roadmap8/avisos_encimados.png) |

### 3.3 Lo que un jugador de PoE echaría en falta

| Espera | Encuentra hoy |
|---|---|
| Atacar con el ratón | El clic solo mueve; las habilidades van en Q W E R T Y |
| WASD, si viene de PoE 2 | Flechas, porque W, E y R son habilidades |
| Mapa transparente mientras camina | Un panel opaco con botones táctiles |
| Escudo, foco, segunda arma | Una sola mano |
| Clic derecho en la moneda, clic en el objeto | Mesa con desplegable y solo para lo equipado |
| Elegir clase viéndolas todas | Un desplegable de Windows 95 dentro del prólogo, de una en una |
| Mapas, jefes y árbol del atlas | Casillas de texto y «Limpia la zona»: matar a los 244 |
| Opciones por pestañas con resolución y vsync | Unos 30 botones que rotan, mezclados con Logros y Récords |
| Manadas densas | 77 enemigos en todo el Bosque de Cables, en grupos de 4 a 6 |

**La densidad baja fue una decisión para el celular** (T274-T287: menos manadas, dormidas y pegando por turnos) y allí funcionó. En PC sobra margen: con 244 enemigos en el incidente la simulación tardaba menos de 1 ms por cuadro a 60 fps.

### 3.4 Línea base

Una sola pasada con un piloto automático sencillo. Sirve para comparar versiones, no como dato de jugadores reales.

| | Bosque (nv 2) | Ruinas (nv 4) | Incidente (nv 15) |
|---|---|---|---|
| Enemigos en la zona | 77 | 137 | 244 |
| Bajas por minuto | 30 | 35 | 51 |
| Vida mínima | 57 % | 84 % | 24 % |

---

## 4. Plan por fases

| Fase | Versión | Qué nota el jugador |
|---|---|---|
| **0 · Dejar de sangrar** | 6.5.1 y 7.0 | El juego se puede jugar entero sin perder la interfaz |
| **1 · En las manos** | 7.1 | Se controla como PoE |
| **2 · Interfaz de escritorio** | 7.2 | Se lee como PoE |
| **3 · Combate con peso** | 7.3 | Manadas, élites y jefes que obligan a jugar bien |
| **4 · El objeto manda** | 8.0 | Cada objeto que cae puede cambiar la construcción |
| **5 · Construcciones** | 8.1 | Dos personajes de la misma clase no se parecen |
| **6 · La Red de Producción** | 8.2 | Hay motivo para jugar después del Acto IV |
| **7 · Semestres** | 9.0 | Hay motivo para volver |

El orden importa: meter más objetos y mapas en un juego que no ataca con el ratón solo multiplica lo incómodo.

---

## Fase 0 — Dejar de sangrar (6.5.1 y 7.0)

### [x] T319 · Escenas: el HUD vuelve y el diálogo va en su sitio · S
- `_finish()` pone `_bars` a 0 y `_reposition` sale de detrás del `return`.
- **Hecho cuando:** una prueba recorre todas las escenas, las termina y las salta, y en ambos casos el HUD queda con opacidad 1 y el diálogo centrado abajo.
- **Comprobado (16-12-2026):** las 31 escenas jugadas en el juego real, saltándolas y avanzándolas: 62 de 62 bien. Sin el arreglo, las 4 escenas de control fallan de las dos formas (8 de 8). El regreso del HUD queda en `_test_cutscene_direction`; la posición del diálogo solo la miró el robot temporal, que se hará fijo en T323.

### [x] T320 · Trucos fuera de la versión publicada · S
- F1-F4 solo al ejecutar desde el editor, con `OS.has_feature("editor")` (`Controls.debug_action`). No vale `OS.is_debug_build()`: el APK se publica con `--export-debug` y ahí es cierto, así que la primera versión del arreglo solo cubría el `.exe`. La línea de FPS viene apagada, y «F1-F4: depuración» solo sale al desarrollar.
- **Hecho cuando:** en el `.exe` exportado, F1-F4 no hacen nada.
- **Comprobado (16-12-2026):** en un `.exe` exportado para la prueba, F1-F4 no cambian enemigos ni botín; desde el editor siguen funcionando.

### [x] T367 · Windows: el juego ya no se cierra solo al arrancar · S
- Con `audio/general/text_to_speech` encendido, Godot 4.7.2 se cierra a veces al iniciar la voz de Windows (`0xC0000374`). Era lo que tumbaba al piloto de `run_checks`. Apagado solo en Windows; el narrador ya hablaba con su propio proceso y ahora busca la voz en español en el registro (`NarratorVoice.has_spanish`).
- **Hecho cuando:** 60 arranques seguidos sin un solo cierre.
- **Comprobado (16-12-2026):** en la 6.5, 9 cierres en 32 arranques con la opción y 0 en 60 sin ella; un proyecto vacío con la opción también se cierra (11 de 60). En la v7, 60 arranques: ninguno.

### [x] T321 · 🛑 Respaldo en GitHub · S
- Subir `feature/acto-3` y `feature/rediseno-v7`, y corregir a qué commit apuntan las etiquetas.
- **Hecho cuando:** un clon nuevo de GitHub abre y juega la v7.
- **Comprobado (16-12-2026):** subidas las dos ramas y corregidas 29 etiquetas, de la 3.1.1 a la 6.5.0 (todas apuntaban al commit del README; ahora cada una, al que lleva su número de versión). Un clon nuevo de `feature/rediseno-v7` importa y juega campamento, zona 1, fábrica e incidente sin errores. Las 30 publicaciones conservan sus archivos.

### [x] T322 · Los arreglos pequeños de la partida · M
- El resto de la tabla 3.2: tutorial, Reto de Aula, tope del atlas, pausa al cambiar de tamaño, nombre vacío, «botón derecho», «tokens» contra «fichas», efectos sin icono, nombres cortados, caja «Recogidos».
- **Hecho cuando:** cada uno tiene su comprobación en `run_checks -Rapida`.
- El atlas pide ahora 3 zonas por nivel hasta el 5 y 2 después: son 22 zonas, no 23, y hacen falta todas para el 10. Nadie baja de nivel. El Reto de Aula da además la habilidad de nivel 12, que no cabía, y ya no enseña el tutorial.
- **Comprobado (16-12-2026):** `_test_small_fixes` (lógica) y `_play_classroom` (integración), que falla al quitar los arreglos de la pausa y del tutorial. `run_checks -Rapida`: 10 de 11; `dos_historia` falló por acabar con 0 bajas y pasó 6 de 6 al repetirla. Después se retocaron las RAM del Reto, su tutorial y los efectos repetidos, y se repitieron scripts, lógica e integración (Reto, zona 1 e incidente, 7 clases), no las pruebas de dos jugadores ni el piloto. Captura: `capturas/roadmap8/322_nombres_y_efectos.png`.

### [x] T368 · Restos vistos al hacer T322 · S
- **Mando en el árbol:** con hechicero y templario, las primeras pulsaciones de la cruceta no cambian de nodo. Ya pasaba antes; `run_checks` no lo ve porque solo lo prueba con la primera clase.
- **Pantalla de carga:** dice «Acto act1» en vez de «Acto I» (`world.gd`, `card.subtitle`).
- **Pausa al 160 %:** cabe en alto, pero a lo ancho se pasa unos píxeles.
- **Hecho cuando:** la prueba del mando pasa con las siete clases, la carga dice el nombre del acto y la pausa cabe también a lo ancho.
- El cursor del mando empieza en el inicio de tu clase (antes, en el primer nodo de la lista, que podía caer en el borde) y, al llegar al borde de la pantalla, el árbol se corre solo.
- **Comprobado (17-12-2026):** `run_checks -Rapida`, 11 de 11; la cruceta se prueba ya con las siete clases. La pausa al 160 %, mirada en 1600×900 y 1024×768. Captura: `capturas/roadmap8/368_pausa_160.png`.

### [ ] T323 · Robot que juega la interfaz · M
- Convertir el piloto de esta revisión en una herramienta fija: crea personaje, ve escenas, abre cada ventana al 100 y al 130 %, pelea, muere y reaparece.
- **Hecho cuando:** falla si el HUD desaparece, si un botón queda fuera de la pantalla o si dos avisos se enciman. **El fallo del HUD lleva publicado desde noviembre porque nada miraba la pantalla.**

**Cierre de la 7.0:** después de esto, T303, T304, T306, T315 y T318 del Roadmap 7.

---

## Fase 1 — En las manos (7.1)

### [ ] T324 · Cualquier acción en cualquier botón · M
- Los controles aceptan botones del ratón (izquierdo, central, derecho, laterales) y combinaciones con Ctrl y Shift.
- Clic izquierdo contextual: sobre un enemigo ataca, sobre el suelo camina, sobre un objeto lo recoge.
- **Hecho cuando:** se juega el Acto I entero con habilidades en el ratón y sin tocar QWERTY.

### [ ] T325 · WASD y apuntar con el cursor · M
- Moverse y apuntar son independientes: se corre hacia un lado y se dispara hacia otro.
- **Hecho cuando:** una habilidad de proyectil sale hacia el cursor mientras el personaje corre en dirección contraria, también en cooperativo.

### [ ] T326 · «¿Cómo quieres jugar?» en el primer arranque · S
- Cuatro ajustes: **Estilo PoE** (clic para moverse, habilidades en ratón y QWERT), **Estilo PoE 2** (WASD), **Mando** y **Clásico** (el actual).
- El tutorial y todos los textos leen la tecla real. Nunca más «botón derecho» escrito a mano.
- **Hecho cuando:** cambiar de ajuste cambia el tutorial, el HUD y la ficha sin reiniciar.

### [ ] T327 · Ocho habilidades en lugar de seis · M
- Ocho ranuras en Escritorio: izquierdo, central, derecho, Q, E, R, T y F. En Táctil siguen seis visibles, con un botón para el resto.
- **Hecho cuando:** un guardado antiguo se abre con sus seis placas en su sitio.

### [ ] T328 · Respuesta inmediata · M
- Cola de 120 ms: si pulsas antes de que acabe el golpe, la siguiente habilidad sale sola.
- Shift para atacar sin moverse, mantener para repetir, y esquivar corta cualquier animación.
- **Hecho cuando:** una prueba mide que ninguna pulsación dentro de la cola se pierde.

### [ ] T329 · 🛑 Revisión con jugadores de PoE · S
- Tres o más personas que jueguen PoE, 20 minutos y sin explicaciones.
- **Hecho cuando:** llegan al Campamento sin preguntar por los controles. Si no, no se abre la fase 2.

---

## Fase 2 — Interfaz de escritorio (7.2)

### [ ] T330 · Perfiles Escritorio y Táctil · L
- Cada ventana declara su disposición por perfil. En Escritorio, el inventario siempre a la derecha; ficha, alijo y tienda a la izquierda, sin *scroll* ni texto cortado a 1080p.
- **Hecho cuando:** a 1600×900 y 1920×1080 ninguna ventana principal necesita *scroll* y en Escritorio no queda ningún botón táctil.

### [ ] T331 · Mapa superpuesto · M
- Tab alterna minimapa en la esquina y mapa transparente centrado en el personaje, con el juego en marcha detrás.
- **Hecho cuando:** se puede cruzar una zona peleando con el mapa abierto.

### [ ] T332 · Una sola cola de avisos · M
- Informe, consejos, rótulos, oleadas y subida de nivel pasan por un gestor con prioridades. En combate solo sale lo urgente; el resto espera.
- **Hecho cuando:** dos avisos nunca comparten sitio y ningún consejo aparece durante un jefe.

### [ ] T333 · Opciones como las de un juego de PC · M
- Pestañas: Juego, Controles, Interfaz, Vídeo, Sonido y Accesibilidad, con buscador.
- Vídeo: resolución, ventana o sin bordes, vsync y límite de FPS.
- Logros, Récords, Deuda técnica y Archivos salen de Opciones a su propio menú.
- **Hecho cuando:** cualquier ajuste se encuentra en dos clics.

### [ ] T334 · Elegir clase de verdad · M
- Las siete clases de pie en una pantalla. Al elegir una: su arma, tres habilidades en movimiento, sus dos ascendencias y su dificultad.
- El formulario de Windows 95 se queda como chiste **después** de elegir.
- **Hecho cuando:** se comparan las siete clases antes de empezar el prólogo.

### [ ] T335 · Tooltips para quien hace cuentas · M
- Los afijos ya dicen su tier. Con Alt se añade el **rango** («18-24, tiraste 23») y las etiquetas. Ctrl+C copia el objeto como texto.
- Opción **«Nombres clásicos»**: «Placa base (gema de habilidad)», «RAM (gema de apoyo)», «Parche (moneda)». Quien viene de PoE aprende el idioma sin perder el humor.
- **Hecho cuando:** un jugador de PoE identifica placa, RAM y parche sin ayuda.

### [ ] T336 · «¿De dónde sale este número?» · M
- Cada cifra de la ficha se abre y enseña sus fuentes: base, equipo, árbol, RAM y efectos. Un solo cálculo de DPS para ficha, placas y comparador.
- **Hecho cuando:** las tres pantallas dan el mismo DPS y la suma de las fuentes cuadra.

### [ ] T337 · Barra del árbol · S
- Los controles del árbol se agrupan en una barra con fondo e iconos que no pisa los nombres de los grupos.

---

## Fase 3 — Combate con peso (7.3)

Absorbe T303 y T304 si no entraron en la 7.0.

### [ ] T338 · Densidad de escritorio · M
- En PC, manadas de 8 a 20 sin ataques por turnos. El perfil Táctil conserva los números de T283-T287, que están medidos.
- En cooperativo manda el perfil del anfitrión.
- **Hecho cuando:** el mismo piloto pasa de 30 a **60 bajas por minuto** en el Bosque, a 60 fps.

### [ ] T339 · Manadas con papeles · M
- Cada manada mezcla carne de cañón, tiradores y un soporte que cura, protege o resucita. Se gana decidiendo a quién matar primero.
- **Hecho cuando:** cada acto tiene al menos tres combinaciones reconocibles.

### [ ] T340 · Élites que cambian la pelea · M
- Los raros dan auras a su manada y combinan afijos con nombre («Con réplica», «En caliente»). Sus afijos se leen bajo el nombre al apuntarles.
- **Hecho cuando:** un raro obliga a moverse distinto y el botín sube con el número de afijos.

### [ ] T341 · Romper al jefe · M
- Barra de *throttle*: presionar sin parar deja al jefe aturdido unos segundos, que es el momento de gastarlo todo.
- **Hecho cuando:** los cuatro jefes de acto la tienen y nadie queda aturdido para siempre.

### [ ] T342 · Presencia en pantalla · M
- Cámara de PC más cerca: el personaje mide unos 60 de 900 píxeles. Salas con mobiliario, menos suelo vacío y luz que guíe.
- **Hecho cuando:** en ninguna captura del recorrido hay más de media pantalla sin nada.

### [ ] T343 · Curva de dificultad · M
- Entradas sin enemigos a tiro: en el incidente llevaba el 75 % de la vida perdida a los tres segundos. La campaña, en cambio, exige más desde la segunda zona.
- **Hecho cuando:** con el mismo piloto, la vida mínima queda entre el 30 y el 60 % en todo el Acto I.

---

## Fase 4 — El objeto manda (8.0)

### [ ] T344 · Mano secundaria y dos juegos de armas · L
- Escudos (*firewall*), focos (tableta), munición y armas a dos manos. La tecla X cambia de juego de armas.
- Incluye la mano secundaria visible de T306.
- **Hecho cuando:** los guardados antiguos abren, las siete clases tienen una opción de mano secundaria y bloquear sirve para algo.

### [ ] T345 · Parches sobre el objeto · M
- Clic derecho en el parche, clic en el objeto: equipado, en la bolsa o en el alijo. Shift para repetir.
- La mesa de Mario pasa a ser el **banco**: recetas garantizadas que se desbloquean jugando.
- **Hecho cuando:** se craftea un objeto de la bolsa sin abrir ninguna ventana aparte.

### [ ] T346 · El triple de afijos · L
- De 45 a unos 130 afijos y de 45 a unas 90 bases, cada una con una propiedad fija que la distinga. Hoy hay cuatro guantes y dos cinturones.
- **Hecho cuando:** una simulación de 100.000 objetos confirma que ningún afijo domina y que cada clase tiene al menos tres mejoras posibles por ranura.

### [ ] T347 · Únicos que rompen reglas · L
- De 26 a unos 60. Regla: si solo suma números, no es único. «**Código heredado**: no sabes qué hace, y cambia cada día». «**Funciona en mi máquina**: +100 % de daño si juegas sin compañeros».
- **Hecho cuando:** cada clase tiene al menos dos que abren una construcción nueva.

### [ ] T348 · `git push --force` · M
- Corrupción: un parche irreversible. Puede mejorar el objeto más allá de lo posible, no hacer nada o destrozarlo. Después no se puede volver a craftear.
- **Hecho cuando:** el resultado tiene su momento en pantalla, con sonido y pausa.

### [ ] T349 · Crafteo con intención · M
- **Plantillas**: garantizan un afijo concreto. **`cherry-pick`**: pasa un afijo de un objeto a otro y destruye el primero. **Resoldar**: cambia número y tipo de ranuras de una placa.
- Hoy las placas llegan a 7 ranuras, pero solo se consiguen por azar: un 2 % sale con 7.
- **Hecho cuando:** hay un camino determinista, aunque caro, para el objeto que buscas.

### [ ] T350 · Alijo de coleccionista · M
- Pestañas especiales (parches, RAM, mapas) que atraen lo suyo con Ctrl+clic, y el buscador de afijos también en la bolsa.
- **Hecho cuando:** vaciar una bolsa llena cuesta menos de cinco segundos.

---

## Fase 5 — Construcciones (8.1)

### [ ] T351 · Ascendencia con prueba: la Defensa de Tesis · L
- Hoy la ascendencia se abre sola al nivel 20. Pasa a ganarse: un sínodo de tres jefes con reglas que eliges tú. Más riesgo, más puntos.
- **Hecho cuando:** hay tres defensas a lo largo de la campaña y quien ya tiene ascendencia la conserva.

### [ ] T352 · Un árbol, dos armas · M
- Parte de los puntos de pasiva se asigna a cada juego de armas. Cambiar de arma cambia de construcción.
- Depende de T344.

### [ ] T353 · Cadenas de habilidades · M
- Ya existen cinco RAM que lanzan la placa solas, como Callback onKill() o Cron Job. Ampliarlas a una decena y que una placa pueda disparar a otra.
- **Hecho cuando:** hay un límite que impide los bucles infinitos y un aviso con el chiste correspondiente.

### [ ] T354 · Seguir una guía dentro del juego · M
- Pegas una construcción y el juego te lleva: siguiente nodo, siguiente placa, qué afijos buscar. El filtro de botín resalta lo que pide.
- **Hecho cuando:** un jugador nuevo termina el Acto I siguiendo una construcción pegada.

### [ ] T355 · Firma de las 14 ascendencias · M
- Es T308 del Roadmap 7, después de que T351 decida cómo se consiguen.

---

## Fase 6 — La Red de Producción (8.2)

![El atlas de hoy](capturas/roadmap8/atlas_actual.png)

### [ ] T356 · El atlas es un mapa de servidores · L
- Una red de nodos que se explora: cada servidor caído es un mapa. Completarlo abre los vecinos. Niveles del 1 al 16.
- **Hecho cuando:** sustituye a la lista actual y conserva el progreso de quien ya jugaba.

### [ ] T357 · Mapas con jefe, no con limpieza · M
- El objetivo es llegar al jefe del mapa y tumbarlo. Dejar enemigos vivos está permitido.
- **Hecho cuando:** un mapa se completa sin perseguir al último enemigo.

### [ ] T358 · Parches sobre los mapas · S
- El mapa es un objeto: se sube de rareza y se reparchea para añadir peligro y botín. Los diez modificadores actuales pasan a unos treinta.
- Depende de T345.

### [ ] T359 · Árbol del atlas · L
- Puntos propios para decidir qué sale en tus mapas: más jefes, más nidos, más deploys de viernes. Reutiliza el motor del árbol pasivo.
- **Hecho cuando:** dos jugadores con árboles distintos tienen finales de juego distintos.

### [ ] T360 · Cuatro mecánicas, cuatro recompensas · L
- Elegir las cuatro mejores de las que ya tienen las zonas y darles profundidad, un personaje y un premio que solo sale ahí.
- **Hecho cuando:** hay un motivo para especializarse en cada una.

### [ ] T361 · Jefes cumbre · L
- Tres, con acceso por fragmentos y versión extrema: **El Legado** (nadie sabe qué hace, nadie se atreve a apagarlo), **El Auditor** y **La Nube**.
- **Hecho cuando:** cada uno tiene un único propio y no cae en la primera noche.

---

## Fase 7 — Semestres (9.0)

### [ ] T362 · 🛑 Semestre I · L
- Temporada opcional: personaje y alijo nuevos, una mecánica estrella y modificadores globales. Al cerrar, todo pasa a «Permanente».
- El *Reto de Aula* 2.0 (T312-T314) encaja aquí como **modo competitivo de 15 minutos** con semilla del día.

### [ ] T363 · Cuarenta retos · M
- En cuatro columnas, de «termina el Acto I» a «mata a El Legado con una sola placa». Dan cosméticos, nunca poder.

### [ ] T364 · Modos para gente seria · M
- **Sin rollback** (una vida) y **Trabajo individual** (sin intercambio). Clasificación por clase y por modo.

### [ ] T365 · Clasificación en la que se pueda confiar · L
- Los guardados están en el PC del jugador, así que cualquiera puede editarlos. El servidor valida nivel, tiempo y equipo contra límites posibles y aparta lo sospechoso.
- Sin esto, T362 y T364 no tienen sentido competitivo.

### [ ] T366 · 🛑 ¿Mercado entre jugadores? · L
- **Recomiendo que no en 9.0.** Exige servidor, vigilancia y resolver antes la confianza en los guardados. El intercambio cara a cara ya existe (T270).

---

## 5. Qué hacer con lo pendiente del Roadmap 7

| Tarea | Propuesta | Por qué |
|---|---|---|
| T303 telegrafiado, T304 partículas | **Mantener** en la 7.0 | Es lo que más mejora el combate ya |
| T305 barra de jefe en móvil | **Pasar a T330** | Debe salir con los dos perfiles |
| T306 `HeroSprite` 2.0 | **Mantener**, prepara T344 | La mano secundaria necesita el dibujo |
| T308 firma de ascendencias | **Aplazar a T355** | Antes hay que decidir cómo se ganan |
| T309 dos conjuntos UAO | **Aplazar a la fase 4** | Se aprovechan mejor con los afijos nuevos |
| T310 muñeco de pruebas | **Fundir con T336** | Mismo problema: un DPS fiable |
| T311 aviso de fusión de RAM | **Fundir con T332** | Es un aviso más en la cola |
| T312-T314 Reto de Aula 2.0 | **Aplazar a T362** | Salvo que lo necesites para clase este semestre |
| T307, T315-T318 cierre | **Mantener** | Hace falta una 7.0 limpia |

## 6. Qué no propongo

- **Pasar a 3D o cambiar de motor.** El pixel art y el humor son la identidad.
- **Quitar el celular.** Deja de mandar en el diseño del PC, pero sigue teniendo su perfil.
- **Más actos.** Cuatro bastan; lo que falta es qué hacer después.
- **Copiar el comercio de PoE.** Es lo más caro de mantener y lo menos divertido.

## 7. Riesgos

| Riesgo | Cómo se contiene |
|---|---|
| Dos perfiles duplican las pruebas | T323 recorre los dos solo, por eso va en la fase 0 |
| Los guardados se rompen en la 8.0 | Copia automática antes de migrar y prueba con guardados de la 6.5 |
| El plan es grande para un equipo pequeño | Cada fase es una versión publicable: se puede parar en cualquiera |
| Más enemigos rompen el cooperativo | Medir el tráfico con dos juegos reales antes de cerrar T338 |

## 8. Decisiones tuyas

1. **¿El PC deja de seguir al celular?** Recomiendo que sí. Sin eso, las fases 1 a 3 se quedan a medias.
2. ~~¿Sale una 6.5.1 solo con T319 y T320?~~ Publicada el 16-12-2026, también con T367.
3. **¿El Reto de Aula 2.0 corre prisa?** Si lo vas a usar en clase, sube a la 7.0.

## 9. Qué no se probó

- Los Actos II, III y IV, salvo el incidente en la Fábrica de Hilos. El jefe del Acto I no cayó: el piloto murió con el jefe al 86 %.
- El cooperativo con dos jugadores, la cuenta en línea y la nube: solo se abrieron sus ventanas.
- El celular real: la vista táctil se miró en PC. El mando tampoco.
- El `.exe` exportado: todo se jugó desde el proyecto.
- Las pruebas automáticas completas. Solo `check_scripts` (277 archivos, 0 errores).
