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
