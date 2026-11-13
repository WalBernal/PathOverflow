# Rendimiento con multitud (T277)

Qué cuesta cada fotograma cuando hay muchos enemigos en pantalla, medido, y qué se exige.

## Cómo se mide

`scripts/game/perf_test.gd` (`scenes/game/perf_test.tscn`). Un personaje de usar y tirar pelea, quieto e invulnerable,
contra un número fijo de enemigos que se reponen según caen. Primero por tramos y luego, con 60 enemigos, apagando una
parte cada vez.

- **En el juego**: Pausa → Ajustes → «Prueba de rendimiento» (guarda la partida, dura un minuto y medio y enseña el
  informe con «Copiar informe»; también queda en `user://rendimiento.txt`).
- **Banco en el PC, como el celular**:
  `Godot_v4.7.2-stable_win64_console.exe --rendering-method mobile --path . res://scenes/game/perf_test.tscn -- banco movil`

Columnas: `fps` media · `1% bajo` los FPS del 1 % de fotogramas más lentos · `peor ms` · `ms/fot.` · `guiones` y `física`
(los monitores de Godot; a menos de 60 fps la física da más de un paso por fotograma) · `dib. CPU` y `dib. GPU` del
visor · `llamad.` llamadas de dibujo · `simul.` la simulación de `EnemyManager` · `_draw` su dibujo · `vistos` enemigos
en pantalla.

**El ruido de la medida es de ±4 ms**: la misma medida de 60 enemigos, repetida al final de la prueba, sale 3,4-4,1 ms
más lenta (algo se acumula con los minutos de pelea: está en la lista). Solo se sacan conclusiones de lo que pasa de ahí.

## Punto de partida (12-11-2026, versión 6.2.0)

Portátil con RTX 4050, renderizador y perfil de celular, 1600 × 720. **En un teléfono no hay medida todavía.**

| Tramo | fps | 1 % bajo | peor ms | ms/fot. | guiones | física | dib. CPU | dib. GPU | llamadas |
|---|---|---|---|---|---|---|---|---|---|
| 0 enemigos | 106 | 82 | 13 | 9,5 | 11,4 | 1,5 | 1,5 | 1,3 | 3764 |
| 30 enemigos | 54 | 25 | 52 | 18,6 | 20,8 | 10,6 | 2,1 | 2,3 | 4181 |
| 60 enemigos | 44 | 19 | 65 | 22,8 | 31,0 | 12,7 | 2,3 | 2,6 | 4375 |
| 100 enemigos | 35 | 16 | 65 | 28,4 | 38,8 | 17,0 | 2,4 | 3,2 | 4598 |
| 150 enemigos | 28 | 13 | 89 | 35,5 | 45,2 | 15,8 | 2,7 | 3,3 | 4972 |

Con 60 enemigos, apagando una parte:

| Sin… | ms/fot. | física | llamadas | Lectura |
|---|---|---|---|---|
| (todo encendido) | 22,8 → 26,2 | 12,7 | 4375 | la línea base y su repetición |
| suelo, decorado y clima | 17,0 | 10,0 | **818** | **−6 a −9 ms y 3.600 llamadas menos** |
| simular enemigos | 19,3 | **2,2** | 4538 | −3,5 a −7 ms; la física cae de 12 a 2 |
| lanzar habilidades | 19,3 | **3,4** | 4401 | −3,5 a −7 ms; la física cae de 12 a 3 |
| HUD | 20,9 | 8,1 | 4298 | −2 a −5 ms |
| números de daño | 22,7 | 16,3 | 4841 | dentro del ruido |
| avisos de ataque | 24,1 | 13,8 | 4479 | dentro del ruido |
| barras y nombres | 25,8 | 12,7 | 4597 | dentro del ruido |
| cuerpos de enemigos | 26,2 | 10,3 | 4699 | dentro del ruido |
| efectos de habilidades (dibujo) | 26,8 | 9,2 | 4641 | dentro del ruido |
| filtro de píxeles | 26,7 | 11,3 | 4747 | dentro del ruido (en este equipo) |
| luces de pantalla | 27,1 | 9,9 | 4756 | dentro del ruido (en este equipo) |

## Lo que dice

