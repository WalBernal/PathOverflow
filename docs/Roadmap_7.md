# Roadmap 7 — Path Overflow v7.0 (Rediseño Integral, Combate y Experiencia Móvil UAO)

Continúa a `docs/Roadmap_5.md` (cerrado en la versión `6.5.0`, tarea `T293`) y consolida el trabajo iniciado en la rama `feature/rediseno-v7` (`C:\Users\leinh\Path Overlow`).

Las tareas están organizadas por **Sprints** secuenciales. Dentro de cada Sprint, las tareas se ejecutan **de arriba abajo, una por una**, hasta completar el objetivo verificable del Sprint antes de pasar al siguiente.

- **Numeración:** arranca en `T294` para no colisionar con roadmaps anteriores.
- **Estados:** `[ ]` pendiente · `[~]` en curso · `[x]` hecha · `[!]` bloqueada · `🛑` punto de revisión con el usuario.
- **Tamaños:** `S` (1 sesión corta) · `M` (media sesión / 1 bloque) · `L` (grande, dividida en subtareas).
- **Pilares:**
  1. **Sensación en las manos:** cada clase, ascendencia y combo se siente distinto al jugar.
  2. **Legibilidad instantánea:** entender qué pasa (y por qué moriste) de un vistazo en celular y PC.
  3. **Fluidez 2D:** anticipación, impacto y asentamiento en héroe, enemigos y UI.
  4. **Identidad UAO / Ingeniería de Software:** sarcasmo, humor técnico y utilidad real en el aula.
  5. **Móvil primero:** usable con los pulgares, sin *drag & drop* obligatorio ni texto cortado.

---

## Base ya completada en `feature/rediseno-v7` (Sprint 0)

| Commit | Bloque | Qué ya está hecho y verificado |
|---|---|---|
| `6a09191` | Fase 1 | HUD móvil ergonómico (vitals arriba-izq., esquinas bajas libres), Z-index corregido, panel de habilidades táctil |
| `c6d16e7` | Fase 2 | Rig 2D modular `HeroSprite` a 60 fps, `WeaponPivot` 360°, estelas de tajo, suavizado de cámara y movimiento orgánico enemigo |
| `db2a226` | Fase 3 | Rediseño de ascendencias sin solapes (*Arquitecta UI / CSS*, *Líder Técnico*), armas tech iniciales, nivel 12 Full Stack, únicos y consejos UAO Mazatlán |
| `f4e0506` | Fase 4 | Árbol de pasivas táctil (*bottom sheet*, `− / + / ◎`, paneles colapsables, `★ Ruta sugerida`, ahorro de redibujo) |
| `7c53d43` | Bloque 1 | Callouts de combos elementales (`¡ROTURA!`, `¡CHOQUE TÉRMICO!`, `¡SOBRECARGA!`, `¡SUPERCONDUCTOR!`), viñeta de vida crítica, siluetas al esquivar, polvo al correr y corrección del shader `hero_tint.gdshader` |
| `3833e3b` | Bloque 2 | Inventario táctil por pestañas (`Todo` / `Equipo y Pociones` / `Bolsa grande`), `Basura auto` y fusión de RAM 3→1 (`RamFusion`) |
| `02e399f` | Bloque 3 | `⚡ Reto de Aula` (personaje efímero nv. 15), 3 incidentes UAO (`entrega_1159`, `viernes_5pm`, `wifi_campus`), 2 rutas por ascendencia (`PassivePlan.CLASS_ROUTES`) y pruebas `_test_v7_improvements` |

---

## Resumen de Sprints (v7.0)

