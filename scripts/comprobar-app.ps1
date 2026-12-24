# Instala en silencio el instalador recién creado y falla si la app no funciona: sus auxiliares (mpv,
# yt-dlp, deno) y el audio por HTTPS. Lo pasa GitHub antes de publicar.
#
#   ./scripts/comprobar-app.ps1

$ErrorActionPreference = "Stop"
$raiz = Split-Path $PSScriptRoot
$instalador = Get-ChildItem (Join-Path $raiz "target\windows") -Filter "Reproductor-*-instalador.exe" | Select-Object -First 1
if (-not $instalador) { throw "No hay instalador en target\windows." }

Write-Host "› Instalando $($instalador.Name)…"
$p = Start-Process $instalador.FullName -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART" -Wait -PassThru
if ($p.ExitCode -ne 0) { throw "El instalador salió con el código $($p.ExitCode)." }
$programa = Join-Path $env:LOCALAPPDATA "Programs\Reproductor\musicplayer.exe"

# Es una app sin consola: su salida se recoge en un archivo.
$salida = Join-Path $env:TEMP "salud.txt"
$env:MUSICPLAYER_SILENT = "1"
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
$p = Start-Process $programa -ArgumentList "--probe", "salud" -Wait -PassThru -NoNewWindow -RedirectStandardOutput $salida
Get-Content $salida -Encoding UTF8
if ($p.ExitCode -ne 0) { throw "La app instalada no funciona." }
Write-Host "Todo bien."
