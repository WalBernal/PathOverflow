# Jugabilidad en lo abierto: tabla de partida (T283)

Cómo se juega hoy una zona generada con el dedo, medido, para comparar lo que cambien T284-T286.

## Cómo se mide

`tools/play_mobile.tscn`, el piloto táctil: juega solo con toques simulados (joystick, botones de habilidad, esquiva,
pociones y «usar»), con la interfaz y el renderizador de celular.

```
Godot_v4.7.2-stable_win64_console.exe --rendering-method mobile --path . res://tools/play_mobile.tscn -- zonas=zona1,zona2 jugadores=1,4 segundos=240 sin_capturas
```

- **Va a la salida** (la más lejana de la entrada), por el camino de la rejilla, y pelea lo que se le cruza a menos de 380 px
  y no está detrás de una pared. Si lleva 10 s con un enemigo que no cae, lo deja 30 s.
- **Si muere, reaparece en el campamento y vuelve a entrar** en la misma instancia, como el juego.
- **Personaje**: guerrero un nivel por encima de la zona, con el arma de su clase y una pieza mágica de su nivel en cada
  ranura, y las placas de habilidad a mitad de nivel. **Sin pasivas repartidas y con solo sus tres habilidades iniciales**:
  va más flojo que un jugador de verdad, y más cuanto más avanzado el acto.
- **Semilla fija** por zona: el mismo mapa en cada pasada. El combate no es determinista: **de una pasada a otra las cifras
  bailan** (en dos tablas seguidas, zona1 pasó de «no llegó» a 184 s y zona2 de 6 muertes a 5). Sirve para ver cambios
  grandes, no de un 10 %.
- No es una mano: no esquiva los avisos, no elige a quién pegar, no huye. Lo que mide es **cuánta presión recibe alguien que
  juega mal**, que es justo lo que agobia.

En `run_checks` entra como `piloto` (zona1, 75 s con `-Rapida`; zona1 y zona2 con mapa de 4, 240 s sin ella), con topes
anchos: 6 muertes, 4 atascos, 40 fps de media y un avance mínimo (2.500 px andados y 10 bajas). **La salida no se exige
todavía**: hoy llega la mitad de las veces.

## Tabla de partida (12-11-2026, versión 6.3.0)

Cuatro minutos por zona como mucho. «Sin pelea»: parte del tiempo sin ningún enemigo a 700 px.

| Zona | Mapa | Plantilla | Enemigos | Salida | Muertes | Bajas | Sin pelea | Atascos | Máx. en pantalla | Máx. a 300 px | FPS |
|---|---|---|---|---|---|---|---|---|---|---|---|
| zona1 (acto I, nivel 2) | 1 j. | cueva | 129 | 184 s | 1 | 90 | 5 % | 2 | 21 | 13 | 280 |
| zona2 (acto I, nivel 4) | 1 j. | plaza | 225 | no llegó | 5 | 115 | 28 % | 11 | 62 | 56 | 206 |
| zona3 (acto I, nivel 6) | 1 j. | plaza | 250 | 148 s | 2 | 159 | 7 % | 4 | 29 | 20 | 154 |
| bus (acto II) | 1 j. | plaza | 358 | 145 s | 19 | 83 | 0 % | 0 | 55 | 34 | 86 |
| zona1 | 4 j. | cueva | 221 | no llegó | 1 | 111 | 1 % | 3 | 26 | 19 | 272 |
| zona2 | 4 j. | salas | 167 | 159 s | 1 | 118 | 12 % | 0 | 23 | 18 | 235 |
| zona3 | 4 j. | plaza | 333 | 230 s | 2 | 155 | 7 % | 3 | 34 | 23 | 133 |
| bus | 4 j. | plaza | 443 | no llegó | 12 | 129 | 10 % | 3 | 38 | 28 | 121 |

(El mapa de 4 jugadores se juega aquí con uno solo: mide el mapa, no el grupo.)

## Lo que dice

1. **Casi nunca hay calma**: salvo en zona2, menos del 12 % del tiempo sin un enemigo a 700 px, y rachas de 2 a 10 s. La
   meta de T286 es entre un 15 y un 35 %.
2. **La presión llega en bloque**: de 13 a 56 enemigos a menos de 300 px del jugador a la vez. Con 20 o más encima, el
   piloto cae. Es lo que ataca T284.
3. **La plaza abierta es la peor plantilla**: las muertes y las multitudes mayores salen ahí; la cueva y las salas, con sus
   paredes, dosifican.
4. **El acto II (`bus`) está fuera de escala** para este personaje: 12-19 muertes. Parte es que el piloto va sin pasivas y
   con tres habilidades; no se sabe cuánta. No tocar el equilibrio del acto II por esta cifra sola.
5. **Atascos**: de 0 a 4 por zona, salvo zona2 con mapa de 1 (11). Son del piloto persiguiendo a alguien que no alcanza,
   no pasos estrechos; aun así, 11 merece mirarse en T286.
6. **Llega a la salida la mitad de las veces** en cuatro minutos, tras matar entre el 35 y el 70 % de la zona por el camino.
7. Los FPS de esta tabla son del portátil; bajan a 86-121 en `bus` con 55 enemigos en pantalla.

## Metas para T284-T286 (con el mismo piloto)