1. **La tarjeta gráfica casi no trabaja** (2-3 ms). El fotograma se va en el procesador: guiones y física.
2. **La zona vacía ya gasta 9,5 ms y 3.700 llamadas de dibujo.** El suelo y el decorado se redibujan pieza a pieza cada
   fotograma. Es lo más caro y no depende de los enemigos. En un teléfono, con un procesador varias veces más lento, esto
   solo ya puede dejarlo por debajo de 60.
3. **Pelear cuesta 10-15 ms de física, y no es la inteligencia de los enemigos** (su simulación son 0,7-1,8 ms). Aparece
   cuando hay enemigos simulados **y** habilidades lanzadas: es resolver los golpes, las muertes y lo que sueltan. No se
   sabe todavía qué función; hay que perfilarla.
4. Lo que se suponía caro **no lo es** en esta medida: cuerpos, avisos, barras, nombres y números de daño están dentro del
   ruido. (El dibujo propio de `EnemyManager` son 2-5 ms con 60-150 enemigos: será lo siguiente cuando caiga lo demás.)
5. **Tirones**: hasta 60 fotogramas de más de 50 ms en dos minutos y medio, y el 1 % más lento va a 13-25 fps.
6. **Se degrada con el tiempo**: 3,5-4 ms más por fotograma tras dos minutos de pelea con los mismos enemigos.
7. El filtro de píxeles y las luces son dos pasadas a pantalla completa: aquí no pesan, **en un teléfono pueden pesar
   mucho** (es donde suelen ahogarse las gráficas móviles). Solo lo dirá la prueba en el teléfono.

## Lista por orden (lo que atacan T278-T281)

1. Suelo y decorado: de ~3.700 llamadas de dibujo a unas pocas (dibujar una vez y reutilizar, o por lotes). → T278
2. El coste de pelear en la física: perfilar golpes, muertes y botín y abaratarlo; que la física no dé dos pasos por
   fotograma cuando va justo. → T279
3. Tirones de más de 50 ms y la degradación con el tiempo. → T280
4. HUD (2-5 ms) y el dibujo de `EnemyManager` (2-5 ms). → T278, después del suelo
5. Filtro y luces: según lo que diga el teléfono. → T281

## Lo que se exige

En el banco del PC (perfil de celular), al terminar la fase 59:

| Tramo | Hoy | Meta |
|---|---|---|
| 0 enemigos | 9,5 ms | ≤ 4 ms |
| 60 enemigos | 22,8 ms (44 fps) | ≤ 9 ms (110 fps) |
| 100 enemigos | 28,4 ms (35 fps) | ≤ 12 ms (80 fps) |
| Peor fotograma con 60 | 65 ms | < 30 ms |
| Deriva tras dos minutos | +3,5 ms | < 1 ms |

El margen es a propósito: un teléfono de gama media tiene un procesador entre tres y cinco veces más lento por hilo que
este portátil, así que 9 ms aquí son unos 30-45 ms allí. **La meta en el teléfono del usuario se fija cuando llegue su
primer informe**; hasta entonces estas cifras son una suposición razonable, no una medida.

## Tras T278 (12-11-2026): el reparto por función y lo que se arregló

La primera lectura estaba equivocada en parte: apagar piezas enteras no decía **qué función** gastaba, y el ruido tapaba
lo demás. T278 añadió un cronómetro por función (`Prof`, `scripts/core/prof.gd`): el `_process`, el `_physics_process` y el
`_draw` de 27 piezas del mundo y de la interfaz van envueltos, y la prueba escribe la tabla «Reparto por función» (también
en el informe del teléfono). El monitor de «física» de Godot no es de fiar aquí (decía 13 ms donde las funciones medidas
sumaban 2).

Lo que salió y se arregló:

