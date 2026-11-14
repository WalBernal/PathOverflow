# Prueba · versión 6.5 (T288-T293)

APK: release `v6.5.0` de WalBernal/PathOverflow (código 50, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v6.5**. Windows: `build/PathOverflow-Setup.exe` (o `Jugar.bat`).
**Los dos en la 6.5** para jugar en grupo.

La versión de **cómodo en la mano**: menos cosas en pantalla, el mapa para el dedo, saber adónde ir y equipar sin abrir
ventanas. Trae también los arreglos de lo que viste en la 6.4.

Lo que se probó y lo que no:

- Pruebas de lógica, toques simulados y capturas con la interfaz de celular, en el PC.
- **Nadie lo ha jugado a mano** ni en un teléfono.
- No se vieron funcionando en partida: las flechas hacia el compañero y hacia el objeto de misión, los dos botones nuevos de
  Pausa → Controles y la protección al salir de la app en grupo.
- Sigue pendiente el informe de la «Prueba de rendimiento» (`docs/prueba_celular_6.3.md`, punto 1).

## 0. Instalar
- [ ] Celular: «NUEVA VERSIÓN» → «ACTUALIZAR AHORA». PC: el instalador nuevo.

## 1. Lo que viste en la 6.4
- [ ] Personaje nuevo hasta la llegada al Campamento del Último Commit: **las bandas negras de cine ya no cortan el HUD**
      (el HUD, el minimapa y las misiones se apartan mientras dura la escena y vuelven al acabar).
- [ ] **Aída ya no tiene cara de enfado** en su primera línea («¿Otro practicante?»): las cejas suben, de sorpresa.
- [ ] Mira otros retratos con expresión (Mario contento, Root preocupado): apunta si alguna cara queda rara ahora.
- [ ] En el celular la escena dice «Toca: siguiente» y «Saltar escena» (sin «Esc» ni «Espacio»).

## 2. Menos cosas en pantalla
- [ ] Las casillas de habilidad y de poción **vacías ya no se ven** en partida. Al abrir el inventario o las habilidades,
      vuelven a verse para saber dónde cae lo que equipas.
- [ ] ¿Te despista que los botones que quedan no se recoloquen?

## 3. El mapa para el dedo
- [ ] **Toca el minimapa**: se abre el mapa grande encima del juego. Tócalo otra vez (o «X») para cerrarlo.
- [ ] Botones «+» y «−»: acercan y alejan.
- [ ] «Marca» y luego un toque en el mapa: pone una marca (o la quita si tocas una). ¿Es cómodo?
- [ ] La leyenda de abajo ya no habla de Tab, rueda ni clic derecho.

## 4. Saber adónde ir
- [ ] **La salida de la zona se ve desde que entras** en el minimapa y en el mapa (más tenue hasta que llegas). ¿Le quita gracia
      a explorar, o se agradece? (Se puede volver a como antes.)
- [ ] **Flechas en el borde de la pantalla** hacia las salidas (con su nombre), el objeto de misión y tu compañero cuando no
      se ven. ¿Ayudan o estorban? Se apagan en Pausa → «Flechas de guía».

## 5. «Es mejor»
- [ ] Recoge una pieza de equipo mejor que la que llevas: sale un aviso encima de las pociones con lo que cambia.
      **Tócalo**: se equipa y la vieja va a la mochila.
- [ ] **Apunta si recomienda algo que para tu personaje no es mejor** (decide con DPS, vida, defensas y resistencias; los
      pesos no se han afinado con builds de verdad).
- [ ] «Recogidos», al lado: lista de las últimas piezas de equipo cogidas, con ▲ en las que mejoran.

## 6. Recoger solo
- [ ] En el celular viene encendido en «mágico o más»: lo normal se queda en el suelo, lo mágico o mejor y todo lo que no es
      equipo (placas, RAM, pociones) se recoge al pasar cerca. Se cambia en Pausa → Controles.
- [ ] Con la mochila llena sale un aviso (como mucho cada 20 s).

## 7. Comodidades
- [ ] Pausa → Controles → **Poción de vida automática** (25, 35 o 50 %): bebe sola cuando la vida baja de ahí.
- [ ] Pausa → Controles → **Sensibilidad del apuntado a mano**: arrastra desde un botón de habilidad y compara.
- [ ] Pausa → Interfaz → **Texto del mundo** al 200 %: ¿se lee mejor? ¿Se pisa?
- [ ] En grupo: sal de la app un momento (botón de inicio) y vuelve. Tu personaje queda protegido unos segundos y el otro
      ve «(sale un momento de la app)» en el chat.

## Lo que esta versión todavía no hace
- El mapa no se pellizca ni se arrastra: se acerca con «+» y «−» y va centrado en ti.
- El tamaño de la interfaz sigue con tope en 160 %.
- «Es mejor» no compara placas ni RAM.
