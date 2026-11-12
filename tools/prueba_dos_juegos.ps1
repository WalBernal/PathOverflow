# Prueba del combate por la red con dos juegos de verdad en este equipo, sin ventana (T258b):
# un anfitrión que abre el banco de oleadas y un invitado que entra con él, cada uno con su
# piloto (WorldNet). Comprueba que el invitado entra, ve a los enemigos del anfitrión, pega,
# le llega la vida, la experiencia y el botín, y que no hay errores de script.
#
# Uso:  powershell -ExecutionPolicy Bypass -File tools/prueba_dos_juegos.ps1 [-Segundos 30] [-MalaRed "150,2"]
# Sale con código 1 si algo falla. La salida de cada juego queda en %TEMP%\path_overflow_checks\.
#   -Repetidor: los dos juegos no se conectan entre sí sino a través del repetidor de internet
#   (tools/repetidor/servidor.js, que se arranca aquí en este equipo con Node): T262.
#   -RepetidorUrl wss://…: lo mismo, pero por un repetidor que ya está en internet.
#   -Historia (T266): en vez del banco de oleadas, el anfitrión recorre dos zonas de la historia y vuelve al
#   campamento, y el invitado le sigue diciendo «Vamos» cada vez.
param([int]$Segundos = 30, [string]$MalaRed = "", [switch]$Repetidor, [string]$RepetidorUrl = "", [switch]$Historia, [switch]$Jefe, [switch]$Comercio, [switch]$Reconectar)

$godot = $env:GODOT
if (-not $godot) {
	foreach ($c in "$env:USERPROFILE\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe", "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe") {
		if (Test-Path $c) { $godot = $c; break }
	}
}
if (-not $godot) { Write-Host "No encuentro Godot 4.7.2: define la variable GODOT con su ruta."; exit 1 }
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path $env:TEMP "path_overflow_checks"
New-Item -ItemType Directory -Force $out | Out-Null

$comun = @("--headless", "--path", $root, "res://scenes/game/world.tscn", "--")
$hostArgs = $comun + @("red=anfitrion", "prueba_red=$Segundos")
if ($MalaRed -ne "") { $hostArgs += "mala_red=$MalaRed" }
if ($Historia) { $hostArgs += "historia=1" }
if ($Jefe) { $hostArgs += "historia=jefe" }
if ($Comercio) { $hostArgs += "historia=comercio" }
if ($Reconectar) { $hostArgs = $comun + @("red=anfitrion", "prueba_red=$($Segundos - 14)", "historia=reconectar") }   # se cae antes de que acabe el invitado
$relay = $null
$relayArgs = @()
if ($Repetidor) {
	$puerto = 47240
	$env:PORT = "$puerto"
	$relay = Start-Process node -ArgumentList ('"' + (Join-Path $PSScriptRoot "repetidor\servidor.js") + '"') -NoNewWindow -PassThru -RedirectStandardOutput (Join-Path $out "dos_repetidor.txt") -RedirectStandardError (Join-Path $out "dos_repetidor.txt.err")
	Start-Sleep -Seconds 1
	$relayArgs = @("repetidor=ws://127.0.0.1:$puerto", "sala=PRUEBA-$(Get-Random -Maximum 999)")
	$hostArgs += $relayArgs
	Write-Host "por el repetidor: $($relayArgs -join ' ')"
} elseif ($RepetidorUrl -ne "") {
	$relayArgs = @("repetidor=$RepetidorUrl", "sala=PRUEBA-$(Get-Random -Maximum 99999)")
	$hostArgs += $relayArgs
	Write-Host "por el repetidor: $($relayArgs -join ' ')"
}
$guestArgs = $comun + @("red=invitado", "prueba_red=$Segundos") + $relayArgs
if ($Historia) { $guestArgs += "historia=1" }
if ($Jefe) { $guestArgs += "historia=jefe" }
if ($Comercio) { $guestArgs += "historia=comercio" }
if ($Reconectar) { $guestArgs += "historia=reconectar" }
#   # empieza 3 s después: ve irse al anfitrión
$hostLog = Join-Path $out "dos_anfitrion.txt"
$guestLog = Join-Path $out "dos_invitado.txt"
$h = Start-Process $godot -ArgumentList $hostArgs -NoNewWindow -PassThru -RedirectStandardOutput $hostLog -RedirectStandardError "$hostLog.err"
Start-Sleep -Seconds 3   # el anfitrión abre la partida antes de que el invitado la busque
$g = Start-Process $godot -ArgumentList $guestArgs -NoNewWindow -PassThru -RedirectStandardOutput $guestLog -RedirectStandardError "$guestLog.err"
$limit = ($Segundos + 45) * 1000
if (-not $h.WaitForExit($limit)) { $h.Kill() }
if (-not $g.WaitForExit($(if ($Reconectar) { 45000 } else { 15000 }))) { $g.Kill() }
if ($relay -and -not $relay.HasExited) { $relay.Kill() }

