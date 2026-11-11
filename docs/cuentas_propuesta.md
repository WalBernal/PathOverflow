# Cuentas y partida en la nube · propuesta (T236)

Para decidir **qué servicio guarda las cuentas y las partidas**. Datos de los planes comprobados el 10-11-2026 en las
páginas de precios de cada servicio; conviene volver a mirarlos antes de pagar nada.

> **Decidido por el usuario (10-11-2026): Supabase, entrando con correo y contraseña.**
> Al preparar el proyecto se vio que Supabase **ya no deja editar las plantillas de correo con el envío incluido**: la de
> serie manda un enlace, no un código de seis cifras, así que el código al correo exige montar antes un servicio de
> correo propio. Se empieza con correo y contraseña, que no depende de nada más; el código se puede añadir después sin
> rehacer el resto. El proyecto es `Path-Overflow` (`https://ujhgzafaqvbesdyubidr.supabase.co`) y ya tiene la tabla
> de prueba y su regla. Lo que sigue es la comparación tal como se escribió antes de decidir; las instrucciones de la
> prueba, al final, ya están al día.

## Qué necesita el juego

- **Entrar con el correo** en el PC y en el celular, sin instalar nada más ni plugins: el juego solo sabe hacer
  peticiones por internet (`HTTPRequest`), como ya hace para buscar actualizaciones. El APK se exporta sin Gradle, así
  que quedan fuera los inicios de sesión que piden un plugin nativo (el botón de Google de Android, por ejemplo).
- **Guardar poco**: un personaje pesa entre 25 y 39 KB (medido con los 9 de este equipo), más el alijo y la
  clasificación. Una cuenta con 10 personajes no llega a 1 MB.
- **Que cada jugador solo vea lo suyo**, comprobado por el servicio y no por el juego.
- Más adelante (fases 50 a 57): clasificación en línea, lista de amigos y que el repetidor del cooperativo pueda
  comprobar que quien entra tiene cuenta.
- Que salga **gratis o casi** mientras sean pocos jugadores, y que haya salida si el servicio cambia o cierra.

## Las tres opciones

| | **Supabase** | **Firebase** | **Servidor propio** |
|---|---|---|---|
| Qué es | Base de datos Postgres con cuentas, de código abierto | Cuentas y base de datos de documentos, de Google | Un programa nuestro en una máquina alquilada |
| Plan gratuito | 2 proyectos, 500 MB de base de datos, 50 000 usuarios al mes, 5 GB de tráfico | 50 000 usuarios al mes, 1 GiB de datos, 50 000 lecturas y 20 000 escrituras al día, 10 GiB de tráfico al mes | No hay: la máquina se paga o depende de una oferta gratuita que puede cambiar |
| Pega del plan gratuito | **El proyecto se pausa tras una semana sin actividad** (se reactiva a mano y no se pierden datos) | Ninguna parecida | Mantenerlo: actualizaciones, copias de seguridad, certificados |
| Plan de pago | Desde 25 USD al mes | Por uso | Unos 5 USD al mes la máquina más pequeña |
| Entrar sin contraseña | Sí: **código de 6 cifras al correo** | Solo con un enlace que hay que abrir en el mismo dispositivo: incómodo en un juego | Habría que hacerlo |
| Correos | El envío incluido es de **2 por hora** en todo el proyecto: sirve para probar, no para jugadores. Con un servicio de correo propio el límite lo ponemos nosotros | Incluidos | Habría que contratarlo |
| Entrar con correo y contraseña | Sí | Sí | Habría que hacerlo |
| Proteger lo de cada jugador | Reglas por fila en la base de datos (SQL), que se guardan en el repositorio | Reglas propias de Firebase | Código nuestro: el sitio donde más fácil es equivocarse |
| Clasificación y amigos | Consultas SQL normales (ordenar, filtrar por clase, tu puesto) | Posible, pero las consultas con orden y filtros piden índices y más cuidado | Lo que programemos |
| Desde Godot | Peticiones REST sencillas | Peticiones REST algo más enrevesadas (los documentos van con tipos) | Las que definamos |
| Si cierra o cambia | Es Postgres: se exporta y se monta en otro sitio, o en casa | Hay que reescribir la parte de datos | Depende solo de nosotros |

## Recomendación: Supabase, con código al correo

1. **Entrar sin contraseña** es lo que mejor encaja en el celular: correo, llega un código, seis casillas. El juego no
   guarda ni ve contraseñas de nadie.