| Sprint | Enfoque principal | Tareas | Entregable visible |
|---|---|---|---|
| **Sprint 1** | *Post-Mortem* real, háptica y audio de combate *(Punto 1)* | `T294`–`T297` | Al morir ves qué te mató + consejo práctico; combos y esquiva se sienten en vibración y sonido |
| **Sprint 2** | Ergonomía móvil total: *Safe Area*, Tienda y Crafteo *(Punto 2)* | `T298`–`T302` | Cero menús "de PC" en celular; nada tapado por el *notch* o barra de gestos |
| **Sprint 3** | Telegrafiado enemigo/jefes, partículas y `HeroSprite` 2.0 *(Punto 3)* | `T303`–`T307` | Ataques enemigos legibles antes del golpe, muertes con partículas y héroe con mano secundaria + creador unificado |
| **Sprint 4** | Contenido UAO Mazatlán, balance de ascendencias y dummy de pruebas | `T308`–`T311` | Sets universitarios, identidad visual en las 14 ascendencias, aviso de fusión RAM y mejor servidor de pruebas |
| **Sprint 5** | *Reto de Aula* 2.0 (herramienta docente UAO) | `T312`–`T314` | Semilla de clase/día compartida, modo práctica 5 min y boleta de calificación + build `PO2:` copiable |
| **Sprint 6** | Deuda técnica, limpieza de pruebas y publicación `v7.0.0` | `T315`–`T318` | Cero fugas en pruebas, código legacy saneado, validación móvil y release `v7.0.0` `🛑` |

---

## Sprint 1 — *Post-Mortem* Real, Háptica y Audio de Combate *(Punto 1)*

**Meta del sprint:** que morir enseñe algo útil (sin perder el sarcasmo) y que los combos elementales, la esquiva y la fusión de RAM tengan respuesta táctil y sonora inmediata.

### [x] T294 · Historial de daño recibido (últimos golpes) · S
**Categoría:** Feature / Combate · **Archivos:** `scripts/game/player.gd`, `scripts/game/enemy_manager.gd`
- Guardar un buffer circular con los últimos 5 eventos de daño recibidos por el jugador: `{source_name, affixes, damage_type, amount, is_crit, is_dot, time}`.
- Registrar también la fuente del daño degenerativo (sangrado, ignición, veneno) cuando remata al jugador.
- Limpiar el historial al reaparecer en campamento o cambiar de personaje.
- **Hecho cuando:** `Player` expone `recent_damage_log()` con los últimos golpes ordenados del más antiguo al letal, validado con pruebas unitarias en `tests/test_core.gd`.

### [x] T295 · Pantalla de muerte «Post-Mortem» con diagnóstico real · M
**Categoría:** Feature / UI / Humor · **Archivos:** `scripts/ui/death_dump.gd`, `scripts/ui/game_ui.gd`
- Reemplazar el *stack trace* estático de `DeathDump.text()` por un volcado dinámico que conserve la estética de terminal/excepción pero muestre:
  1. Quién te mató (nombre del enemigo/jefe y sus afijos) y el golpe letal (`-142 Frío · CRÍTICO` o `Sangrado`).
  2. Resumen de los últimos 3 impactos previos (para detectar *burst* vs desgaste).
  3. **Diagnóstico accionable automático** según el estado del personaje: resistencia baja al elemento letal (< 40 %), vida máxima baja para el nivel de zona, poción sin usar o muerte por estado alterado.
- Asegurar legibilidad en pantalla móvil (fuente escalada y sin desbordar).
- **Hecho cuando:** `DeathDump.text()` acepta los datos reales de muerte y genera diagnósticos distintos según la causa; probado en `tests/test_core.gd` y visible al morir en partida.

### [x] T296 · Háptica diferenciada y SFX para mecánicas v7 · S
**Categoría:** Game Feel / Móvil / Audio · **Archivos:** `scripts/core/haptics.gd`, `scripts/core/retro_sfx.gd`, `scripts/core/sound_map.gd`, `scripts/game/enemy_manager.gd`, `scripts/game/player.gd`, `scripts/ui/skills_panel.gd`
- Añadir nuevos patrones en `Haptics.PULSES`: `combo` (doble pulso breve para combos elementales), `dodge` (pulso ligero al esquivar) y `low_life` (latido suave con *cooldown* al cruzar < 25 % HP).
- Conectar efectos sonoros distintivos en `RetroSfx`/`SoundMap` para: activación de combo elemental (`¡ROTURA!`, `¡SOBRECARGA!`, etc.), fusión de RAM exitosa y apertura del modo `⚡ Reto de Aula`.
- **Hecho cuando:** los nuevos pulsos pasan pruebas en `tests/test_core.gd` (respetando `GAP` y ajuste de vibración) y todos los eventos disparan sonido sin errores en modo headless.

