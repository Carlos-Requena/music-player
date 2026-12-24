#!/usr/bin/env bash
# Abre la app de un .dmg como lo haría quien la descarga y falla si algo no funciona: sus auxiliares
# (mpv, yt-dlp, deno), el audio por HTTPS y la ventana. Lo pasa GitHub antes de publicar.
#
#   scripts/comprobar-app.sh target/Reproductor-1.2.0-macos-arm64.dmg
set -euo pipefail

DMG="${1:?Falta el .dmg}"
TRABAJO="$(mktemp -d)"
trap 'hdiutil detach -force "$TRABAJO/disco" >/dev/null 2>&1 || true; rm -rf "$TRABAJO"' EXIT

mkdir -p "$TRABAJO/disco" "$TRABAJO/casa"
hdiutil attach -nobrowse -readonly -mountpoint "$TRABAJO/disco" "$DMG" >/dev/null
ditto "$TRABAJO/disco/Reproductor.app" "$TRABAJO/Reproductor.app"
PROGRAMA="$TRABAJO/Reproductor.app/Contents/MacOS/musicplayer"

# Un entorno sin nada de Homebrew: con él a mano, la app usa sus programas y tapa los fallos de los
# suyos (así salió la 1.1.0 con Premium roto).
limpio() { env -i HOME="$TRABAJO/casa" TMPDIR="${TMPDIR:-/tmp}" PATH=/usr/bin:/bin MUSICPLAYER_SILENT=1 "$@"; }

echo "› Auxiliares y audio"
limpio "$PROGRAMA" --probe salud

echo "› Ventana"
limpio "$PROGRAMA" --section descargas --shot "$TRABAJO/ventana.png" --delay 6000 >"$TRABAJO/ventana.log" 2>&1 &
APP=$!
for _ in $(seq 60); do kill -0 "$APP" 2>/dev/null || break; sleep 1; done
if kill -0 "$APP" 2>/dev/null; then
    kill -9 "$APP"
    cat "$TRABAJO/ventana.log" >&2
    echo "La ventana no llegó a cargar." >&2
    exit 1
fi
if [ ! -s "$TRABAJO/ventana.png" ] || grep -E "qrc:.*(Error|unavailable|not a type|non-existent)" "$TRABAJO/ventana.log" >&2; then
    cat "$TRABAJO/ventana.log" >&2
    echo "La ventana cargó con errores." >&2
    exit 1
fi
echo "Todo bien: $(basename "$DMG")"