function Leer($log, $quien) {
	$line = Get-Content $log -Encoding utf8 -ErrorAction SilentlyContinue | Where-Object { $_ -match "^PRUEBA_RED $quien " } | Select-Object -Last 1
	if (-not $line) { return $null }
	return ($line -replace "^PRUEBA_RED $quien ", "") | ConvertFrom-Json
}
$a = Leer $hostLog "anfitrion"
$i = Leer $guestLog "invitado"
$fallos = @()
if (-not $a) { $fallos += "el anfitrión no terminó la prueba" }
if (-not $i) { $fallos += "el invitado no terminó la prueba" }
if ($a -and $i -and $Reconectar) {
	# T272: al invitado se le corta la conexión y vuelve solo a su sitio; luego el anfitrión se cae y el invitado lo releva.
	Write-Host ("anfitrion: {0} jugadores, zona {1}, el invitado entro en su zona {2} vez/veces, {3} premios enviados" -f $a.players, (@($a.zones) -join "+"), $a.puppet_joins, $a.rewards_sent)
	Write-Host ("invitado:  cortes {0}, vueltas {1}, reenganchado {2}; cayo en {3} y volvio en {4} (de invitado: {5}) a los {6} s; instantaneas {7} -> {8}; nivel {9} -> {10}, exp {11} -> {12}; objetos en el suelo {13} -> {14}" -f `
		$i.link_lost, $i.link_restored, $i.resumed, $i.drop_zone, $i.zone_after, $i.remote_after, $i.back_in, $i.snaps_at_drop, $i.snaps, $i.level_at_drop, $i.level_end, $i.exp_at_drop, $i.exp_end, $i.ground_at_drop, $i.ground_after)
	Write-Host ("relevo: se le ofrecio {0}, lo tomo {1}, es anfitrion {2}, acaba en {3} (su campamento: {4})" -f $i.offered, $i.took_over, $i.host_now, $i.end_zone, $i.town)
	if ($a.players -ne 2 -or @($a.zones).Count -lt 1) { $fallos += "el anfitrion no tuvo al invitado en una zona de la historia" }
	if ($i.link_lost -lt 2) { $fallos += "el invitado no noto los dos cortes (el suyo y la caida del anfitrion): $($i.link_lost)" }
	if ($i.link_restored -ne 1 -or $i.resumed -ne 1) { $fallos += "el invitado no volvio a engancharse a la partida tras su corte (vueltas $($i.link_restored), reenganchado $($i.resumed))" }
	if (-not $i.drop_zone -or $i.zone_after -ne $i.drop_zone -or -not $i.remote_after) { $fallos += "el invitado no volvio a su sitio (cayo en $($i.drop_zone), volvio en $($i.zone_after))" }
	if ($i.back_in -gt 60) { $fallos += "el invitado tardo mas de un minuto en volver ($($i.back_in) s)" }
	if ($a.puppet_joins -lt 2) { $fallos += "el anfitrion no vio volver al invitado a su zona ($($a.puppet_joins) entradas)" }
	if ($i.snaps -le $i.snaps_at_drop + 10) { $fallos += "tras volver, al invitado no le siguio llegando el combate ($($i.snaps_at_drop) -> $($i.snaps) instantaneas)" }
	if ($i.ground_after -lt $i.ground_at_drop) { $fallos += "el invitado perdio botin del suelo con el corte ($($i.ground_at_drop) -> $($i.ground_after))" }
	if ($i.level_end -lt $i.level_at_drop -or ($i.level_end -eq $i.level_at_drop -and $i.exp_end -lt $i.exp_at_drop)) { $fallos += "el invitado perdio experiencia" }
	if ($i.offered -ne 1 -or $i.took_over -ne 1 -or -not $i.host_now) { $fallos += "al caer el anfitrion, el invitado no lo relevo (ofrecido $($i.offered), tomado $($i.took_over), anfitrion $($i.host_now))" }
	if ($i.end_zone -ne $i.town) { $fallos += "tras el relevo el invitado no esta en su campamento ($($i.end_zone))" }
} elseif ($a -and $i -and $Comercio) {
	# T270: un intercambio en el campamento y un objeto dejado para el otro.
	Write-Host ("anfitrion: {0} jugadores, ventana vista: {1}, intercambios: {2}, dio '{3}' y recibio '{4}' (en su bolsa: {5}; lo dado ya no esta: {6}), regalo recibido: {7} ('{8}'), objetos en su suelo: {9}" -f `
		$a.players, $a.panel_seen, $a.trade_done, $a.gave, $a.got, $a.got_in_bag, $a.gave_gone, $a.gift_got, $a.gift_name, $a.ground)
	Write-Host ("invitado:  preguntado: {0}, ventana vista: {1}, intercambios: {2}, dio '{3}' y recibio '{4}' (en su bolsa: {5}; lo dado ya no esta: {6}), regalo recibido: {7} ('{8}'), objetos en su suelo: {9}" -f `
		$i.asked, $i.panel_seen, $i.trade_done, $i.gave, $i.got, $i.got_in_bag, $i.gave_gone, $i.gift_got, $i.gift_name, $i.ground)
	if ($a.players -ne 2) { $fallos += "el anfitrion no vio a dos jugadores" }
	if ($i.asked -ne 1) { $fallos += "al invitado no le salio la pregunta del intercambio" }
	if ($a.panel_seen -ne 1 -or $i.panel_seen -ne 1) { $fallos += "la ventana de intercambio no se abrio en los dos juegos" }
	if ($a.trade_done -ne 1 -or $i.trade_done -ne 1) { $fallos += "el intercambio no se hizo exactamente una vez en cada juego (anfitrion $($a.trade_done), invitado $($i.trade_done); cerrado: $($a.trade_closed) / $($i.trade_closed))" }
	if (-not $a.gave -or $a.gave -ne $i.got -or $i.gave -ne $a.got) { $fallos += "lo que dio uno no es lo que recibio el otro" }
	if (-not $a.got_in_bag -or -not $i.got_in_bag -or -not $a.gave_gone -or -not $i.gave_gone) { $fallos += "las bolsas no quedaron como debian tras el intercambio" }
	if ($a.gift_got -ne 1 -or $i.gift_got -ne 1) { $fallos += "el regalo no le llego a cada uno una vez (anfitrion $($a.gift_got), invitado $($i.gift_got))" }
	if ($a.gift_name -ne $i.gift_given -or $i.gift_name -ne $a.gift_given) { $fallos += "el regalo que llego no es el que se dejo" }
	if ($a.ground -lt 1 -or $i.ground -lt 1) { $fallos += "el regalo no cayo al suelo del otro" }
} elseif ($a -and $i -and $Jefe) {
	# T268: la arena del jefe en grupo.
	Write-Host ("anfitrion: {0} jugadores, {1} titere(s), arena {2}, vida del jefe x{3}, {4} ataque(s) de grupo, {5} reinicio(s) de arena (todos en pie despues: {6}; jefe entero: {7}), jefe muerto: {8}, {9} premios enviados" -f `
		$a.players, $a.puppets, $a.boss_zone, $a.boss_life_mult, $a.group_done, $a.resets, $a.alive_after_reset, $a.boss_full_after_reset, $a.boss_dead, $a.rewards_sent)
	Write-Host ("invitado:  arena {0}, barra del jefe vista: {1}, {2} avisos del jefe, {3} ataque(s) de grupo vistos (hasta {4} anillos), {5} reinicio(s) de arena, {6} objetos de botin, cayo {7} vez/veces" -f `
		$i.boss_zone, $i.boss_bar_seen, $i.boss_events, $i.group_attacks, $i.rings, $i.arena_resets, $i.items_got, $i.downs)
	if ($a.players -ne 2 -or $a.puppets -ne 1) { $fallos += "el anfitrion no tuvo al invitado en la arena" }
	if (-not $a.boss_zone -or $i.boss_zone -ne $a.boss_zone) { $fallos += "el invitado no entro en la arena del jefe con el anfitrion" }
	if ($a.boss_life_mult -le 1.0) { $fallos += "el jefe no tiene mas vida para dos jugadores" }
	if ($i.boss_bar_seen -ne 1) { $fallos += "el invitado no vio la barra del jefe" }
	if ($a.group_done -lt 1 -or $i.group_attacks -lt 1 -or $i.rings -lt 1) { $fallos += "no hubo ataque de grupo visto por los dos (anfitrion $($a.group_done), invitado $($i.group_attacks), anillos $($i.rings))" }
	if ($a.resets -ne 1 -or $i.arena_resets -ne 1) { $fallos += "la arena no se reinicio una vez para los dos (anfitrion $($a.resets), invitado $($i.arena_resets))" }
	if (-not $a.alive_after_reset -or -not $a.boss_full_after_reset) { $fallos += "tras el reinicio no estaban todos en pie o el jefe no volvio entero" }
	if ($a.boss_dead -ne 1) { $fallos += "el jefe no cayo" }
	if ($i.items_got -lt 5) { $fallos += "al invitado no le llego su botin de jefe ($($i.items_got) objetos)" }
} elseif ($a -and $i -and $Historia) {
	$az = @($a.zones); $iz = @($i.zones)
	Write-Host ("anfitrion: {0} jugadores, {1} titere(s), zonas {2}, {3} bajas, {4} habilidades del invitado ejecutadas, {5} premios enviados, hasta {6} sucesos, acaba en {7}, {8} KB/s" -f `
		$a.players, $a.puppets, ($az -join "+"), $a.kills, $a.casts_run, $a.rewards_sent, $a.events, $a.end_zone, $a.kbps)
	Write-Host ("invitado:  preguntado {0}, siguio {1}, zonas {2}, hasta {3} enemigos a la vista, {4} instantaneas, {5} estados de zona, {6} habilidades enviadas, {7} premios (+{8} exp), acaba en {9} (de invitado: {10}), donde se quedo guardado: {11}" -f `
		$i.asked, $i.followed, ($iz -join "+"), $i.mirror_max, $i.snaps, $i.zone_states, $i.casts_sent, $i.rewards_got, $i.xp_got, $i.end_zone, $i.remote, $i.saved_zone)
	if ($a.players -ne 2) { $fallos += "el anfitrion no vio a dos jugadores" }
	if ($az.Count -lt 1) { $fallos += "el anfitrion no entro en ninguna zona de la historia" }
	if ($a.puppets -ne 1) { $fallos += "el anfitrion no tuvo un titere para el invitado" }
	if ($i.asked -lt $az.Count -or $i.followed -lt $az.Count) { $fallos += "al invitado no se le pregunto o no siguio en cada zona (preguntado $($i.asked), siguio $($i.followed), zonas del anfitrion $($az.Count))" }
	if (($iz -join "+") -ne ($az -join "+")) { $fallos += "el invitado no estuvo en las mismas zonas que el anfitrion" }
	if ($i.mirror_max -lt 3) { $fallos += "el invitado no vio a los enemigos del anfitrion" }
	if ($i.casts_sent -lt 3 -or $a.casts_run -lt 3) { $fallos += "las habilidades del invitado no llegaron al anfitrion ($($i.casts_sent) enviadas, $($a.casts_run) ejecutadas)" }
	if ($a.rewards_sent -lt 1 -or $i.rewards_got -lt 1 -or $i.xp_got -le 0) { $fallos += "al invitado no le llego su parte de las bajas" }
	if ($a.events -gt 0 -and $i.zone_states -lt 1) { $fallos += "al invitado no le llegaron los sucesos de la zona" }
	# T267: una escena con el invitado dentro: la ven los dos y se salta cuando votan los dos.
	Write-Host ("escena: el anfitrion la acabo: {0} (se le acabo el tiempo: {1}); la veia {2} invitado(s); su voto solo no la salto: {3}; el invitado vio {4} (oculta {5}) y voto: {6}; por delante de su historia: {7}; bajas de mision compartidas: {8}" -f `
		$a.scene_done, $a.scene_timeout, $a.scene_watchers, $a.skip_waited, $i.scenes_watched, $i.scenes_hidden, $i.voted, $i.ahead, $i.story_kills)
	if ($a.scene_done -ne 1 -or $a.scene_timeout -eq 1) { $fallos += "la escena del anfitrion no termino por votacion" }
	if ($a.scene_watchers -ne 1 -or $i.scenes_watched -lt 1) { $fallos += "el invitado no vio la escena del anfitrion" }
	if ($a.skip_waited -ne 1) { $fallos += "el voto del anfitrion solo salto la escena (tenia que esperar al invitado)" }
	if (-not $i.voted) { $fallos += "el invitado no voto saltar la escena" }
	if ($i.ahead) { $fallos += "el invitado, que va por la misma historia, fue tratado como si fuera por delante" }	if ($a.end_zone -ne $a.town) { $fallos += "el anfitrion no volvio al campamento" }
	if ($i.end_zone -ne $i.town -or $i.remote) { $fallos += "el invitado no volvio al campamento con el anfitrion (acabo en $($i.end_zone))" }
	if ($i.saved_zone -ne $i.town) { $fallos += "al invitado se le guardo la zona del anfitrion como su sitio ($($i.saved_zone))" }
} elseif ($a -and $i) {
	Write-Host ("anfitrión: {0} jugadores, {1} títere(s), oleada {2}, {3} bajas ({4} cerca del invitado), {5} habilidades del invitado ejecutadas, {6} premios enviados, {7} KB/s" -f `
		$a.players, $a.puppets, $a.wave, $a.kills, $a.puppet_kills, $a.casts_run, $a.rewards_sent, $a.kbps)
	Write-Host ("invitado:  en la arena: {0}, hasta {1} enemigos a la vista, {2} instantáneas, {3} habilidades enviadas, {4} premios (+{5} exp, {6} objetos, {7} tokens), vida mínima {8:P0}" -f `
		$i.in_arena, $i.mirror_max, $i.snaps, $i.casts_sent, $i.rewards_got, $i.xp_got, $i.items_got, $i.tokens_got, $i.min_life)
	if ($a.players -ne 2) { $fallos += "el anfitrión no vio a dos jugadores" }
	if ($a.puppets -ne 1) { $fallos += "el anfitrión no tiene un títere para el invitado" }
	if ($a.wave -lt 1 -or $a.kills -lt 3) { $fallos += "no hubo combate en el anfitrión (oleada $($a.wave), $($a.kills) bajas)" }
	if (-not $i.in_arena) { $fallos += "el invitado no entró a la arena" }
	if ($i.mirror_max -lt 3) { $fallos += "el invitado no vio a los enemigos del anfitrión" }
	if ($i.snaps -lt $Segundos * 2) { $fallos += "al invitado le llegaron pocas instantáneas ($($i.snaps))" }
	if ($i.casts_sent -lt 3 -or $a.casts_run -lt 3) { $fallos += "las habilidades del invitado no llegaron al anfitrión ($($i.casts_sent) enviadas, $($a.casts_run) ejecutadas)" }
	if ($a.rewards_sent -lt 1 -or $i.rewards_got -lt 1 -or $i.xp_got -le 0) { $fallos += "al invitado no le llegó su parte de las bajas" }
	if ($i.min_life -ge 1.0) { $fallos += "la vida del invitado no bajó nunca (¿no llega del anfitrión?)" }
	# T260: sala de espera, informe de equipo y la caída del anfitrión (se va 3 s antes que el invitado).
	Write-Host ("incidente cooperativo: sala de espera vista por el anfitrión {0} y por el invitado {1}; informe de {2} líneas en el anfitrión y {3} en el invitado; el invitado vio caerse al anfitrión: {4}" -f `
		$a.lobby, $i.lobby_seen, $a.report_lines, $i.report_lines, $i.host_lost)
	if ($a.lobby -ne 1 -or $i.lobby_seen -ne 1) { $fallos += "no hubo sala de espera en los dos juegos" }
	if ($a.report_lines -lt 3 -or $i.report_lines -lt 3) { $fallos += "el informe de equipo no salió en los dos juegos" }
	if ($i.host_lost -ne 1) { $fallos += "el invitado no se enteró de que el anfitrión se fue" }
	# T259b: el invitado tiene una copia de verdad del anfitrión y la ve lanzar sus habilidades.
	Write-Host ("ver al compañero: el invitado tiene {0} copia(s) de otros jugadores y vio {1} habilidades suyas" -f $i.copies, $i.casts_seen)
	if ($i.copies -lt 1 -or $i.casts_seen -lt 3) { $fallos += "el invitado no ve pelear al anfitrión ($($i.copies) copias, $($i.casts_seen) habilidades vistas)" }
	# T259: a media prueba el invitado cae y el anfitrión lo levanta quedándose a su lado.
	Write-Host ("caer y reanimar: el anfitrión levantó {0} vez/veces; el invitado cayó {1} y se vio levantado {2}" -f $a.revived, $i.downs, $i.revived)
	if ($Segundos -ge 25 -and ($a.revived -lt 1 -or $i.downs -lt 1 -or $i.revived -lt 1)) { $fallos += "el invitado no cayó y fue reanimado (anfitrión: $($a.revived); invitado: cayó $($i.downs), levantado $($i.revived))" }
}
foreach ($log in $hostLog, "$hostLog.err", $guestLog, "$guestLog.err") {
	$errs = Get-Content $log -Encoding utf8 -ErrorAction SilentlyContinue | Where-Object { $_ -match "SCRIPT ERROR|Parse Error" } | Select-Object -First 5
	foreach ($e in $errs) { $fallos += "$(Split-Path $log -Leaf): $e" }
}
if ($fallos.Count -gt 0) {
	Write-Host "FALLOS:"
	$fallos | ForEach-Object { Write-Host "  $_" }
	exit 1
}
Write-Host $(if ($Reconectar) { "OK: dos juegos, un corte con vuelta y un relevo de anfitrion." } elseif ($Comercio) { "OK: dos juegos, un intercambio y dos regalos." } elseif ($Jefe) { "OK: dos juegos, un jefe." } elseif ($Historia) { "OK: dos juegos, de zona en zona." } else { "OK: dos juegos, un combate." })
exit 0