### [x] T297 · Cierre Sprint 1: pruebas y revisión de regresión · S
**Categoría:** QA · **Archivos:** `tests/test_core.gd`
- Ejecutar `tools/check_scripts.gd`, `tests/test_core.gd` y `tools/play_mobile.tscn`.
- Verificar que no haya regresiones de FPS ni solapes en el volcado de muerte táctil.
- **Hecho cuando:** los 3 chequeos salen en código `0` y el Sprint 1 queda en commits limpios.

---

## Sprint 2 — Ergonomía Móvil Total: *Safe Area*, Tienda y Crafteo *(Punto 2)*

**Meta del sprint:** eliminar los últimos rezagos de UI "solo PC" y proteger la interfaz contra *notches*, cámaras perforadas y barras de gestos en teléfonos modernos (20:9).

### [x] T298 · Soporte de *Safe Area* en HUD, controles táctiles y árbol · M
**Categoría:** UI / Móvil / Corrección · **Archivos:** `scripts/core/touch.gd`, `scripts/ui/hud.gd`, `scripts/ui/touch_controls.gd`, `scripts/ui/game_ui.gd`, `scripts/ui/passive_tree_screen.gd`
- Crear helper puro `Touch.safe_insets(viewport_size, safe_rect)` (testeable sin pantalla real) que calcule márgenes izquierdo, derecho, superior e inferior seguros en coordenadas de viewport.
- Aplicar estos márgenes a: tarjeta de vitals, barra de botones del HUD, minimapa, joystick fijo, arco de habilidades y barra superior del árbol de pasivas.
- **Hecho cuando:** en simulación de teléfono 20:9 con *notch* lateral e indicador inferior, ningún control queda recortado ni encimado, y `Touch.safe_insets()` tiene pruebas unitarias.

### [x] T299 · Tienda táctil sin *drag & drop* obligatorio · M
**Categoría:** UI / Móvil · **Archivos:** `scripts/ui/shop_panel.gd`, `scripts/ui/inventory_panel.gd`
- En modo táctil: subir celdas de `54 px` a `64 px`, organizar filtros (`Todo`, `Placas`, `RAM`, `Pociones`) en botones cómodos (`>= 44 px` de alto) y añadir botón directo **«Vender basura»** (vende en un toque todos los ítems marcados como basura con confirmación rápida y soporte de recompra).
- Permitir comprar y vender con **toque → barra de acción inferior** («Comprar · X tokens» / «Vender · +Y tokens») sin exigir arrastrar al recuadro de venta.
- **Hecho cuando:** un jugador móvil puede filtrar, comprar, vender basura y recomprar con una sola mano; verificado con pruebas lógicas y captura móvil.

### [x] T300 · Mesa de Crafteo responsiva y clara en móvil · M
**Categoría:** UI / Móvil · **Archivos:** `scripts/ui/crafting_panel.gd`
- Quitar el ancho mínimo rígido de `620 px` cuando `Touch.shown()` está activo; adaptar el contenedor al ancho disponible con `ScrollContainer` vertical cómodo.
- Agrandar `OptionButton` de ranura/afijo y botones de parches (`>= 46 px` de alto) con coste y efecto en dos líneas legibles.
- Resaltar en **verde** los afijos añadidos/mejorados y en **ámbar** los sustituidos tras cada parche, comparando el estado previo vs actual del objeto.
- **Hecho cuando:** la mesa de crafteo cabe íntegra en 960×540 / pantallas móviles escaladas sin recortar texto ni requerir scroll horizontal.

### [x] T301 · Ajuste responsivo de `BossIntro`, `CharacterCreation` y `AscendancyPanel` · M
**Categoría:** UI / Corrección · **Archivos:** `scripts/ui/boss_intro.gd`, `scripts/ui/character_creation.gd`, `scripts/ui/ascendancy_panel.gd`
- Corregir `BossIntro._draw_band()` para escalar la franja, retrato del jefe y tipografía proporcionalmente al `view.size` (evitando textos cortados en pantallas estrechas o con escala UI > 120 %).
- Revisar `CharacterCreation` y `AscendancyPanel` en modo táctil para garantizar botones `>= 44 px` y cero solapamientos en la ficha del egresado.
- **Hecho cuando:** las tres pantallas se leen completas a escala UI 100 % y 140 % en resolución móvil.

