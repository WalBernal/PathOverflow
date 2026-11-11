# Cooperativo en línea · propuesta (T247)

Cómo va a ser jugar con alguien. Cada punto trae lo que hace hoy el juego, las opciones, **mi recomendación** y lo que
cuesta. Al final están las ocho decisiones juntas para responder de un tirón. Nada de las fases 51 a 57 se construye
hasta tener tu visto bueno; lo que decidas aquí cambia tareas concretas del roadmap, y lo digo en cada punto.

> **Decidido por el usuario (11-11-2026): todo lo recomendado.** Manda el anfitrión · de 2 a 4 jugadores · botín propio
> de cada uno · la historia del anfitrión, sin adelantar a quien va más atrás · +70 % de vida y +25 % de enemigos por
> jugador extra, con el mismo daño · caer y que te levanten · en grupo el mundo no se para · primero las oleadas y la
> historia al final. Las cifras de dificultad se ajustan con partidas reales en la revisión de la 5.3.

## En una frase

De 2 a 4 jugadores, entre amigos. El juego de uno de ellos (el anfitrión) es el mundo; los demás se unen. Cada uno ve
su propio botín, conserva su personaje y su progreso, y si se cae alguien la partida sigue. Primero el campamento
(verse), luego las oleadas (pelear juntos) y al final la historia entera.

---

## 1. Quién manda

**Hoy:** todo el combate vive en el juego de cada uno, con un único jugador repartido a mano por todos los gestores
(276 usos en `scripts/game/`). No hay nada de red salvo la nube.

| Opción | A favor | En contra |
|---|---|---|
| **Manda el anfitrión** (su juego simula; los demás envían lo que hacen) | Sin servidor de juego que pagar ni mantener. Un solo sitio donde pasa todo: menos errores raros | Si el anfitrión se va, la partida se acaba (hasta la 6.1). El anfitrión juega sin retraso y los demás con el suyo |
| Servidor dedicado | Nadie tiene ventaja; aguanta que cualquiera se vaya; se puede validar la clasificación | Una máquina encendida y pagada siempre. Es casi otro proyecto |
| Todos simulan lo mismo a la vez | Muy poco tráfico | Exige que el juego sea exacto al bit en PC y celular: con tanta física y azar, inviable |

**Recomendación: manda el anfitrión.** El servidor dedicado queda en «Después de la 6.1», y lo que se construya ahora
sirve igual el día que se quiera.

**El invitado no espera al anfitrión para moverse:** su personaje responde al instante en su pantalla y el anfitrión
confirma. El daño y las muertes de los enemigos sí los decide el anfitrión (se ven unas décimas después). Es lo que
hacen casi todos los ARPG en línea.

## 2. Cuántos

**Recomendación: de 2 a 4.** Con 4 ya hay que cuidar que la pantalla del celular se lea (62 habilidades con efecto
propio); más allá, el combate se vuelve ruido y el tráfico sube. El diseño se prueba con 2 hasta la 5.3 y con 4 desde
la 5.4.

## 3. De quién es el botín

**Hoy:** el botín sale al morir cada enemigo y lo recoge el único jugador, con su filtro.

| Opción | Cómo se siente |
|---|---|
| **Propio de cada uno** (cada jugador ve y recoge solo lo suyo) | Nadie se pelea por nada, nadie tiene que ser rápido, tu filtro sigue valiendo. Jugar acompañado da lo mismo que jugar solo |
| Compartido, el primero que llega | Tensión y carreras. Con amigos acaba en «para ti este, para mí el otro»; con el dedo en el celular, quien juega en PC gana siempre |
| Compartido con reparto por turnos | Justo pero lento: interrumpe el combate |

**Recomendación: propio de cada uno**, con la misma cantidad que jugando solo (no se divide). Para regalar algo a un
compañero, se suelta para él (T270, comercio). El oro y los fragmentos, igual: propios.

## 4. La historia: de quién es el progreso

**Hoy:** las misiones, los diálogos vistos, los waypoints y el mapa explorado se guardan en cada personaje.

**Recomendación:**
- Se juega **la historia del anfitrión**: sus zonas abiertas, sus misiones en curso.
- Un invitado **que va por la misma misión** también la cumple y cobra su recompensa. Si va más atrás, **no se le
  adelanta nada** (ni la misión ni los diálogos): ayuda, gana experiencia y botín, y su historia sigue donde estaba.
  Si va más adelante, tampoco pierde nada.
- Los **waypoints** que pise los gana cada uno. El **mapa explorado**, cada uno el suyo.
- Las **escenas y los diálogos con voz** se ven a la vez; «saltar» cuando lo pidan todos.
- Las **tiendas, el alijo y la mesa de crafteo** son de cada uno, también estando juntos.

Lo que cuesta: es la parte más delicada de la fase 56 (T267). Por eso la historia va la última.

## 5. Dificultad con más jugadores

**Hoy:** la vida y el número de enemigos salen de la zona y del nivel; las oleadas crecen con la oleada.

**Recomendación:** por cada jugador **además del primero**, los enemigos tienen **+70 % de vida** y hay **+25 % de
enemigos normales** (los élites y los jefes no se multiplican: ganan vida y, en la 6.0, patrones para grupo). El daño
de los enemigos **no sube**: morir de un golpe por jugar acompañado no es divertido. Con 2 jugadores: ×1,7 de vida y
×1,25 de enemigos. A la vista en pantalla al entrar («2 jugadores: +70 % de vida enemiga»).

