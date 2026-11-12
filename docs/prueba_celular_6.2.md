# Prueba · versión 6.2 (T274-T276)

APK: release `v6.2.0` de WalBernal/PathOverflow (código 47, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v6.2**. Windows: `build/PathOverflow-Setup.exe` (o `Jugar.bat`).
**Los dos en la 6.2**: con versiones distintas no se puede entrar en la partida del otro (y los mapas no coincidirían).

La versión de los **mapas anchos**: pasillos de 4-5 celdas (antes 2-3), salas mayores, ningún paso de menos de 4 celdas y
zonas un 15 % más grandes de lado (un 30 % con 4 jugadores). También en solitario.

Lo que se probó y lo que no:

- Las pruebas automáticas (200 mapas por plantilla y número de jugadores, dos juegos en este PC jugando la historia y un jefe).
- Una partida de 7,5 minutos de un **piloto que juega con toques simulados** con la interfaz de celular, en este PC
  (`tools/play_mobile.tscn`). No es una mano ni un teléfono.
- Esa partida enseñó que en lo abierto llegan muchos más enemigos a la vez. Por eso la 6.2 trae **un 20 % menos de manadas
  por superficie** que antes y más distancia de las manadas a las entradas y salidas. Aun así cada zona tiene más enemigos
  que en la 6.1, porque es bastante más grande.
- **Nadie lo ha jugado a mano**, ni solo ni en grupo, ni en un teléfono. Los FPS en el teléfono no están medidos.
- Siguen pendientes las pruebas de la 5.4, la 6.0 y la 6.1.

## 0. Instalar
- [ ] Celular: «NUEVA VERSIÓN» → «ACTUALIZAR AHORA». PC: el instalador nuevo.
- [ ] Si tenías una zona a medias, al volver sale con el mapa nuevo: mira que lo que dejaste en el suelo sigue a mano.

## 1. En solitario
- [ ] Una zona de cada tipo: salas con pasillos, cueva, plaza abierta y racks. **¿Se sigue sintiendo estrecho en algún sitio?** Apunta dónde.
- [ ] ¿Algún obstáculo (roca, barril, árbol) tapona un paso?
- [ ] **¿Queda vacío o se hace largo?** Apunta cuánto tardas en dar con la salida y si hay tramos de solo caminar.
- [ ] **¿Agobia?** Apunta si te llegan demasiados enemigos a la vez y en qué zona (es lo que más dudas deja).
- [ ] Al entrar en la zona: ¿tienes un momento de calma o te atacan nada más llegar?
- [ ] El minimapa y el mapa grande: ¿se leen con la zona más grande?

## 2. En grupo (las mismas zonas donde se sintió estrecho)
- [ ] Los dos por el mismo pasillo: ¿cabéis sin estorbaros? ¿Y peleando dentro?
- [ ] Los dos veis **el mismo mapa** (mismas salas, misma salida). Apunta cualquier diferencia.
- [ ] Si podéis ser 3 o 4: el mapa debe salir todavía más ancho y más grande.
- [ ] Uno entra tarde en una zona ya empezada: ve el mismo mapa que el que ya estaba.

## 3. En el celular
- [ ] **¿Va lento o a tirones cuando hay muchos enemigos en pantalla?** Apunta la zona y, si puedes, cuántos eran (Pausa → Ajustes → mostrar FPS).
- [ ] ¿Se calienta o gasta más batería que la 6.1?

## Lo que esta versión todavía no hace
- No hay tope de cuántos enemigos te persiguen a la vez: llega en la 6.4.
- No está afinado el rendimiento con multitudes en el celular: es la 6.3.
- El mapa grande, en táctil, todavía enseña la leyenda de teclado («Tab», «rueda»): se arregla en la 6.5.
