# Prueba · versión 6.3 (T277-T282)

APK: release `v6.3.0` de WalBernal/PathOverflow (código 48, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v6.3**. Windows: `build/PathOverflow-Setup.exe` (o `Jugar.bat`).
**Los dos en la 6.3** para jugar en grupo.

La versión de la **fluidez**: que no vaya lento en el celular con muchos enemigos en pantalla.

Lo que se probó y lo que no:

- En un portátil, con el renderizador y el perfil de celular: pelear contra 60 enemigos pasó de 44 a 132 fps, y contra 150
  de 28 a 79. El detalle, en `docs/rendimiento.md`.
- **En un teléfono no se ha medido nada.** Un teléfono es varias veces más lento que ese portátil y se ahoga en otras cosas
  (el filtro de píxeles y las luces, sobre todo). Por eso lo primero de esta prueba es el informe.
- **La calidad automática no se ha visto actuar en una partida real** (en el portátil nunca va lento); solo su lógica.
- Nadie lo ha jugado a mano. Siguen pendientes las pruebas de la 5.4 a la 6.2.

## 0. Instalar
- [ ] Celular: «NUEVA VERSIÓN» → «ACTUALIZAR AHORA». PC: el instalador nuevo.

## 1. Lo primero: la prueba de rendimiento (dos minutos)
- [ ] Con el teléfono sin el cargador y sin otras apps abiertas, entra en tu partida → **Pausa** → columna de gráficos →
      **«Prueba de rendimiento»** (junto a «Contador de FPS»).
- [ ] Guarda tu partida y pelea sola con un personaje de prueba: **no toques nada** hasta que salga «Prueba de rendimiento terminada».
- [ ] Toca **«Copiar informe»** y pégalo en un mensaje (o hazle una captura si no se pega).
- [ ] «Volver al menú». Tu partida sigue como estaba.
- [ ] Si se cierra el juego o se queda parada, apunta en qué línea iba (lo dice arriba a la izquierda).

Con ese informe se sabe qué pesa en tu teléfono y se fija qué arreglar después. Sin él, lo demás es a ciegas.

## 2. Jugar con multitud
- [ ] Una zona de plaza abierta (las que más enemigos juntan), en solitario: **¿va fluido? ¿hay tirones?** Apunta dónde y,
      si puedes, con «Contador de FPS: sí» qué número marca en el peor momento.
- [ ] Lo mismo en grupo, si podéis.
- [ ] ¿El personaje responde al dedo al instante (joystick y botones)? Apunta si notas retraso y en qué momento.
- [ ] ¿Se calienta o gasta menos batería que la 6.2?

## 3. Calidad automática (Pausa → gráficos; viene encendida en el celular)
- [ ] Si en algún momento va lento, debe salir una vez el aviso «Bajo un poco los efectos para ir fluido». **Apunta si sale
      y si después va mejor.**
- [ ] ¿Notas que los efectos cambian solos de forma molesta (luces que van y vienen)? Apúntalo.
- [ ] Apágala («Calidad automática: no») y compara un rato.

## 4. Ahorro de batería
- [ ] «Ahorro de batería: sí»: el juego va a 30 FPS y con efectos mínimos. ¿Se juega bien así? ¿Se nota en el calor?

## 5. Que nada se haya roto a la vista
- [ ] **Los números de daño**: se ven igual que antes (saltan, los críticos grandes y amarillos). Apunta si salen borrosos.
- [ ] **El suelo y los bordes** de las zonas (bosque, ruinas, pantano, servidores…): apunta cualquier cosa rara (rayas,
      huecos, marcas que faltan).
- [ ] **Las manchas** que dejan los enemigos al morir siguen saliendo.
- [ ] **Los avisos rojos de ataque** con muchos enemigos: se ven más sencillos (sin el borde animado). ¿Se entienden igual?
- [ ] Los enemigos lejanos despiertan y vienen cuando te acercas, como siempre.

## Lo que esta versión todavía no hace
- No hay tope de cuántos enemigos te pegan a la vez ni multitudes más legibles: es la 6.4.
- El mapa grande en táctil sigue con la leyenda de teclado y las casillas vacías siguen en pantalla: es la 6.5.
- No se precargan efectos al entrar en una zona: se hará si tu informe enseña tirones.