2. Lo que viene después (clasificación, amigos) son **consultas de base de datos de toda la vida**, y las reglas de
   quién ve qué quedan escritas en un archivo del repositorio (`tools/nube/`), revisables y repetibles.
3. **Tiene salida**: es Postgres. Si un día hace falta, se exporta y se lleva a otro proveedor o a un servidor propio
   sin tocar el juego más que en una dirección.

Las dos pegas, con su arreglo:

- **La pausa por inactividad.** Mientras alguien juegue con cuenta cada semana, no ocurre. Para no depender de eso, una
  tarea programada gratuita (GitHub Actions del propio repositorio) hace una consulta mínima un par de veces por
  semana. Va en T241. Si aun así se pausa, se reactiva desde la web de Supabase y los datos siguen ahí.
- **Los 2 correos por hora.** Bastan para esta prueba y para ti. Antes de la 5.0 hay que conectar un servicio de
  correo (hay varios con plan gratuito de sobra para esto); se configura en la web de Supabase, no en el juego.
  Alternativa sin correos: entrar con correo y contraseña. Es peor en el celular, pero queda como plan B.

**Cuándo elegiría otra cosa:** Firebase si lo que más pesa es que no haya ninguna pausa ni ningún servicio de correo
que configurar, aceptando contraseñas y consultas más limitadas. Servidor propio, solo cuando haga falta el
servidor dedicado del cooperativo (queda en «Después de la 6.1»): hoy sería mantener una máquina para guardar menos
de 1 MB por jugador.

## Qué se guardaría (para que lo decidas con los datos delante)

- **Correo** de la cuenta (lo guarda el servicio de cuentas, no una tabla nuestra).
- **Partidas**: una fila por personaje (el JSON que hoy está en `user://characters/`), otra para el alijo y otra para
  las marcas. Con su revisión, fecha y nombre del dispositivo (T237).
- Nada más: ni telemetría, ni contactos, ni ubicación. Borrar la cuenta borra todas sus filas (T241).

## La prueba pequeña

`tools/prueba_nube.gd` hace desde el juego, sin interfaz, lo mínimo que demuestra que esto funciona: crear una cuenta
o entrar con correo y contraseña, escribir una fila propia, leerla de vuelta y comprobar que sin sesión no se ve nada.
Usa las mismas peticiones que usará el cliente de verdad (T238).

### Lo que falta por hacer (tú)

1. ~~Crear el proyecto~~ (hecho: `Path-Overflow`) y ~~ejecutar `tools/nube/prueba.sql`~~ (hecho).
2. En la página del proyecto, **API Keys**: copia la **clave pública** (se llama *publishable* o *anon*; es la que
   está hecha para ir dentro de las apps). **Nunca la `service_role` ni la `secret`**: esas dan acceso a todo.
3. Copia `nube.example.cfg` a `nube.cfg` (está fuera de git) y pega ahí la URL del proyecto y esa clave.
4. Decide si las cuentas nuevas tienen que **confirmar el correo** (Authentication → Sign In / Providers → Email →
   «Confirm email»). Activado, cada alta manda un correo con un enlace, y el envío incluido solo da 2 por hora en todo
   el proyecto. Desactivado, la cuenta sirve al momento y no se manda nada, a cambio de que alguien pueda registrarse
   con un correo que no es suyo (en un juego, poco grave). Recomendado: **desactivado** mientras no haya servicio de
   correo propio.

### Cómo se corre

La primera vez, crea la cuenta de prueba (pide la contraseña por el teclado; usa una solo para esto):

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tools/prueba_nube.gd -- correo tu@correo.com crear
```

Las siguientes, entra con ella:

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tools/prueba_nube.gd -- correo tu@correo.com
```

Debe terminar con `PRUEBA OK`. Si falla, dice en qué paso y qué respondió el servicio. La corres tú: Claude no crea
cuentas ni escribe contraseñas en servicios de fuera.

En el celular las peticiones son las mismas que ya usa el aviso de actualización (y el APK ya lleva el permiso de
internet), así que la prueba en Android se hace con la pantalla de cuenta de T239, no con esta herramienta.

## Qué se decidió 🛑

1. **Servicio**: Supabase.
2. **Forma de entrar**: correo y contraseña (el código al correo queda para cuando haya servicio de correo propio).
3. Pendiente: pegar la clave pública en `nube.cfg`, decidir lo de confirmar el correo y correr la prueba. Con
   `PRUEBA OK` sigue T237.
