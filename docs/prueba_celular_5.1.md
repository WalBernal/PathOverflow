# Prueba · versión 5.1 (T243-T248)

APK: release `v5.1.0` de WalBernal/PathOverflow (código 40, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v5.1**. Windows: `build/PathOverflow-Setup.exe` (o `Jugar.bat`).

Todo lo de esta versión se probó contra un servidor de mentira. **Esta es la primera prueba contra la nube de verdad**,
así que apunta cualquier mensaje raro tal cual sale.

## 0. Instalar en el Samsung
- [ ] Con la 5.0: panel «NUEVA VERSIÓN» → «ACTUALIZAR AHORA» → se abre el instalador de Android.
- [ ] Si sale «Aplicaciones desconocidas bloqueadas»: Ajustes → Seguridad y privacidad → Bloqueador automático → apagar,
      volver al juego y tocar «INSTALAR». (Desde la 5.1 el panel ya lo explica; en la 5.0 todavía no.)

## 1. Se sincroniza sola (lo más importante)
Con la cuenta abierta en el PC y en el celular:
- [ ] En la lista de personajes, la tarjeta de arriba a la derecha pasa de «Sincronizando…» a «**Nube ✓**».
- [ ] Juega un rato en el PC con un personaje, vuelve a la lista de personajes (o cierra el juego).
- [ ] Abre el juego en el celular: sin tocar nada, ese personaje aparece con el nivel y la zona del PC.
- [ ] Ahora al revés: juega en el celular, sal a la pantalla de inicio del teléfono; abre el PC y comprueba que llegó.
- [ ] En la pausa, abajo en «Gráficos y datos», hay un botón con el estado de la nube; al tocarlo dice cuándo fue la última vez.
- [ ] Cuenta → «Sincronizar sola: no» la apaga (la tarjeta deja de decir «Nube ✓»); «sí» la vuelve a encender.

## 2. Cambió en los dos lados
- [ ] Pon el celular en modo avión, juega con un personaje y sube un nivel.
- [ ] En el PC, juega con **el mismo** personaje y avanza algo. Vuelve a la lista de personajes (sube solo).
- [ ] Quita el modo avión en el celular y abre la lista de personajes: la tarjeta dice «**Nube: 1 conflicto**».
- [ ] Cuenta → «PARTIDA EN LA NUBE»: la fila sale en ámbar con «Elegir…».
- [ ] «Dos versiones de …»: dos tarjetas con nivel, zona, tiempo y dónde se guardó. Elige una.
- [ ] La tarjeta vuelve a «Nube ✓». Cuenta → «Copias»: la versión que no elegiste está ahí; «Restaurar» la devuelve.

## 3. Sin conexión
- [ ] En modo avión el juego abre igual de rápido y se juega normal; la tarjeta dice «Sin conexión».
- [ ] Al quitar el modo avión, en menos de un minuto pasa sola a «Nube ✓» sin tocar nada.

## 4. Borrar un personaje
- [ ] Borra en el PC un personaje que no te importe: en el celular **sigue** (no se borra solo), y no vuelve a aparecer en el PC.

## 5. Clasificación del mundo
- [ ] Pausa → Récords → pestaña «**Mundo**»: pide tu nombre público; ponlo y «Guardar».
- [ ] Juega el banco de oleadas (Aída, en el campamento) y vuelve a Récords → «Mundo»: tu marca sale, resaltada, con «Tu puesto».
- [ ] El selector cambia entre oleadas y cada jefe; «Todas las clases / Solo …» filtra.
- [ ] Sin cuenta, «Mundo» explica cómo entrar en vez de dar error.
- Las marcas de antes de la 5.1 no cuentan: solo las que hagas desde ahora.

## Lo que esta versión todavía no hace
- No hay «solo con wifi»: Godot no distingue wifi de datos. Una sincronización mueve unas decenas de KB.
- Solo viaja el espacio de guardado activo.
- Mientras juegas no se trae nada de la nube: entra al volver a la lista de personajes.