Son cifras de salida: se ajustan con partidas reales en la revisión de la 5.3.

La **experiencia** se reparte entera a cada jugador que esté cerca (no se divide), con un recorte si su nivel está muy
por debajo del de la zona, para que no se pueda subir a alguien sin que juegue.

## 6. Morir

**Hoy:** al morir vuelves al campamento, se apunta la muerte y puede nacer un némesis.

| Opción | |
|---|---|
| **Caes y un compañero te levanta** (mantener pulsado 3 s junto a ti); si nadie lo hace en 30 s, o si caen todos, al campamento | Da juego en equipo y momentos de «te cubro» |
| Como hoy: cada uno al campamento por su cuenta | Sencillo, pero el que muere se queda fuera y tiene que volver andando |

**Recomendación: caer y levantar.** En las oleadas, si caen todos se acaba el intento. La muerte cuenta para tus
estadísticas y tu némesis igual que hoy; levantarte un compañero no la borra.

## 7. La pausa

**Hoy:** abrir el inventario, las habilidades o la pausa detiene el juego.

**Recomendación:** jugando con alguien **el mundo no se para**. Los menús se abren encima y lo que pasa detrás sigue
(con un aviso la primera vez). El «golpe congelado» de los impactos fuertes pasa a ser solo de cámara y efectos. Jugando
solo, todo sigue como hoy.

Es el cambio que más se va a notar: ordenar el inventario a media pelea dejará de ser gratis.

## 8. Trampas y la clasificación

Entre amigos y con el anfitrión mandando, quien quiera hacer trampas en su propia partida puede. **Recomendación: no
perseguirlo**, pero:
- Las **marcas hechas en grupo no van a la clasificación en línea** individual. Habrá una tabla de equipos aparte para
  el Incidente cooperativo (T260), local al principio.
- Un invitado nunca puede cambiar el personaje guardado de otro: cada juego guarda solo el suyo.
- El repetidor de internet (T263) solo deja entrar a cuentas con sesión, para poder cortar a quien moleste.

## 9. Qué se juega primero

1. **Campamento compartido** (5.2): sin enemigos, así que sale pronto y ya se ve al otro. Emotes, señales, inspeccionar.
2. **Incidente cooperativo** (5.3): las oleadas del banco de Aída, de 2 a 4. Una sola arena, sin misiones ni escenas:
   el sitio ideal para afinar el combate en red.
3. **Por internet** (5.4): código de sala y amigos.
4. **La historia** (6.0): zonas, misiones y jefes.

**Recomendación: este orden.** La alternativa (historia primero) retrasa meses el primer día que se puede pelear con
alguien.

## 10. Cómo se conectan

En la red de casa (5.2 y 5.3), el anfitrión se anuncia y aparece en una lista; no hay que escribir direcciones. Por
internet (5.4) hace falta un intermediario, y esa decisión es la T262, con su propia prueba: mi recomendación de partida
es un repetidor pequeño con códigos de sala, que funciona con datos móviles y sin tocar el router.

Una cosa que no depende de eso: **todos tienen que tener la misma versión del juego**. Al unirte, si no coincide, el
juego lo dice y ofrece actualizar. En un Samsung, eso pasa por apagar el Bloqueador automático; es el argumento más
fuerte para publicar en una tienda antes de la 5.4.

---

## Lo que esto cuesta de verdad

- La **fase 53** («el mundo admite a más de uno») es obligatoria y no trae versión: son cuatro tareas para que los
  enemigos, las habilidades y el botín dejen de dar por hecho que hay un solo jugador. Con un jugador el juego tiene que
  quedar exactamente igual.
- El riesgo mayor es **el combate en red en el celular** (T258): 62 habilidades, muchos enemigos y datos móviles. El
  objetivo es que se juegue bien con 150 ms de retraso; si no se llega, se recorta lo que viaja (menos enemigos
  sincronizados al detalle) antes que el número de jugadores.
- Nada de esto se puede probar de verdad sin **dos dispositivos**: las revisiones de la 5.2 y la 5.3 necesitan tu PC y
  tu celular en la misma wifi.

## Tus ocho decisiones

Responde con el número y la letra, o «todo lo recomendado».

1. **Quién manda:** (a) el anfitrión **← recomendado** · (b) servidor dedicado
2. **Cuántos:** (a) de 2 a 4 **← recomendado** · (b) solo 2
3. **Botín:** (a) propio de cada uno **← recomendado** · (b) compartido
4. **Historia:** (a) la del anfitrión, y a quien va más atrás no se le adelanta nada **← recomendado** · (b) todos avanzan lo que avance el anfitrión
5. **Dificultad:** (a) +70 % de vida y +25 % de enemigos por jugador extra, mismo daño **← recomendado** · (b) otra idea
6. **Morir:** (a) caer y que te levanten **← recomendado** · (b) cada uno al campamento
7. **Pausa:** (a) en grupo el mundo no se para **← recomendado** · (b) cualquiera puede pausar para todos
8. **Primer modo de combate:** (a) las oleadas, luego la historia **← recomendado** · (b) la historia primero
