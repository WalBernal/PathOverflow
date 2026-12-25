# Prueba · versión 6.5.1 (T319-T320)

Solo arreglos sobre la 6.5.0: no cambia el balance, ni las partidas, ni nada de la v7.
Abajo a la derecha del título debe decir **v6.5.1**. **Los dos en la 6.5.1** para jugar en grupo.

## Qué arregla
- **En Windows el juego se cerraba solo al arrancar**, más o menos 1 de cada 4 veces en el PC de pruebas, por la voz de Windows
  integrada en Godot. Ahora está apagada en Windows; el narrador habla igual, con su proceso aparte.
- **El HUD desaparecía después de una escena** (vida, habilidades, minimapa) y no volvía (T319).
- **El cuadro de diálogo de las escenas salía pegado a la esquina** de arriba a la izquierda (T319).
- **F1-F4 eran trucos activos en la versión publicada**: oleada, limpiar enemigos, jefe y botín. Ya no funcionan en
  ninguna exportación, ni en el `.exe` ni en el APK (T320).
- La línea de FPS viene apagada. Se enciende en Pausa → Gráficos.

## 1. Escenas
- [ ] Personaje nuevo: deja acabar la escena de llegada al campamento. **El HUD vuelve** al terminar.
- [ ] Otra vez, tocando «Saltar escena»: también vuelve.
- [ ] El cuadro de diálogo sale **abajo y centrado** en todas las líneas, también en las largas.

## 2. Trucos (PC, o celular con teclado)
- [ ] En partida, F1, F2, F3 y F4 no hacen nada.

## 3. Partidas
- [ ] Instala encima de la 6.5.0: tus personajes siguen ahí.
