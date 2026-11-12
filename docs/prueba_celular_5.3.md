# Prueba · versión 5.3 (T254-T261)

APK: release `v5.3.0` de WalBernal/PathOverflow (código 42, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v5.3**. Windows: `build/PathOverflow-Setup.exe` (o `Jugar.bat`).

Primera versión en la que **se pelea juntos**: el banco de oleadas de Aída, de 2 a 4 jugadores en la misma wifi.
Todo se probó con dos juegos en el mismo PC y con pilotos automáticos. **Nadie lo ha jugado a mano y nunca entre dos
dispositivos de verdad**: esta prueba es la primera. Apunta lo raro tal cual sale, y sobre todo **cómo se siente**
(si los enemigos van a saltos, si tu golpe tarda en notarse, si el compañero se ve donde está).

El PC y el celular tienen que estar en la **misma wifi** y los dos en la **5.3**. Si todavía no probaste la 5.2,
empieza por el punto 1 de `docs/prueba_celular_5.2.md` (encontrarse): sin eso, nada de aquí funciona.

## 0. Instalar
- [ ] Celular: «NUEVA VERSIÓN» → «ACTUALIZAR AHORA» (si Samsung lo bloquea: Bloqueador automático → apagar → «INSTALAR»).
- [ ] PC: al crear la partida, si Windows pregunta por el cortafuegos: **Permitir** (redes privadas).

## 1. Entrar al banco de oleadas juntos
- [ ] PC: «Jugar con alguien» → «CREAR PARTIDA». Celular: «Unirse». Los dos, con un personaje, al campamento.
- [ ] PC (anfitrión): habla con Aída → banco de oleadas.
- [ ] Celular: **entra solo** en la misma arena (sale «… abrió el banco de oleadas: entras con el grupo»).
- [ ] La arena es la misma en los dos (mismas paredes, mismo sitio del portal).
- [ ] En los dos sale «2 jugadores: +70 % de vida enemiga y +25 % de enemigos».

## 2. Sala de espera
- [ ] En los dos aparece «SALA DE ESPERA» con los dos nombres. Nadie ataca todavía.
- [ ] Cada uno toca «LISTO»: su fila se pone verde **en las dos pantallas**. «AÚN NO» lo quita.
- [ ] Con los dos listos: «Todos listos: 3…» y empiezan las oleadas.
- [ ] Prueba también «Empezar ya (sin esperar)» en el anfitrión.
- [ ] En el celular los botones se aciertan con el dedo y la sala no tapa nada importante.

## 3. Pelear (lo más importante: cómo se siente)
- [ ] En el celular (invitado) ves a los enemigos del PC, moviéndose con suavidad, y pierden vida cuando les pegas.
- [ ] Tu personaje se mueve y lanza **al instante** en el celular (sin esperar al PC).
- [ ] En el PC ves al invitado moverse y lanzar sus habilidades, con su nombre y su barra de vida.
- [ ] En el celular ves al anfitrión lanzar las suyas (sus efectos completos).
- [ ] Arriba, en los dos: «OLEADAS · 2 · Enemigos: 5 · 0:41».
- [ ] Los golpes del compañero salen en cifras **pequeñas y grises**; los tuyos, grandes.
- [ ] Bajo el retrato del compañero (a la izquierda): su vida y su maná. Si se sale de la pantalla, una flecha en el borde.
- [ ] Abre el inventario a media pelea: el mundo **no se para** (lo avisa la primera vez).
- [ ] Apunta: ¿algún enemigo te pega «desde donde no está»? ¿Los proyectiles enemigos se ven venir?

## 4. Lo de cada uno
- [ ] Cada uno ve **su** botín en el suelo (el del otro no) y sube **su** experiencia.
- [ ] El botín respeta tu filtro. Lo que recoges en el celular se queda en el personaje del celular.

## 5. Caer y reanimar
- [ ] Deja que maten al del celular: le sale «HAS MUERTO» con «un compañero puede reanimarte…».
- [ ] En el PC: el caído sale como «core dump» con un anillo. Quédate **3 segundos a su lado**: el anillo se llena y vuelve con parte de la vida.
- [ ] Si te apartas antes, el anillo se vacía.
- [ ] Deja pasar 30 s sin ayudar: el caído vuelve a su campamento.
- [ ] Dejad caer a los dos: se acaba el intento.
- **Ojo:** lo decidido era «mantener pulsado 3 s»; se hizo «quedarse al lado 3 s», sin botón. Dime si lo prefieres con botón.

## 6. El informe y la tabla
- [ ] Al acabar (caéis los dos, o el anfitrión sale por el portal): arriba, el informe en los dos:
      `$ make incidente -j2 — 4 oleadas en 2 min 10 s`, más daño, reanimaciones, caídas y «la muerte más tonta».
- [ ] También queda en el registro (arriba a la izquierda).
- [ ] Pausa → Récords → «Este equipo»: «Tabla local · equipos (incidente cooperativo)» con vuestra marca.
- [ ] Tus récords individuales de oleadas **no** cambian por jugar en grupo.

## 7. Cuando alguien se va
- [ ] El invitado sale por el portal: vuelve a **su** campamento y en el PC desaparece. No se le vuelve a meter solo.
- [ ] El anfitrión sale por el portal: el invitado se queda en la arena vacía, con su botín, hasta que salga.
- [ ] Cierra el juego del PC a media pelea: en el celular sale «conexión perdida con el anfitrión» con lo ganado, y
      puedes recoger lo tuyo y salir por el portal. No se pierde la experiencia.

## 8. Red mala (opcional, solo PC)
- [ ] `powershell -ExecutionPolicy Bypass -File tools/dos_ventanas.ps1 -MalaRed "150,2"`: dos ventanas en el PC, con
      150 ms de retraso. Juega en las dos y compara cómo se siente con el punto 3.
- [ ] Con `-Piloto 60` juegan solas un minuto (para ver que todo arranca).

## Lo que esta versión todavía no hace
- Solo el **banco de oleadas** admite compañeros: las zonas de la historia siguen siendo de uno (llegan en la 6.0).
- Solo en la misma wifi: por internet, en la 5.4.
- Tus invocaciones las ves en tu pantalla; las de verdad pelean en el juego del anfitrión y pueden no coincidir.
- Los avisos de las habilidades de jefe mientras se cargan no se ven en el invitado (sí sus efectos al caer).
- No probado con tres o cuatro jugadores.
- Consumo: unos 1-2 KB/s por invitado en oleadas normales; hasta 20 KB/s (70 MB por hora) con 150 enemigos a la vez.
