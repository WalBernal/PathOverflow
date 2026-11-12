# Jugar por internet: cómo se conectan (T262) 🛑

> **Decidido por el usuario (11-11-2026): opción A, repetidor propio, alojado en Render** (ya tiene cuenta).
> Lo que sigue se deja como estaba para que se vea por qué.

## El problema

En la 5.3 el anfitrión abre un puerto en su equipo y los invitados se conectan a él. En la misma wifi funciona. Por
internet no: el router de casa no deja entrar conexiones, y en datos móviles la operadora ni siquiera te da una
dirección propia. Hay tres formas de resolverlo.

## Las opciones

| | A. Repetidor propio **← recomendado** | B. Conexión directa (WebRTC) | C. Tiempo real de Supabase |
|---|---|---|---|
| Cómo va | Todos se conectan **hacia fuera** a un programa pequeño en internet, que reenvía lo que dice cada uno a los demás de su sala | Los juegos intentan hablarse directamente «perforando» los routers, con un servidor que los presenta | El «Realtime» del proyecto de Supabase que ya tienes hace de repetidor |
| ¿Funciona en datos móviles? | **Sí, siempre**: es como abrir una página web | A veces. Con muchas operadoras no se puede perforar y hace falta… un repetidor de todos modos (TURN) | Sí |
| Hay que tocar el router | No | No | No |
| Lo que hay que montar | Un programa de 170 líneas (ya escrito: `tools/repetidor/servidor.js`) en un alojamiento | Una extensión nativa en el APK y en Windows, un servidor de presentación **y** un repetidor de reserva | Nada nuevo |
| Retraso añadido | El viaje pasa por el repetidor: algunas decenas de milisegundos si está en tu región (es una estimación: no está medido) | Ninguno cuando conecta directo | Parecido a A, pero cada mensaje va envuelto en texto (más grande y más lento) |
| Límites | Los que yo ponga (4 por sala, 256 KB/s por conexión) | — | En el plan gratis: 100 mensajes por segundo **en todo el proyecto** y, según varias fuentes, 2 millones al mes: una partida de 2 gasta unos 40 por segundo, así que daría para unas 14 horas al mes entre todos los jugadores |
| Si se cae | Se corta la partida en curso (cada invitado conserva lo ganado, como en la 5.3); al volver, se crea otra sala | Igual, y además falla distinto según la red de cada uno: difícil de diagnosticar | Igual; y si te pasas de cuota, Supabase puede suspender el tiempo real del proyecto (que también lleva tus cuentas) |
| Coste | **Gratis o unos 2 USD al mes** (abajo) | El del servidor de presentación + el del repetidor de reserva | Gratis hasta el límite; después, el plan de pago de Supabase (25 USD al mes) |
| Trabajo que queda | Poco: la parte del juego ya funciona (prototipo de esta tarea) | Mucho, y arriesgado en Android | Medio, y con un techo bajo |

**Recomendación: A, el repetidor propio.** Es lo único que funciona igual en todas las redes, es lo más barato de
mantener y ya está probado de punta a punta (abajo). B solo ahorra unos milisegundos y a cambio hay que mantener lo
mismo que en A más una pieza nativa. C parece gratis pero mezcla el juego en línea con las cuentas y se queda corto
enseguida.

## Dónde alojar el repetidor

Es un programa de Node sin dependencias. Precios mirados el 11-11-2026 (confírmalos al crear la cuenta: cambian).

| | Coste | Lo bueno | Lo malo |
|---|---|---|---|
| **Render, plan gratis** **← para empezar** | 0 | Se despliega desde un repositorio de GitHub con unos pocos clics (si pide tarjeta o no, no lo he comprobado) | Se duerme tras 15 minutos sin tráfico y tarda **alrededor de un minuto en despertar** (el juego lo despertaría al abrir «Jugar con alguien»). 750 horas al mes. Render puede reiniciarlo cuando quiera: la partida en curso se cortaría |
| **Fly.io, máquina más pequeña** | unos 2,2 USD al mes | Siempre encendido; eliges la región más cercana a donde jugáis | Pide tarjeta. Se despliega con una herramienta de línea de comandos |
| Cloudflare Workers + Durable Objects | 0 en el plan gratis (con límites diarios) | Sin esperas y cerca de cada jugador | Habría que reescribir el repetidor a su manera (unas horas); los límites del plan gratis son más difíciles de prever |
| Un servidor virtual (VPS) | 4 a 6 USD al mes | Control total | Hay que administrarlo (actualizaciones, certificado) |