### [x] T302 · Cierre Sprint 2: pruebas y validación visual móvil · S
**Categoría:** QA · **Archivos:** `tests/test_core.gd`
- Correr `tools/check_scripts.gd`, `tests/test_core.gd` y piloto móvil verificando Tienda, Crafteo y *Safe Area*.
- **Hecho cuando:** 0 errores y capturas móviles limpias.

---

## Sprint 3 — Telegrafiado Enemigo/Jefes, Partículas y `HeroSprite` 2.0 *(Punto 3)*

**Meta del sprint:** poner la lectura visual de enemigos, jefes e impactos a la altura del nuevo rig 2D del héroe, y cerrar huecos visuales pendientes de `HeroSprite`.

### [ ] T303 · Telegrafiado de ataques enemigos y áreas de peligro progresivas · L
**Categoría:** Combate / Animación · **Archivos:** `scripts/game/enemy_manager.gd`, `scripts/game/big_fx.gd`, `scripts/game/enemy_sheet.gd`
- Añadir fase de anticipación visible en ataques pesados, embestidas y habilidades de élites/jefes: *squash & stretch* de carga + brillo de aviso en el sprite antes del impacto.
- Dibujar zonas de peligro en el suelo (círculo, cono o franja) con un **relleno interior que crece de 0 % a 100 %** sincronizado con el momento exacto del golpe, respetando el presupuesto visual cuando hay multitud (> 10 avisos simultáneos simplifican detalles como en `T279`).
- **Hecho cuando:** los ataques pesados y de jefe se pueden esquivar leyendo el suelo antes del impacto; probado en `tests/test_core.gd` y verificado sin caída de FPS en multitud.

### [ ] T304 · Partículas temáticas de impacto y muerte enemiga · M
**Categoría:** Animación / Game Feel · **Archivos:** `scripts/game/impact_fx.gd`, `scripts/game/enemy_manager.gd`
- Emitir ráfagas ligeras de partículas al morir un enemigo según su tipo y estado final: fragmentos celestes si muere congelado (*¡ROTURA!*), chispas eléctricas si estaba electrocutado, cenizas al arder, o bits/píxeles digitales por defecto.
- Aplicar tope dinámico de partículas según `GraphicsQuality` (bajo / ahorro de batería reduce la cantidad sin eliminar el feedback).
- **Hecho cuando:** morir deja un remate visual satisfactorio sin superar el límite de objetos/redibujos en `bench_zone` ni bajar de 60 FPS en el perfil móvil.

### [ ] T305 · Barra de jefe rediseñada para móvil · S
**Categoría:** UI / Combate · **Archivos:** `scripts/ui/hud.gd`
- Posicionar la barra de jefe arriba al centro respetando la *Safe Area* (sin chocar con los vitals de la esquina izquierda ni el minimapa).
- Mostrar nombre, indicador claro de fase (`Fase 1/2/3`), escudo de energía superpuesto y hasta 2 etiquetas breves de afijos o resistencias clave del jefe.
- **Hecho cuando:** en combate contra jefe en modo táctil la barra no tapa ni los vitals ni la acción central y comunica fases y escudo al instante.

### [ ] T306 · `HeroSprite` 2.0: mano secundaria, poses de hechizo y creador unificado · M
**Categoría:** Animación / Corrección · **Archivos:** `scripts/character/hero_sprite.gd`, `scripts/character/weapon_art.gd`, `scripts/ui/student_preview.gd`, `scripts/ui/character_creation.gd`
- Renderizar la **mano secundaria** (escudo, foco o arma dual) en `HeroSprite` para que el equipo equipado se refleje completo en pantalla.
- Añadir poses diferenciadas para lanzamiento de **hechizos y auras** (manos alzadas + runas/destellos sutiles con color elemental) además de los tajos cuerpo a cuerpo.
- Hacer que `StudentPreview` (usado en `CharacterCreation` y menús) utilice el mismo rig `HeroSprite` en lugar del sprite estático heredado, eliminando diferencias visuales entre el creador y el juego.
- **Hecho cuando:** el personaje muestra escudo/foco equipado, anima hechizos con identidad propia y el creador de personaje usa `HeroSprite` fluido en las 4 direcciones.