| Causa | Coste (60 enemigos) | Arreglo |
|---|---|---|
| **Números de daño**: cada cifra pedía la letra a su tamaño del momento, que cambia en cada fotograma del salto; el motor rasterizaba letra y contorno para cada tamaño | 4,2 ms (6,4 con 150) | Una sola medida de letra, escalada con la transformación: 0,2 ms |
| **`GameSettings.get_value` abría y analizaba `settings.cfg` del disco en cada llamada**, y `Touch.shown()` lo pregunta decenas de veces por fotograma | ~1,5 ms repartidos (`game_ui._process` 1,0; `hud._process` 0,36…) y tirones | El archivo se lee una vez y se guarda en memoria: `game_ui._process` 0,14 |
| **Suelo, bordes y marcas**: un polígono, un círculo o una línea por pieza, cada uno una llamada de dibujo | 3.300 llamadas | Mallas: el suelo, las variantes de baldosa, la banda del borde, las marcas y la orilla se juntan (473 llamadas con la zona vacía) |
| **Manchas del suelo**: se redibujaban todas en cada fotograma y se acumulan con las bajas (era la «deriva») | +4 ms tras dos minutos | Capa propia que solo se redibuja cuando cae un enemigo: deriva −0,1 ms |

| Tramo | Antes (6.2.0) | Después de T278 | Meta de la fase |
|---|---|---|---|
| 0 enemigos | 9,5 ms · 106 fps · 3.764 llamadas | **4,4 ms · 228 fps · 532 llamadas** | ≤ 4 ms |
| 30 enemigos | 18,6 ms · 54 fps | **7,8 ms · 128 fps** | |
| 60 enemigos | 22,8 ms · 44 fps | **11,7 ms · 85 fps** | ≤ 9 ms |
| 100 enemigos | 28,4 ms · 35 fps | **14,2 ms · 71 fps** | ≤ 12 ms |
| 150 enemigos | 35,5 ms · 28 fps | **19,2 ms · 52 fps** | |
| Peor fotograma con 60 | 65 ms | **27 ms** | < 30 ms |
| 1 % más lento con 60 | 19 fps | **51 fps** | |
| Fotogramas de más de 50 ms en la prueba | 60 | **0** | 0 |
| Deriva tras dos minutos | +3,5 ms | **−0,1 ms** | < 1 ms |

Reparto que queda (ms por fotograma, lo que más pesa):

| Función | 0 | 30 | 60 | 100 | 150 enemigos |
|---|---|---|---|---|---|
| `enemy_manager._draw` (barras, estados, avisos, nombres) | 0,0 | 1,4 | 1,7 | 2,7 | 3,9 |
| `enemy_manager._physics_process` (su simulación) | 0,0 | 0,3 | 0,7 | 1,5 | 3,0 |
| `hud._draw` | 0,4 | 0,5 | 0,7 | 0,7 | 0,7 |
| `zone._draw` | 0,45 | 0,5 | 0,5 | 0,6 | 0,6 |
| `enemy_manager._process` (cuerpos al MultiMesh) | 0,0 | 0,2 | 0,3 | 0,4 | 0,6 |
| `weather._draw`, `minimap._draw`, `impact_fx._draw`, `loot_manager._draw` | 0,4 | 0,7 | 0,9 | 1,3 | 1,5 |
| **Suma de lo medido** | 2,0 | 4,3 | 7,2 | 9,2 | 13,4 |
| Dibujo del motor (CPU + GPU) | 0,8 | 1,8 | 2,7 | 3,3 | 3,8 |
| **Sin medir** (señales, botín al morir, sonido, lo que no está envuelto) | 1,6 | 1,7 | 1,8 | 1,7 | 2,0 |

Lo siguiente, por orden: el dibujo de `EnemyManager` (crece con los enemigos), su simulación, y el HUD. Nada de esto se ha
medido en un teléfono: allí el filtro de píxeles y las luces (dos pasadas a pantalla completa) siguen siendo la incógnita.
## Tras T279 (12-11-2026): enemigos y HUD

