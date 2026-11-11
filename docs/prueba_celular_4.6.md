# Prueba en el celular · versión 4.6 (T233-T235)

> **4.6.1.** En la 4.5 y la 4.6 el panel se quedaba en «DAR PERMISO» aunque el permiso ya estuviera dado. Está arreglado en
> la 4.6.1, pero las versiones ya instaladas tienen el fallo: **a la 4.6.1 se pasa una última vez por el navegador**
> (descargar el APK de la release y abrirlo). La actualización desde el juego se prueba con la versión siguiente.
> Además, en la 4.6.1:
> - [ ] El título tiene «Continuar», «Entrar», «Opciones» y «Salir». Tocar el fondo o subir y bajar el volumen no hace nada.
> - [ ] «Opciones»: los cuatro volúmenes, «Interfaz» y «Buscar actualizaciones» funcionan; se cierra con ✕, «Cerrar» y Atrás.
> - [ ] «Salir» pregunta antes de cerrar.
> - [ ] En la lista de personajes, «◀ Inicio» y el botón Atrás vuelven al título.

APK: release `v4.6.0` de WalBernal/PathOverflow (código 37, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v4.6**. Windows: `build/PathOverflow-Setup.exe`.

## 1. La actualización desde el juego (lo más importante: es la primera vez que se usa de verdad)

Con la **4.5** instalada y con conexión:
- [ ] En el título aparece el panel «NUEVA VERSIÓN · v4.6 ya está aquí» abajo a la derecha, con brillo y la flecha que rebota.
- [ ] «ACTUALIZAR AHORA» descarga con barra y «X de Y MB». Tocar fuera del panel no saca del título mientras descarga.
- [ ] Al terminar, el panel explica el permiso y muestra «DAR PERMISO». ¿Abre directamente el ajuste «Permitir de esta fuente» de Path Overflow?
- [ ] Al activarlo y volver al juego, ¿sale solo el aviso de Android «¿Quieres actualizar esta app?»? (Si no sale, tocar «INSTALAR».)
- [ ] Se instala, abre en la v4.6 y las partidas siguen ahí.

Si algo de esto falla, apunta **en qué paso** y qué se ve en pantalla: se arregla antes de seguir con el roadmap.
Si todavía tienes la 4.4, el paso a la 4.6 es el de siempre (navegador); lo nuevo se verá en la siguiente versión.

## 2. Avisos de borrar y salir (T233)
- [ ] Lista de personajes → «Borrar»: tarjeta grande con el personaje, «Mejor no» en turquesa y «Borrar para siempre» en rojo.
- [ ] Los dos botones se aciertan bien con el dedo. Tocar fuera del aviso o el botón Atrás = no se borra nada.
- [ ] «Borrar para siempre» borra al personaje que se preguntó.
- [ ] Botón Atrás en el título y en la lista de personajes: «¿Salir del juego?» con el mismo estilo; «Seguir jugando» vuelve y «Salir» cierra.
- [ ] Con la interfaz al 140 % y al 160 % el aviso sigue entero dentro de la pantalla.

## 3. Ventanas de la pausa (T234)
Pausa → cada una de: Logros, Récords, Controles, Deuda técnica, Archivos. En el campamento: Atlas (antena) y mesa de crafteo (Mario).
- [ ] Todas con la tarjeta del juego, la ✕ grande arriba y «Cerrar» abajo. Ninguna con marco gris del sistema.
- [ ] Ninguna se sale de la pantalla; las largas (Controles, Récords) se desplazan con el dedo.
- [ ] Se cierran con la ✕, con «Cerrar» y con el botón Atrás (sin cerrar también la pausa).
- [ ] Controles: los botones de disposición, tamaño y mano funcionan; «Editar disposición» abre el editor.
- [ ] Logros: los desplegables de cosméticos se abren y eligen bien.
- [ ] Habilidades (K) → «Comparar» y «Construcciones»: mismas ventanas; en Construcciones se puede escribir el nombre y guardar.

## 4. En PC
- [ ] Controles: reasignar una tecla (clic en la tecla, pulsar la nueva) y cancelar con Esc sin que se cierre la ventana.
- [ ] Esc cierra la ventana de arriba y no la pausa de detrás.
- [ ] El panel de actualización dice «DESCARGAR» y abre la página de la última versión.
