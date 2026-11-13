# Prueba · versión 6.4 (T283-T287)

APK: release `v6.4.0` de WalBernal/PathOverflow (código 49, misma clave de siempre: se instala encima sin perder partidas).
Abajo a la derecha del título debe decir **v6.4**. Windows: `build/PathOverflow-Setup.exe` (o `Jugar.bat`).
**Los dos en la 6.4** para jugar en grupo.

La versión de **pelear en lo abierto**: que los mapas anchos no agobien y que la multitud se entienda. Todo aplica solo a las
zonas generadas de la historia; las oleadas, los incidentes y las arenas de jefe siguen como estaban.

Lo que se probó y lo que no:

- Un piloto que juega con toques simulados, en los mismos mapas, con y sin los cambios: de 7 a 2 muertes en seis pasadas, un
  19 % menos de daño recibido y un 28 % menos de enemigos encima a la vez. El detalle, en `docs/jugabilidad.md`.
- El piloto no esquiva ni elige a quién pegar, y son pocas pasadas: la dirección es de fiar, las cifras no.
- **Nadie lo ha jugado a mano.** Esta versión cambia cómo se siente el combate más que ninguna otra: lo que importa es lo
  que notes tú.
- Sigue pendiente el informe de la «Prueba de rendimiento» de la 6.3 en el teléfono (`docs/prueba_celular_6.3.md`, punto 1).

## 0. Instalar
- [ ] Celular: «NUEVA VERSIÓN» → «ACTUALIZAR AHORA». PC: el instalador nuevo.
- [ ] Si no pasaste la prueba de rendimiento de la 6.3, pásala ahora (Pausa → «Prueba de rendimiento») y manda el informe.

## 1. Las manadas duermen
Los enemigos de la zona ya no te persiguen desde lejos: esperan a verte de cerca (unos 320 px, menos de un cuarto de
pantalla), a recibir un golpe o a que los avise uno de su manada.
- [ ] Acércate despacio a una manada: **¿se siente bien el momento en que despiertan, o parecen tontos por no reaccionar antes?**
- [ ] Dispara o lanza algo desde lejos a uno: debe despertar y venir, y avisar a los que tiene al lado.
- [ ] ¿Alguna manada se queda quieta mientras matas a la de al lado, a la vista? Apunta si queda raro.
- [ ] Las emboscadas, los invocados y los jefes deben ir a por ti desde el principio, como siempre.
- [ ] **¿Se ha vuelto demasiado fácil?** ¿O aburrido, porque hay que ir a buscar a cada manada?

## 2. Pegan por turnos
Cuando te rodean muchos enemigos normales, no pegan todos a la vez: tres golpes cuerpo a cuerpo por turno, y como mucho dos
embestidas o golpes de área preparándose a la vez. Los élites no esperan.
- [ ] Déjate rodear por diez o más: **¿se nota que sobrevives más? ¿Se nota artificial (enemigos pegados que no hacen nada)?**
- [ ] Los avisos rojos de embestidas y golpes de área: ahora deberían salir de dos en dos y dar tiempo a esquivar.

## 3. Se ve al personaje y lo que importa
- [ ] Rodeado por seis o más: sale un **aro claro a tus pies y una flecha sobre la cabeza**. ¿Ayuda? ¿Molesta?
- [ ] El botín que cae encima de tu personaje se ve atenuado mientras estás rodeado; al tocarlo o al despejar, vuelve.
- [ ] El aviso de ataque que va a pegar ya se pone más fuerte y naranja. **¿Se entiende qué te va a dar?**
- [ ] Los nombres de los élites: como mucho seis a la vez y sin pisarse. Solo habla un enemigo a la vez.
- [ ] Con muchísimos enemigos encima los números de daño todavía tapan al personaje: apunta si te pierdes.

## 4. Ritmo de la zona
- [ ] **¿Hay respiros?** Cada zona tiene ahora unos claros sin manadas. Apunta si los notas o si sigue siendo pelea continua.
- [ ] **Los nidos**: dos por zona, lejos de la entrada. Tres manadas juntas con un élite, con el aviso «Un nido: varias
      manadas juntas, con su élite». ¿Se sienten como un momento, o como un atasco?
- [ ] ¿Cuánto tardas en dar con la salida? ¿Se hace largo?
- [ ] ¿Subes de nivel más despacio que antes? (Hay menos enemigos por zona y se mata más despacio.)

## 5. En grupo
- [ ] Los dos veis las mismas manadas dormidas y despertando a la vez.
- [ ] Rodeados cada uno por su lado: los turnos son por jugador.

## Lo que esta versión todavía no hace
- Los que esperan turno no rodean ni amagan: esperan pegados.
- El mapa grande en táctil sigue con la leyenda de teclado, las casillas vacías siguen en pantalla y la salida no se marca
  desde que entras: es la 6.5.
- Si la distancia a la que te ven (320 px) o los turnos (3 golpes) no te convencen, son dos números: dímelo y se ajustan.