| Causa | Arreglo | Efecto |
|---|---|---|
| Cada enemigo miraba los ~150 obstáculos de la zona en cada paso y se separaba de sus vecinos aunque estuviera a tres pantallas | Obstáculos por celdas y **enemigos dormidos**: a más de 1,6 veces el alcance de alerta de su objetivo solo corre su reloj (un paso entero de cada 8) | Simulación de una zona entera sin pelear: de 2,5 a 0,43 ms (226 enemigos) y de 3,8 a 0,8 ms (336, mapa de 4 jugadores). Con 150 peleando: de 3,0 a 1,5 ms |
| Avisos de ataque: con treinta a la vez, cada uno con su borde animado y sus flechas | Con más de 10 avisos a la vista, sin adornos y con menos lados (el relleno rojo es el mismo) | `avisos` de 2,9 a 1,8 ms con 150 |
| Proyectiles enemigos: cuatro llamadas de dibujo cada uno | Al lote de formas | menos llamadas de dibujo |
| El HUD se redibujaba entero en cada fotograma | Como mucho 30 veces por segundo; un botón pulsado se redibuja al instante | `hud._draw` de 0,7 a 0,15 ms a más de 100 fps (**a 30 fps no ahorra nada**) |

| Tramo | 6.2.0 | Tras T278 | **Tras T279** | Meta de la fase |
|---|---|---|---|---|
| 0 enemigos | 9,5 ms · 106 fps | 4,4 ms · 228 fps | **2,8 ms · 361 fps** | ≤ 4 ms ✔ |
| 30 enemigos | 18,6 ms · 54 fps | 7,8 ms · 128 fps | **6,0 ms · 167 fps** | |
| 60 enemigos | 22,8 ms · 44 fps | 11,7 ms · 85 fps | **7,6 ms · 132 fps** | ≤ 9 ms ✔ |
| 100 enemigos | 28,4 ms · 35 fps | 14,2 ms · 71 fps | **9,3 ms · 108 fps** | ≤ 12 ms ✔ |
| 150 enemigos | 35,5 ms · 28 fps | 19,2 ms · 52 fps | **12,6 ms · 79 fps** | |
| Peor fotograma con 60 | 65 ms | 27 ms | **25 ms** | < 30 ms ✔ |
| 1 % más lento con 60 | 19 fps | 51 fps | **65 fps** | |

El piloto táctil (`tools/play_mobile.tscn`), que juega zonas enteras: de 52 a 256 fps de media en zona2 y de 28 a 162 en
zona3 con el mapa de 4 jugadores. **Al entrar en la zona sigue habiendo un fotograma de 70-90 ms** (T280).

Lo que queda por orden: `enemy_manager._draw` (1,9 ms con 60: avisos 1,1 y el bucle por enemigo 0,7), su simulación
(0,4), `enemy_manager._process` (0,25: los cuerpos al MultiMesh) y unos 2 ms sin medir. Todo son medidas de un portátil.
## Tras T280 (12-11-2026): tirones y respuesta al toque

Medido antes de tocar nada, y **no hizo falta cambiar el juego**: en el PC ya cumplía. La prueba de rendimiento lo mide
ahora siempre (también en el teléfono), que es donde puede salir distinto:

- **Tirones** (fotogramas de más de 30 ms, con la función que más pesó en cada uno): al entrar en la zona, la carga bloquea
  65 ms con la tarjeta de carga delante y el primer fotograma tarda 31-35 ms; en el primer y el segundo combate con 30
  enemigos, ninguno. Los fotogramas de 70-90 ms que veía el piloto táctil eran esa carga.
- **Respuesta al toque** (del dedo en el joystick a que el personaje se mueve, y del dedo en el botón a que sale la
  habilidad; ocho intentos de cada uno, ninguno perdido):

| | Joystick | Habilidad |
|---|---|---|
| A 60 fps | 1 fotograma (17 ms) | 1 fotograma (19 ms) |
| A 30 fps | 1 fotograma (35 ms) | 1 fotograma (36 ms) |
| Sin tope (300 fps) | 12 ms (espera al siguiente paso de física) | 14 ms |

- El personaje se mueve en la física a paso fijo (60 por segundo), así que con pocos FPS **no va a cámara lenta**: el motor
  da los pasos que falten (hasta 8 por fotograma).
- La cámara sigue al personaje con suavizado (`position_smoothing_speed = 8`): el personaje arranca al instante y la cámara
  lo alcanza después. No es retraso del toque, pero puede sentirse así; queda como ajuste por probar en la mano.

Sin hacer, a propósito: precargar sombreadores y partículas al entrar en la zona. En el PC no hay tirón que lo justifique y
sin teléfono no se puede medir si sirve; la lista de tirones del informe dirá cuál es y en qué función.