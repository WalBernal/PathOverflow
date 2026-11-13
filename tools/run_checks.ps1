# Corre las comprobaciones del proyecto: scripts, pruebas de lógica, sesión de red (un anfitrión
# y sus invitados en el mismo proceso, por 127.0.0.1) y prueba de integración.
# Uso:  powershell -File tools/run_checks.ps1 [-Rapida] [-Zonas id1,id2] [-Clases id1,id2]
#   -Rapida: integración de 5 s por zona en vez de 30 (~5 min en total; la estándar de cada tarea).
#   -Zonas / -Clases: la integración solo en esas zonas o clases (30 s, o 5 con -Rapida), para
#   probar a fondo lo que cambió sin esperar las 7 clases × todas las zonas (~30 min).
# Sale con código 1 si algo falla. La salida completa queda en %TEMP%\path_overflow_checks\.
param([switch]$Rapida, [string]$Zonas = "", [string]$Clases = "")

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
$seconds = if ($Rapida) { "5" } else { "30" }
$integration = @("--headless", "--fixed-fps", "60", "--path", $root, "res://tests/test_integration.tscn", "--", "segundos=$seconds")
if ($Zonas -ne "") { $integration += "zonas=$Zonas" }
if ($Clases -ne "") { $integration += "clases=$Clases" }
$checks = @(
	@{ Name = "scripts"; Args = @("--headless", "--path", $root, "-s", "res://tools/check_scripts.gd") },
	@{ Name = "logica"; Args = @("--headless", "--path", $root, "-s", "res://tests/test_core.gd") },
	@{ Name = "red"; Args = @("--headless", "--path", $root, "-s", "res://tests/test_net.gd") },
	@{ Name = "integracion"; Args = $integration }
)
$failed = $false
foreach ($c in $checks) {
	$log = Join-Path $out "$($c.Name).txt"
	$p = Start-Process $godot -ArgumentList $c.Args -NoNewWindow -Wait -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
	$ok = $p.ExitCode -eq 0
	if (-not $ok) { $failed = $true }
	Write-Host ("[{0}] {1}" -f $(if ($ok) { "OK" } else { "FALLA" }), $c.Name)
	if (-not $ok) {
		Get-Content $log, "$log.err" -Encoding utf8 | Where-Object { $_ -match "FALL|ERROR|Error|error" } | Select-Object -First 30 | ForEach-Object { Write-Host "    $_" }
	}
}
# El repetidor de las partidas por internet (T263), si hay Node en este equipo.
if (Get-Command node -ErrorAction SilentlyContinue) {
	& node (Join-Path $PSScriptRoot "repetidor\prueba.js") > (Join-Path $out "repetidor.txt") 2>&1
	$ok = $LASTEXITCODE -eq 0
	if (-not $ok) { $failed = $true }
	Write-Host ("[{0}] repetidor" -f $(if ($ok) { "OK" } else { "FALLA" }))
	if (-not $ok) { Get-Content (Join-Path $out "repetidor.txt") -Encoding utf8 | Select-Object -Last 12 | ForEach-Object { Write-Host "    $_" } }
} else {
	Write-Host "[SALTA] repetidor (no hay Node)"
}
# Dos juegos de verdad en este equipo (T258b): un anfitrión y un invitado peleando la misma oleada.
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "prueba_dos_juegos.ps1") -Segundos 34 > (Join-Path $out "dos_juegos.txt") 2>&1
$ok = $LASTEXITCODE -eq 0
if (-not $ok) { $failed = $true }
Write-Host ("[{0}] dos_juegos" -f $(if ($ok) { "OK" } else { "FALLA" }))
if (-not $ok) { Get-Content (Join-Path $out "dos_juegos.txt") -Encoding utf8 | Select-Object -Last 12 | ForEach-Object { Write-Host "    $_" } }
# Y por las zonas de la historia (T266): el invitado sigue al anfitrión de zona en zona y vuelve con él.
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "prueba_dos_juegos.ps1") -Segundos 40 -Historia > (Join-Path $out "dos_historia.txt") 2>&1
$ok = $LASTEXITCODE -eq 0
if (-not $ok) { $failed = $true }
Write-Host ("[{0}] dos_historia" -f $(if ($ok) { "OK" } else { "FALLA" }))
if (-not $ok) { Get-Content (Join-Path $out "dos_historia.txt") -Encoding utf8 | Select-Object -Last 12 | ForEach-Object { Write-Host "    $_" } }
# Y contra un jefe (T268): barra y ataques de grupo para los dos, la arena se reinicia si caen, y a cada uno su botín.
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "prueba_dos_juegos.ps1") -Segundos 50 -Jefe > (Join-Path $out "dos_jefe.txt") 2>&1
$ok = $LASTEXITCODE -eq 0
if (-not $ok) { $failed = $true }
Write-Host ("[{0}] dos_jefe" -f $(if ($ok) { "OK" } else { "FALLA" }))
if (-not $ok) { Get-Content (Join-Path $out "dos_jefe.txt") -Encoding utf8 | Select-Object -Last 12 | ForEach-Object { Write-Host "    $_" } }
# Y el comercio (T270): un intercambio en el campamento y un objeto dejado para el otro.
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "prueba_dos_juegos.ps1") -Segundos 20 -Comercio > (Join-Path $out "dos_comercio.txt") 2>&1
$ok = $LASTEXITCODE -eq 0
if (-not $ok) { $failed = $true }
Write-Host ("[{0}] dos_comercio" -f $(if ($ok) { "OK" } else { "FALLA" }))
if (-not $ok) { Get-Content (Join-Path $out "dos_comercio.txt") -Encoding utf8 | Select-Object -Last 12 | ForEach-Object { Write-Host "    $_" } }
# Y reconectar (T272): al invitado se le corta la conexión y vuelve a su sitio; luego el anfitrión se cae y el invitado lo releva.
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "prueba_dos_juegos.ps1") -Segundos 44 -Reconectar > (Join-Path $out "dos_reconectar.txt") 2>&1
$ok = $LASTEXITCODE -eq 0
if (-not $ok) { $failed = $true }
Write-Host ("[{0}] dos_reconectar" -f $(if ($ok) { "OK" } else { "FALLA" }))
if (-not $ok) { Get-Content (Join-Path $out "dos_reconectar.txt") -Encoding utf8 | Select-Object -Last 12 | ForEach-Object { Write-Host "    $_" } }
# Y el piloto táctil (T283): una zona generada jugada solo con toques, con la interfaz y el renderizador de
# celular (con ventana: mide FPS). Topes de muertes, atascos, FPS y avance; la tabla de partida, en docs/jugabilidad.md.
$pilot = if ($Rapida) { @("zonas=zona1", "jugadores=1", "segundos=75") } else { @("zonas=zona1,zona2", "jugadores=1,4", "segundos=240") }
$log = Join-Path $out "piloto.txt"
# (En segundo plano: la ventana oculta y fuera de la pantalla, para no robar el foco ni tapar nada.)
$p = Start-Process $godot -ArgumentList (@("--position", "9000,9000", "--rendering-method", "mobile", "--path", "`"$root`"", "res://tools/play_mobile.tscn", "--") + $pilot + @("topes", "sin_capturas")) -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$ok = $p.ExitCode -eq 0
if (-not $ok) { $failed = $true }
Write-Host ("[{0}] piloto" -f $(if ($ok) { "OK" } else { "FALLA" }))
if (-not $ok) { Get-Content $log -Encoding utf8 | Where-Object { $_ -match "FALL|^  |^===|SCRIPT ERROR" } | Select-Object -First 16 | ForEach-Object { Write-Host "    $_" } }
if ($failed) { exit 1 }
exit 0