### [ ] T307 · Cierre Sprint 3: benchmark de combate y revisión visual · S
**Categoría:** QA · **Archivos:** `tests/test_core.gd`
- Ejecutar `tools/check_scripts.gd`, `tests/test_core.gd`, `tools/play_mobile.tscn` y `tools/bench_zone.tscn`.
- **Hecho cuando:** todas las pruebas en verde y piloto móvil ≥ 60 FPS sin solapes.

---

## Sprint 4 — Contenido UAO Mazatlán, Identidad de Ascendencias y Utilidad de Build

**Meta del sprint:** dar todavía más sabor UAO/Ingeniería de Software, reforzar la identidad visual de las 14 ascendencias y facilitar la experimentación de builds.

### [ ] T308 · Firma visual de las 14 ascendencias (incluyendo rediseños v7) · M
**Categoría:** Contenido / Combate / Corrección · **Archivos:** `data/ascendancy_trees.json`, `scripts/game/skill_controller.gd`, `scripts/game/player.gd`
- Auditar las 14 ascendencias para asegurar que sus nodos finales disparen un efecto visual claro en combate (ej. estela gélida de *Arquitecta de UI / CSS*, pulso táctico de aura de *Líder Técnico*, explosiones de *Ingeniero de Guardia*).
- Corregir cualquier modificador de ascendencia que hoy solo sea numérico sin feedback en pantalla.
- **Hecho cuando:** prueba automatizada valida las 14 ascendencias sin errores ni solapes y las nuevas mecánicas visuales disparan correctamente.

### [ ] T309 · 2 nuevos conjuntos (*sets*) UAO Mazatlán + lore y frases · M
**Categoría:** Contenido · **Archivos:** `scripts/items/item_database.gd`, `data/lore_notes.json`, `data/loading_tips.json`, `scripts/ui/shop_lines.gd`
- Añadir 2 conjuntos de equipo temáticos (bonos de 2 y 4 piezas):
  - **«Kit de Hackathon UAO»** (velocidad de lanzamiento/ataque, regeneración de maná por café y reducción de enfriamientos).
  - **«Equipo de Servicio Social»** (vida, resistencias elementales, hallazgo de objetos y bono de aura/compañeros).
- Agregar 4 notas de lore y 6 diálogos sarcásticos nuevos de Nacho/Aída sobre entregas, repositorios y laboratorios de cómputo.
- **Hecho cuando:** los sets se generan, equipan y aplican sus bonos de 2/4 piezas correctamente, verificados en `tests/test_core.gd`.

### [ ] T310 · Servidor de pruebas (muñeco DPS) mejorado · S
**Categoría:** Feature / UI · **Archivos:** `scripts/game/training_dummy.gd`, `scripts/ui/training_panel.gd`
- Añadir contador de **combos elementales por minuto** al panel de monitoreo `$ top --servidor-pruebas`.
- Incluir botón táctil compacto para **Reiniciar medición** y alternar resistencia del servidor (`Producción Normal` vs `Servidor Jefe 40 % Res`) para probar builds con realismo.
- **Hecho cuando:** el panel muestra combos, permite reiniciar/cambiar perfil y conserva compatibilidad con las pruebas existentes de `TrainingPanel`.

### [ ] T311 · Aviso proactivo de fusión RAM y acceso rápido · S
**Categoría:** UX / Feature · **Archivos:** `scripts/items/ram_fusion.gd`, `scripts/ui/skills_panel.gd`, `scripts/ui/hud.gd`
- Mostrar un distintivo dorado discreto (`⚡`) en el botón **Skills** del HUD cuando `RamFusion.candidates()` detecta al menos 1 trío fusionable en la mochila.
- Permitir botón **«Fusionar todo»** dentro de la tarjeta de fusión en `SkillsPanel` cuando haya varios tríos disponibles (siempre respetando los módulos con candado).
- **Hecho cuando:** el distintivo aparece y desaparece automáticamente al fusionar, y «Fusionar todo» está cubierto en `tests/test_core.gd`.

