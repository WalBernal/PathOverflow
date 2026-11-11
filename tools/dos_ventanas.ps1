# Abre dos juegos en este PC, uno al lado del otro, para probar el juego en red sin un
# segundo dispositivo (T249): el de la izquierda crea la partida (anfitrión) y el de la
# derecha se une a ella (invitado), por 127.0.0.1. El estado de la sesión se ve en el
# título de cada ventana («Path Overflow · invitado · Anfitrión, Invitado (yo)»).
#
# Los dos comparten los guardados de este equipo, así que mientras dure la prueba no se
# sincroniza nada con la nube. No juegues con el mismo personaje en las dos ventanas.
#
# Uso:  powershell -ExecutionPolicy Bypass -File tools/dos_ventanas.ps1 [-Ancho 960] [-Alto 540]

param([int]$Ancho = 960, [int]$Alto = 540,
	[string]$Godot = "$env:USERPROFILE\OneDrive\Desktop\Godot_v4.7.2-stable_win64.exe")

if (-not (Test-Path $Godot)) { $Godot = "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe" }
if (-not (Test-Path $Godot)) { Write-Host "No encuentro Godot 4.7.2: pasa su ruta con -Godot."; exit 1 }
$root = Split-Path $PSScriptRoot -Parent

$comun = @("--path", $root, "--windowed", "--resolution", "${Ancho}x${Alto}")
Start-Process $Godot -ArgumentList ($comun + @("--position", "20,60", "--", "red=anfitrion"))
Start-Sleep -Seconds 2   # el anfitrión abre la partida antes de que el invitado la busque
Start-Process $Godot -ArgumentList ($comun + @("--position", "$($Ancho + 40),60", "--", "red=invitado"))
Write-Host "Dos ventanas abiertas: anfitrión a la izquierda, invitado a la derecha."
Write-Host "Mira el título de cada una: tienen que salir los dos nombres en las dos."
