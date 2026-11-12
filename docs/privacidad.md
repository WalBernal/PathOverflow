# Tus datos en Path Overflow

Corto y sin letra pequeña. Lo mismo se lee dentro del juego, en **Cuenta → Qué se guarda**.

## Sin cuenta
El juego funciona igual y no envía nada de tu partida a ningún sitio. Lo único que sale a internet es la consulta de
si hay una versión nueva (se apaga en Opciones → «Buscar actualizaciones»).

## Con cuenta

**Qué se guarda**
- Tu **correo**, para entrar.
- Tu **partida**: los personajes, el alijo y los récords del espacio de guardado que subas, con la fecha de cada
  guardado y el nombre que le pusiste a cada dispositivo («PC de casa», «Celular»).

**Qué no**
- Tu contraseña no se guarda en el juego ni la vemos: el servicio de cuentas solo conserva una huella. En cada
  dispositivo queda la sesión abierta, cifrada, para no pedírtela cada vez.
- No se recogen contactos, ubicación, publicidad ni un historial de lo que haces.

**Amigos**
- Tu **código de amigo**, quién es tu amigo, a quién has bloqueado y las solicitudes de amistad sin contestar.
- Mientras juegas con la cuenta abierta, **qué estás haciendo ahora**: el nombre de tu personaje, dónde andas
  («Incidente, oleada 12»), el código de tu partida por internet si tienes una, y la versión del juego. Se pisa cada
  medio minuto: no queda historial. **Solo lo ven tus amigos**; nadie más sabe si estás conectado.
- **Nadie se hace amigo tuyo sin que aceptes.** Quien conoce tu código de amigo, o el nombre del personaje con el que
  jugaste por última vez, puede mandarte una solicitud: tú la aceptas, la rechazas (no se le avisa) o le bloqueas.
  Pedir amistad por nombre deja saber si existe una cuenta con ese nombre de personaje, nada más.
- Las invitaciones a una partida caducan solas a los 3 minutos.
- Las tablas no se pueden leer directamente: todo pasa por funciones que solo enseñan lo de tus amigos
  (`tools/nube/amigos.sql`).

**Dónde**
En [Supabase](https://supabase.com), el servicio de cuentas y base de datos que usa el juego. Cada cuenta solo puede
leer y escribir lo suyo: lo comprueba el servicio, no el juego (`tools/nube/esquema.sql`).

**Cómo borrarlo**
En el juego, **Cuenta → Borrar mi cuenta…**: borra la cuenta y todo lo que tiene en la nube, en el momento y sin
vuelta atrás. Lo que hay guardado en tus dispositivos se queda en ellos; para quitarlo también, borra los personajes
desde la lista o desinstala el juego.

**Cerrar sesión** solo quita la sesión de ese dispositivo: la cuenta y la nube siguen.
