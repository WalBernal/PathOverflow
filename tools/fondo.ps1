# Corre Godot con ventana pero en segundo plano: la ventana oculta y fuera de la pantalla, sin robar
# el foco ni aparecer encima de lo que haya a pantalla completa (el juego sigue dibujando: sirve para
# el piloto táctil, la prueba de rendimiento y las capturas). Escribe la salida del juego al terminar.
# Uso:  powershell -ExecutionPolicy Bypass -File tools/fondo.ps1 -Argumentos "--rendering-method mobile --path . res://tools/play_mobile.tscn -- zonas=zona1 segundos=60"
param([Parameter(Mandatory = $true)][string]$Argumentos, [string]$Godot = "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64_console.exe")

$log = Join-Path $env:TEMP ("path_overflow_fondo_{0}.txt" -f [guid]::NewGuid().ToString("N").Substring(0, 8))
$p = Start-Process $Godot -ArgumentList ("--position 9000,9000 " + $Argumentos) -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
Get-Content $log -Encoding utf8
Get-Content "$log.err" -Encoding utf8 | Where-Object { $_ -match "SCRIPT ERROR|   at: " } | Select-Object -First 20
Remove-Item $log, "$log.err" -ErrorAction SilentlyContinue
exit $p.ExitCode