**Recomendación: empezar con Render gratis** para la prueba y la 5.4, y pasar a Fly.io si el minuto de espera al
despertar molesta. El cambio es solo una dirección en un archivo de configuración del juego.

Consumo: en la prueba, una partida de dos gasta **1,4 KB/s por invitado** en oleadas normales (unos 5 MB por hora); el
peor caso medido en la 5.3 son 20 KB/s por invitado con 150 enemigos. Cualquiera de los alojamientos lo aguanta de sobra.

## Lo que ya está probado

Prototipo de esta tarea:
- `tools/repetidor/servidor.js`: salas con código, el anfitrión es el 1, hasta 4 por sala, avisa de quién entra y
  quién sale, cierra la sala si se va el anfitrión, corta a quien manda demasiado o se queda callado un minuto. No
  entiende ni guarda nada de la partida.
- `scripts/net/relay_peer.gd` y `NetSession.host_relay()` / `join_relay()`: el juego se conecta al repetidor en vez de
  directamente; para el resto del juego no cambia nada.
- **Prueba:** `tools/prueba_dos_juegos.ps1 -Repetidor` arranca el repetidor en este PC y dos juegos de verdad que se
  conectan **solo a través de él**. Resultado (11-11-2026): el Incidente cooperativo entero —sala de espera, oleada 4,
  47 bajas, 56 habilidades del invitado ejecutadas, 47 premios, caer y reanimar, informe de equipo y la caída del
  anfitrión—, igual que con la conexión directa.

**Lo que no se ha podido probar:** lo que pide la tarea de verdad, el PC por cable y el celular por datos móviles a
través de un repetidor en internet. Para eso hace falta el alojamiento (lo de abajo). El prototipo va sin cifrar
(`ws://`) en local; en internet irá cifrado (`wss://`), que es lo que dan Render y Fly.io sin hacer nada.

## Lo que falta para la 5.4 (T263 en adelante)

- La pantalla: «Crear partida» da un código corto («KERNEL-42»), «Unirse» lo pide.
- Que el repetidor solo deje entrar a quien tenga sesión iniciada con su cuenta (para poder cortar a quien moleste).
- Indicador de calidad de conexión y aviso cuando la red no da para jugar.
- Despertar al repetidor al abrir la pantalla, y decirlo («Despertando el servidor…»).

## Lo que tendrías que hacer tú (si eliges A con Render)

1. Crear una cuenta en render.com (gratis, se puede entrar con GitHub).
2. «New → Web Service», elegir el repositorio donde esté `tools/repetidor/` (te digo cuál y lo dejo preparado),
   entorno «Node», orden de arranque `node tools/repetidor/servidor.js`, plan «Free».
3. Pasarme la dirección que te dé Render (algo como `https://path-overflow-xxxx.onrender.com`). No es un secreto.

Yo no creo cuentas ni escribo contraseñas: esos pasos son tuyos. Con la dirección, hago la prueba pequeña (tu PC por
cable y tu celular por datos) y sigo con T263.

## Qué necesito que decidas

1. **Cómo se conectan:** (A) repetidor propio **← recomendado** · (B) conexión directa · (C) Supabase.
2. Si es A, **dónde:** Render gratis **← recomendado para empezar** · Fly.io (unos 2 USD al mes) · otro.

Fuentes de los precios y límites: [Render, plan gratis](https://render.com/docs/free) y
[su aviso sobre WebSockets](https://render-web.onrender.com/changelog/free-web-services-now-remain-active-while-receiving-websocket-messages),
[Fly.io, precios](https://fly.io/docs/about/pricing/), [Cloudflare Durable Objects, precios](https://developers.cloudflare.com/durable-objects/platform/pricing),
[Supabase Realtime, límites](https://supabase.com/docs/guides/realtime/limits). El límite mensual de mensajes de
Supabase (2 millones) sale de guías de terceros, no de su página oficial: es el dato menos seguro de esta tabla.