---

## Sprint 5 — *Reto de Aula* 2.0 (Herramienta Docente UAO)

**Meta del sprint:** convertir `⚡ Reto de Aula` en una dinámica completa de 5–10 minutos lista para usar en clase con tus estudiantes en sus celulares.

### [ ] T312 · Semilla del día y código de grupo en `⚡ Reto de Aula` · M
**Categoría:** Feature / UAO · **Archivos:** `scripts/ui/main_menu.gd`, `scripts/autoload/game_data.gd`, `scripts/game/incidents.gd`
- Añadir en el modal de `⚡ Reto de Aula` un campo opcional de **Código de Clase** (por defecto la fecha del día, ej. `UAO-2026-11-29`, o un texto libre del docente como `ISW-5A`).
- Derivar una semilla determinista desde ese código para generar el mismo **Incidente de Aula** (misma plantilla, mismos enemigos y mismos mods UAO) en todos los celulares del grupo.
- **Hecho cuando:** dos instancias con el mismo código generan exactamente el mismo incidente (validado en `tests/test_core.gd`).

### [ ] T313 · Boleta de resultados y build copiable · M
**Categoría:** Feature / UI / UAO · **Archivos:** `scripts/game/zone_report.gd`, `scripts/ui/zone_report_panel.gd`
- Al completar o caer en un Reto de Aula, desplegar una **Boleta de Evaluación** con: código de clase, clase usada, tiempo, bajas, combos activados, DPS pico, calificación (`S / A / B / C` con comentario sarcástico de docente) y botón **«Copiar boleta + build PO2:»**.
- **Hecho cuando:** el texto copiado incluye un resumen legible para pegar en Discord/Classroom/WhatsApp junto con el código `PO2:...` importable en el árbol de pasivas.

### [ ] T314 · Modalidad rápida «Práctica de 5 minutos» (3 oleadas / Jefe express) · M
**Categoría:** Feature / UAO · **Archivos:** `scripts/ui/main_menu.gd`, `scripts/game/world.gd`, `scripts/autoload/game_data.gd`
- Dar dos opciones al iniciar `⚡ Reto de Aula`: **Campamento libre** (como hoy, para explicar equipo/árbol/dummy) o **Incidente Express** (entra directo a 3 oleadas cronometradas con cierre automático en la boleta).
- **Hecho cuando:** un estudiante puede abrir el juego, elegir clase y completar un reto completo en < 5 minutos sin pasar por prólogo ni guardado permanente.

---

## Sprint 6 — Deuda Técnica, Pruebas Limpias y Lanzamiento `v7.0.0`

**Meta del sprint:** dejar el repositorio sano, rápido de probar y listo para compilar APK/Windows `7.0.0` sin sorpresas.

### [ ] T315 · Limpieza de fugas en `test_core.gd` y modularización de pruebas v7 · M
**Categoría:** Refactor / QA · **Archivos:** `tests/test_core.gd`, `tests/test_v7.gd`, `tools/run_checks.ps1`
- Diagnosticar y corregir las fugas reportadas al salir de `tests/test_core.gd` (`ObjectDB instances leaked`, `CanvasItem RIDs leaked` y `Lambda capture at index 0 was freed`) liberando correctamente nodos/timers temporales de prueba.
- Extraer las pruebas nuevas de v7 a un archivo dedicado `tests/test_v7.gd` (rápido, < 5 s) e integrarlo en `tools/run_checks.ps1`, reduciendo el crecimiento del monolito de 12 000+ líneas.
- **Hecho cuando:** `tests/test_v7.gd` y `tests/test_core.gd` pasan con 0 errores y sin fugas de `ObjectDB`/RIDs en la salida.