| | Hoy | Meta |
|---|---|---|
| Muertes en zona1-zona3 (acto I), 4 min | 1 a 5 | 0 a 2 |
| Enemigos a 300 px a la vez (máximo) | 13 a 56 | ≤ 15 |
| Tiempo sin pelea | 1 a 12 % (28 % en una) | 15 a 35 % |
| Llega a la salida en 4 min | 5 de 8 | 8 de 8 |

## Tras T284 (12-11-2026): manadas que despiertan y ataques por turnos

En las zonas generadas de la historia (no en oleadas, incidentes ni arenas de jefe):

- **Las manadas duermen**: la población de la zona no te persigue hasta que te ve a 320 px, la hieren o la avisa un vecino
  de su manada (a 230 px, con 0,35 s de retraso; el aviso no se encadena). Antes, todo lo que estuviera a 850 px iba a por
  ti. Los únicos, y lo que aparece después (emboscadas, invocados, pruebas de estrés), nacen despiertos.
- **Turnos**: de los enemigos normales, como mucho 3 golpes cuerpo a cuerpo por intervalo de ataque (1,2 s) a cada jugador,
  3 disparos empezando a prepararse cada 0,8 s y 2 embestidas, golpes de área o conos cada segundo. Los élites y los únicos
  no esperan turno. La vida y el daño de cada enemigo no cambian.

Comparación limpia: zona2 y zona3 con mapa de 1 jugador, los mismos mapas, 150 s, tres pasadas de cada caso
(`sin_reglas` en el piloto apaga las dos cosas).

| En 6 pasadas | Sin las reglas | Primer ajuste (ver a 430 px, 4 golpes) | **Ajuste final** |
|---|---|---|---|
| Muertes | 7 | 5 | **2** |
| Daño lanzado al jugador | 10.847 | 10.186 (−6 %) | **8.743 (−19 %)** |
| Enemigos a 300 px a la vez (media del máximo) | 18,8 | 19,0 | **13,5 (−28 %)** |
| Llega a la salida | 1 de 6 | 1 de 6 | 2 de 6 |
| Bajas | 588 | 484 | 438 (−26 %) |

- **El primer ajuste no hacía nada medible** (estaba dentro del ruido): con la densidad actual, ver a 430 px despierta a
  las mismas manadas que antes te llegaban. Se dejó escrito para no repetirlo.
- De dónde viene el daño (sin contar charcos ni peligros del suelo): cuerpo a cuerpo y embestidas se reparten casi todo;
  los proyectiles, un 2-11 %. El piloto no esquiva los avisos: a una persona las embestidas le pesan menos.
- **Lo que cuesta**: se mata un 26 % menos en el mismo tiempo (hay que ir a por las manadas en vez de esperarlas), así que
  la experiencia por minuto baja algo.
- Son seis pasadas por caso: la dirección es clara en las tres medidas, las cifras exactas no.
- Sigue sin cumplirse la meta de «15 enemigos encima como mucho» en la plaza (máximos de 10 a 17) ni la de llegar siempre
  a la salida: es lo que queda para T286.
## Tras T286 (12-11-2026): claros de calma y encuentros grandes

En los mapas anchos con 10 manadas o más:

- **Claros de calma**: de 2 a 6 por zona (uno por cada 2.400 × 2.400 px), sin manadas a 600 px de su centro.
- **Encuentros**: 2 por zona, lejos de la entrada (más de 1.400 px) y entre sí: una manada con dos más pegadas y un élite al
  frente siempre. Al tenerlo a 620 px sale el aviso «Un nido: varias manadas juntas, con su élite».
- Para no subir la presión, hay un 12 % menos de manadas sueltas y las de los encuentros salen de ese cupo: en total, de 731
  a 641 manadas en las 39 zonas (×0,77 por celda respecto a antes de los mapas anchos).

Mismos mapas (zona2 y zona3, 150 s), antes y después de T286, las dos ya con T284:

| | Antes de T286 (6 pasadas) | Después (6 pasadas) |
|---|---|---|
| Tiempo sin ningún enemigo a 700 px | 2 % de media (0 a 4) | 5 % de media (0 a 12) |
| Racha más larga sin enemigos | 0,2 a 2,5 s | 0 a 9,2 s |
| Enemigos a 300 px a la vez (media del máximo) | 18 | 15 |
| Muertes | 3 | 3 |
| Enemigos por zona | 216 a 264 | 189 a 227 |

- **La meta del 15-35 % «sin pelea» no se cumple con la medida original** (ningún enemigo a 700 px): un 5 %.
- Con la medida que añadí después, **tiempo sin nadie despierto a 700 px** (los dormidos de T284 se ven pero no presionan):
  59, 18, 16 y 13 % en cuatro pasadas. Eso sí cae en la franja, pero **no tengo esa medida de antes de T286**, así que no sé
  cuánto es de esta tarea y cuánto de T284.
- El efecto de los claros en el piloto es pequeño porque va en línea recta a la salida y los claros caen donde caen. Lo que
  no mide el piloto: si con la mano se nota el respiro y si el encuentro grande se siente como un momento.
- El piloto sigue sin llegar siempre a la salida en 150 s (2 de 6 antes, 1 de 6 después, 2 de 4 en la última tanda).