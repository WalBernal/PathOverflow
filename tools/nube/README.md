# La nube de Path Overflow

Todo lo que hace falta para rehacer desde cero el proyecto de Supabase que guarda las cuentas y las partidas.
La decisión y sus porqués están en `docs/cuentas_propuesta.md`; lo que se guarda, en `docs/privacidad.md`.

## Montarlo

1. Crear un proyecto en supabase.com (la contraseña de la base de datos es de quien lo crea: no va en el juego).
2. **SQL Editor**: ejecutar `esquema.sql`. Se puede repetir sin perder datos. Crea:
   - la tabla `piezas` (una fila por personaje, alijo o clasificación de cada cuenta);
   - la regla «cada cuenta solo ve y escribe lo suyo»;
   - los topes: 2 MB por pieza y 64 piezas por cuenta;
   - la función `borrar_mi_cuenta()`, que usa el botón «Borrar mi cuenta…» del juego.
3. **SQL Editor**: ejecutar `clasificacion.sql` (después de `esquema.sql`). Crea `perfiles` (el nombre público de cada cuenta),
   `marcas` (la mejor de cada cuenta por tabla y clase, con lo imposible rechazado), la vista `clasificacion` y la función `puesto()`.
   **SQL Editor**: ejecutar `amigos.sql` (después de los dos anteriores). Crea `codigos_amigo`, `amistades`, `solicitudes`,
   `presencia` e `invitaciones`, cerradas a todo acceso directo, y las funciones `amigo_codigo`, `amigo_agregar` (pedir
   amistad con el código), `amigo_agregar_nombre` (con el nombre del personaje), `amigo_responder` (aceptar o rechazar),
   `amigo_quitar`, `amigo_bloquear`, `amigo_invitar` y `amigos_latido`, que son lo único que usa el juego. Sin él, la ventana «Amigos»
   dice que aún no están activados y todo lo demás funciona igual. Ejecutado en el proyecto el 11-11-2026. Comprobarlo:
   `godot --headless --path . -s tools/prueba_amigos.gd` (no crea cuentas; usa la sesión guardada del juego si la hay).
4. **Authentication → Sign In / Providers → Email**: «Confirm email» desactivado mientras no haya un servicio de
   correo propio (el envío incluido solo da 2 correos por hora y no deja cambiar las plantillas).
5. **API Keys**: copiar la URL y la clave **pública** a `nube.cfg` (copia de `nube.example.cfg`, fuera de git).
   El juego se niega a arrancar la nube con una clave secreta.

`prueba.sql` es la tabla de la prueba pequeña de T236 (`tools/prueba_nube.gd`). Ya no hace falta: se borra con
`drop table if exists public.prueba;`.

## Que no se pause

El plan gratuito pausa un proyecto tras una semana sin actividad. `.github/workflows/mantener_nube.yml` hace una
consulta mínima los lunes y los jueves. Para activarlo:

1. En GitHub → Settings → Secrets and variables → Actions → **Variables**, crear `NUBE_URL` y `NUBE_CLAVE_PUBLICA`.
2. Que el archivo del flujo esté en la rama principal (los flujos programados solo corren desde ahí).
3. Probarlo a mano en Actions → «Mantener la nube despierta» → Run workflow.

Si aun así se pausa, se reactiva desde la web de Supabase y los datos siguen ahí.

## Comprobar desde fuera

Sin sesión, con la clave pública, la tabla debe devolver una lista vacía y rechazar escrituras:

```
curl -H "apikey: CLAVE_PUBLICA" "https://TU-PROYECTO.supabase.co/rest/v1/piezas?select=id"
```

## Pendiente

- Servicio de correo propio, para confirmar correos, «olvidé mi contraseña» sin el límite de 2 por hora y, si se
  quiere, entrar con un código en lugar de contraseña.