### [ ] T316 · Auditoría de código legacy (`PlayerSprite` vs `HeroSprite`) · S
**Categoría:** Refactor / Rendimiento · **Archivos:** `scripts/character/hero_sprite.gd`, `scripts/character/player_sprite.gd`, `scripts/game/player.gd`, `scripts/game/party_member.gd`
- Verificar que tanto el jugador local como los compañeros en cooperativo (`PartyMember`) usen `HeroSprite` de forma consistente y no dupliquen cachés de texturas heredadas innecesarias.
- Documentar en comentarios breves cuándo aplica el fallback.
- **Hecho cuando:** no quedan referencias obsoletas a sprites viejos en pantallas activas y `check_scripts.gd` pasa con 0 errores.

### [ ] T317 · Preparación de versión `7.0.0` y guía de prueba móvil · S
**Categoría:** Release / Docs · **Archivos:** `project.godot`, `scripts/core/game_version.gd`, `README.md`, `docs/prueba_celular_7.0.md`
- Subir versión a `7.0.0`, validar que el perfil de exportación móvil (`gl_compatibility` / `mobile`) y los recursos importados estén limpios.
- Redactar lista corta de verificación manual en `docs/prueba_celular_7.0.md` (pruebas en teléfono real: *notch*, Tienda táctil, Crafteo, Post-Mortem, Reto de Aula).
- Ejecutar `tools/run_checks.ps1 -Rapida` completo.
- **Hecho cuando:** toda la suite está en verde y la documentación refleja v7.0.0.

### [ ] T318 · 🛑 Revisión final, PR/merge de `feature/rediseno-v7` y publicación `v7.0.0` · S
**Categoría:** Release (requiere visto bueno del usuario)
- Presentar resumen de commits, capturas antes/después y resultados de rendimiento.
- Con aprobación del usuario: subir `feature/rediseno-v7` a GitHub, integrar a la rama principal y generar APK + build de Windows `v7.0.0`.

---

## Protocolo de ejecución Sprint a Sprint

1. Tomar la primera tarea `[ ]` del Sprint activo y marcarla `[~]`.
2. Implementar el cambio acotado en `C:\Users\leinh\Path Overlow` (rama `feature/rediseno-v7`), sin ampliar alcance ni tocar `c:\Users\leinh\Proy`.
3. Añadir o actualizar pruebas para la nueva lógica y verificar con `tools/check_scripts.gd` y `tests/test_core.gd` (más `tests/test_v7.gd` a partir de `T315`).
4. Marcar `[x]`, añadir entrada en el **Registro** inferior y hacer 1 commit atómico en español (sin push salvo petición explícita).
5. Al cerrar un Sprint, revisar capturas/rendimiento antes de abrir el siguiente.

---

## Registro

- *2026-11-29* · Creación de `docs/Roadmap_7.md` con 6 Sprints (`T294`–`T318`) a partir del cierre de Fases 1–4 y Bloques 1–3 en `feature/rediseno-v7`.
- *2026-12-02* · **Sprint 1 cerrado (`T294`–`T297`)**: historial circular de últimos 5 impactos en `Player` con metadatos reales desde `EnemyManager` (`T294`), pantalla de muerte *Post-Mortem* con golpe letal, historial previo y diagnóstico accionable en `DeathDump`/`GameUI` (`T295`), pulsos hápticos (`combo`, `dodge`, `low_life` con respiro de 4 s) y capas sonoras v7 en `Haptics`/`SoundMap` (`T296`), y validación verde (`check_scripts` 277/277, piloto móvil 3 zonas 117/95/84 FPS, `test_core` OK).
- *2026-12-02* · **Sprint 2 cerrado (`T298`–`T302`)**: soporte de *Safe Area* (`Touch.safe_insets()` / `current_safe_insets()`) en HUD, joystick, minimapa, misiones y árbol pasivo (`T298`), Tienda táctil con celdas de 64 px, filtros en `HFlowContainer`, barra de compra/recompra/venta en un toque y botón rápido «Vender basura» (`T299`), Mesa de Crafteo responsiva con tarjetas táctiles y diff verde/ámbar de afijos (`T300`), escalado responsivo en `BossIntro`, `CharacterCreation` y `AscendancyPanel` (`T301`), y validación verde (`check_scripts` 277/277, `test_core` OK).

