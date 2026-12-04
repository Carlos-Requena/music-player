#!/usr/bin/env bash
# Crea «Reproductor.app» y, salvo que se pida lo contrario, la instala en /Applications.
#
#   scripts/crear-app-macos.sh                  # compila, crea la app y la instala
#   scripts/crear-app-macos.sh --independiente  # copia Qt dentro de la app (no depende de Homebrew)
#   scripts/crear-app-macos.sh --sin-instalar   # deja la app en target/ sin instalarla
#   scripts/crear-app-macos.sh --destino ~/Applications
#   scripts/crear-app-macos.sh --distribuible   # app autónoma (Qt, mpv, yt-dlp, deno) y su .dmg
set -euo pipefail

cd "$(dirname "$0")/.."

INDEPENDIENTE=0
INSTALAR=1
DISTRIBUIBLE=0
DESTINO="/Applications"
while [ $# -gt 0 ]; do
    case "$1" in
        --independiente) INDEPENDIENTE=1 ;;
        --sin-instalar) INSTALAR=0 ;;
        --destino) DESTINO="$2"; shift ;;
        --distribuible) DISTRIBUIBLE=1; INDEPENDIENTE=1; INSTALAR=0 ;;
        -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
        *) echo "Opción desconocida: $1" >&2; exit 1 ;;
    esac
    shift
done

# La app distribuible trae mpv, yt-dlp y deno: no hace falta tenerlos instalados para crearla.
NECESARIOS=(cargo qmake6)
if [ "$DISTRIBUIBLE" = 1 ]; then
    NECESARIOS+=(curl python3 hdiutil)
else
    NECESARIOS+=(mpv yt-dlp)
fi
for programa in "${NECESARIOS[@]}"; do
    if ! command -v "$programa" >/dev/null 2>&1; then
        echo "Falta «${programa}». Instala las dependencias (ver COMPILAR.md):" >&2
        echo "  brew install rust qtbase qtdeclarative qtmultimedia qtshadertools mpv yt-dlp deno" >&2
        exit 1
    fi
done

echo "› Compilando en modo release…"
cargo build --release

VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)
APP="target/Reproductor.app"
echo "› Creando $APP (versión $VERSION)…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp target/release/musicplayer "$APP/Contents/MacOS/musicplayer"
cp assets/icon.icns "$APP/Contents/Resources/icon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Reproductor</string>
    <key>CFBundleDisplayName</key><string>Reproductor de música</string>
    <key>CFBundleIdentifier</key><string>local.musicplayer</string>
    <key>CFBundleExecutable</key><string>musicplayer</string>
    <key>CFBundleIconFile</key><string>icon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

# Deja dentro de Contents/Frameworks cada framework de Qt que enlace algo de la app, con la
# referencia apuntando ahí. Repite hasta que no cambie nada: un framework copiado trae los suyos.
qt_pendientes() {
    # Imprime «archivo<TAB>dependencia» de cada referencia a un framework de Qt que no está en la
    # app o que apunta a Homebrew.
    local fw="$APP/Contents/Frameworks" archivo dep nombre propio
    find "$APP/Contents/MacOS" "$fw" "$APP/Contents/PlugIns" "$APP/Contents/Resources/qml" \
        -type f \( -perm -u+x -o -name "*.dylib" \
        -o \( -path "*.framework/Versions/*/*" ! -path "*/Resources/*" \) \) 2>/dev/null | while IFS= read -r archivo; do
        file -b "$archivo" | grep -q "Mach-O" || continue
        # otool -L también lista el nombre propio de una biblioteca (LC_ID_DYLIB): no cuenta.
        propio=$(otool -D "$archivo" | tail -n +2)
        otool -L "$archivo" | tail -n +2 | awk '{print $1}' | grep -vxF "${propio:-//}" \
            | grep -E '^(@rpath|/opt/homebrew|/usr/local)/.*Qt[A-Za-z0-9]*\.framework/' \
            | while IFS= read -r dep; do
                nombre=$(printf '%s\n' "$dep" | sed -E 's|.*/(Qt[A-Za-z0-9]*)\.framework/.*|\1|')
                case "$dep" in
                    @rpath/*) [ -d "$fw/${nombre}.framework" ] && continue ;;
                esac
                printf '%s\t%s\t%s\n' "$archivo" "$dep" "$nombre"
            done
    done
    return 0  # con pipefail, un grep sin resultados no es un error
}

completar_qt() {
    local fw="$APP/Contents/Frameworks" archivo dep nombre origen lista vueltas=0
    while lista=$(qt_pendientes) && [ -n "$lista" ]; do
        vueltas=$((vueltas + 1))
        [ "$vueltas" -le 10 ] || { echo "completar_qt no termina:" >&2; echo "$lista" >&2; exit 1; }
        while IFS=$'\t' read -r archivo dep nombre; do
            if [ ! -d "$fw/${nombre}.framework" ]; then
                origen="$(brew --prefix)/lib/${nombre}.framework"
                [ -d "$origen" ] || { echo "No encuentro ${nombre}.framework" >&2; exit 1; }
                ditto "$(cd -P "$origen" && pwd)" "$fw/${nombre}.framework"
                find "$fw/${nombre}.framework" -name Headers -prune -exec rm -rf {} +
                chmod -R u+w "$fw/${nombre}.framework"
                install_name_tool -id "@rpath/${nombre}.framework/Versions/A/${nombre}" \
                    "$fw/${nombre}.framework/Versions/A/${nombre}" 2>/dev/null
                echo "  copiado ${nombre}.framework"
            fi
            install_name_tool -change "$dep" \
                "@executable_path/../Frameworks/${nombre}.framework/Versions/A/${nombre}" \
                "$archivo" 2>/dev/null
        done <<< "$lista"
    done
}

if [ "$INDEPENDIENTE" = 1 ]; then
    echo "› Copiando Qt dentro de la app (macdeployqt)…"
    # Cada módulo de Qt de Homebrew vive en su fórmula, y macdeployqt no siempre encuentra los de
    # otra fórmula que enlaza un plugin QML (QtMultimedia, el de la carátula animada): resuelve su
    # «@rpath» desde una ruta equivocada. completar_qt copia después lo que falte.
    LIBS=()
    for formula in qtbase qtdeclarative qtsvg qtmultimedia; do
        prefijo=$(brew --prefix "$formula" 2>/dev/null || true)
        [ -n "$prefijo" ] && [ -d "$prefijo/lib" ] && LIBS+=("-libpath=$prefijo/lib")
    done
    macdeployqt "$APP" -qmldir=qml -always-overwrite "${LIBS[@]}"
    # La app no usa QtQuick.Timeline (macdeployqt lo arrastra con QtQuick).
    rm -f "$APP"/Contents/PlugIns/quick/libqtquicktimeline*
    rm -rf "$APP/Contents/Resources/qml/QtQuick/Timeline"
    # El backend de QtMultimedia en macOS (AVFoundation, sin ffmpeg).
    MULTIMEDIA="$(brew --prefix qtmultimedia 2>/dev/null)/share/qt/plugins/multimedia"
    if [ -d "$MULTIMEDIA" ]; then
        mkdir -p "$APP/Contents/PlugIns/multimedia"
        cp -f "$MULTIMEDIA"/*.dylib "$APP/Contents/PlugIns/multimedia/"
    fi
    completar_qt
fi

# --- App distribuible: mpv, yt-dlp (con su Python) y deno en Contents/Helpers ------------------
# El programa los busca ahí antes que en el PATH (`audio::bundled_helpers`). Se bajan de sus
# publicaciones oficiales y se guardan en target/macos/descargas: solo se vuelven a bajar si hay
# una versión nueva. Con GITHUB_TOKEN (en GitHub Actions), las consultas a la API van con él.

DESCARGAS="target/macos/descargas"

# Primer archivo (en orden natural: «macos-15» antes que «macos-26») de la última publicación de
# REPOSITORIO cuyo nombre cumple PATRON (expresión de Python). Escribe «id nombre url».
ultima() {
    local cabeceras=(-H "User-Agent: musicplayer-build")
    [ -n "${GITHUB_TOKEN:-}" ] && cabeceras+=(-H "Authorization: Bearer $GITHUB_TOKEN")
    curl -fsSL "${cabeceras[@]}" "https://api.github.com/repos/$1/releases/latest" | python3 -c '
import json, re, sys
patron = re.compile(sys.argv[1])
natural = lambda nombre: [int(t) if t.isdigit() else t for t in re.split(r"(\d+)", nombre)]
recursos = sorted((r for r in json.load(sys.stdin)["assets"] if patron.fullmatch(r["name"])), key=lambda r: natural(r["name"]))
if not recursos:
    sys.exit("No hay ningún archivo «%s» en la última publicación de %s." % (sys.argv[1], sys.argv[2]))
r = recursos[0]
print(r["id"], r["name"], r["browser_download_url"])' "$2" "$1"
}

# Descarga (si no está ya) el archivo de `ultima` y escribe su ruta.
descargar() {
    local datos id nombre url destino
    datos=$(ultima "$1" "$2")
    read -r id nombre url <<<"$datos"
    destino="$DESCARGAS/$id-$nombre"
    if [ ! -f "$destino" ]; then
        echo "  descargando ${nombre}…" >&2
        curl -fsSL -o "$destino.parcial" "$url"
        mv "$destino.parcial" "$destino"
    fi
    echo "$destino"
}

# Mayor versión mínima de macOS («minos») en la salida de `otool -l` que recibe.
minimo_macos() {
    awk '/LC_BUILD_VERSION/ { dentro = 1 } dentro && /minos/ { print $2; dentro = 0 }' | sort -V | tail -1
}

if [ "$DISTRIBUIBLE" = 1 ]; then
    if [ "$(uname -m)" != "arm64" ]; then
        echo "La app distribuible se crea en un Mac con Apple Silicon (arm64)." >&2
        exit 1
    fi
    echo "› Descargando mpv, deno y Python…"
    mkdir -p "$DESCARGAS"
    TRABAJO="target/macos/trabajo"
    rm -rf "$TRABAJO"
    mkdir -p "$TRABAJO"

    # mpv: la compilación oficial (mpv.app, con sus bibliotecas dentro) para el macOS más antiguo.
    MPV=$(descargar mpv-player/mpv 'mpv-v[0-9.]+-macos-[0-9]+-arm\.zip')
    ditto -x -k "$MPV" "$TRABAJO/mpv"
    if [ ! -d "$TRABAJO/mpv/mpv.app" ]; then
        tar -xzf "$TRABAJO"/mpv/*.tar.gz -C "$TRABAJO/mpv"
    fi
    [ -x "$TRABAJO/mpv/mpv.app/Contents/MacOS/mpv" ] || { echo "El zip de mpv no trae mpv.app." >&2; exit 1; }

    DENO=$(descargar denoland/deno 'deno-aarch64-apple-darwin\.zip')
    ditto -x -k "$DENO" "$TRABAJO/deno"

    # Python autónomo (python-build-standalone) con yt-dlp instalado dentro: sirve al yt-dlp
    # residente (src/daemon.rs) y, con el guion `bin/yt-dlp`, al yt-dlp de cada petición.
    PYTHON=$(descargar astral-sh/python-build-standalone 'cpython-3\.14\.[0-9]+\+[0-9]+-aarch64-apple-darwin-install_only_stripped\.tar\.gz')
    tar -xzf "$PYTHON" -C "$TRABAJO"
    echo "› Instalando yt-dlp en el Python de la app…"
    "$TRABAJO/python/bin/python3" -m pip install --quiet --disable-pip-version-check --no-warn-script-location "yt-dlp[default]"
    "$TRABAJO/python/bin/python3" -m pip uninstall --quiet --yes pip
    # Fuera lo que yt-dlp no usa (Tcl/Tk, cabeceras, IDLE…): unos 20 MB.
    ( cd "$TRABAJO/python" && rm -rf bin/yt-dlp bin/pip* bin/idle* bin/pydoc* include share lib/pkgconfig \
        lib/itcl* lib/tcl* lib/libtcl* lib/thread* lib/tk* lib/python3.*/tkinter lib/python3.*/idlelib \
        lib/python3.*/turtledemo lib/python3.*/ensurepip lib/python3.*/config-3.* lib/python3.*/lib-dynload/_tkinter* )
    # Los .pyc, compilados ya: la app firmada no debe escribirlos al usarse.
    "$TRABAJO/python/bin/python3" -m compileall -q -j 0 "$TRABAJO/python/lib" >/dev/null || true
    YTDLP_VERSION=$("$TRABAJO/python/bin/python3" -B -I -m yt_dlp --version)

    # El Python va en Resources: en Helpers, codesign toma `lib/python3.x` por un paquete.
    HELPERS="$APP/Contents/Helpers"
    PYTHON_APP="$APP/Contents/Resources/python"
    mkdir -p "$HELPERS/bin"
    ditto "$TRABAJO/mpv/mpv.app" "$HELPERS/mpv.app"
    cp "$TRABAJO/deno/deno" "$HELPERS/bin/deno"
    ditto "$TRABAJO/python" "$PYTHON_APP"
    cat > "$HELPERS/bin/yt-dlp" <<'EOF'
#!/bin/sh
# yt-dlp con el Python de la app (Contents/Resources/python); -B: no escribe .pyc dentro de la app.
exec "$(dirname "$0")/../../Resources/python/bin/python3" -B -I -m yt_dlp "$@"
EOF
    chmod +x "$HELPERS/bin/yt-dlp" "$HELPERS/bin/deno"

    # Todo lo de Qt y lo que macdeployqt copió de Homebrew: el más exigente marca el mínimo.
    MINIMO=$( { find "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/PlugIns" -type f -exec otool -l {} + 2>/dev/null
        otool -l "$HELPERS/mpv.app/Contents/MacOS/mpv" "$HELPERS/bin/deno" "$PYTHON_APP/bin/python3"; } | minimo_macos)
    plutil -replace LSMinimumSystemVersion -string "$MINIMO" "$APP/Contents/Info.plist"
    echo "  mpv $(basename "$MPV" .zip | sed 's/^[0-9]*-//'), yt-dlp $YTDLP_VERSION, $(basename "$PYTHON" | sed 's/^[0-9]*-//; s/-aarch64.*//'); macOS $MINIMO o posterior"
fi

# Apple Silicon exige firma; una firma local («ad hoc») basta para usarla en este Mac.
echo "› Firmando la app (firma local)…"
if [ "$DISTRIBUIBLE" = 1 ]; then
    # De dentro afuera y sin --deep, que se mete en el Python. Lo que ya trae una firma válida
    # (deno, mpv, el Python) la conserva.
    # En Helpers/bin, todo (también el guion yt-dlp: en Helpers no se admite nada sin firmar).
    for binario in "$HELPERS"/bin/*; do
        codesign --verify "$binario" 2>/dev/null || codesign --force --sign - "$binario"
    done
    find "$PYTHON_APP" -type f \( -name "*.so" -o -name "*.dylib" -o -perm +111 \) | while read -r binario; do
        if file -b "$binario" | grep -q "Mach-O" && ! codesign --verify "$binario" 2>/dev/null; then
            codesign --force --sign - "$binario"
        fi
    done
    codesign --verify --deep "$HELPERS/mpv.app" 2>/dev/null || codesign --force --deep --sign - "$HELPERS/mpv.app"
    for pieza in "$APP"/Contents/Frameworks/* "$APP"/Contents/PlugIns/*/*; do
        codesign --force --deep --sign - "$pieza"
    done
    codesign --force --sign - "$APP"
else
    codesign --force --deep --sign - "$APP"
fi

if [ "$DISTRIBUIBLE" = 1 ]; then
    codesign --verify --deep --strict "$APP"
    # Ningún framework de Qt enlazado que falte en la app (macdeployqt no avisa con un error).
    PENDIENTES=$(qt_pendientes)
    if [ -n "$PENDIENTES" ]; then
        echo "Faltan frameworks de Qt en la app:" >&2
        echo "$PENDIENTES" >&2
        exit 1
    fi
    # Solo las dependencias (LC_LOAD_DYLIB…): el nombre propio de cada biblioteca copiada
    # (LC_ID_DYLIB) puede seguir diciendo /opt/homebrew sin que importe al ejecutarse.
    FUERA=$(find "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/PlugIns" -type f \
        -exec otool -l {} + 2>/dev/null \
        | awk '/cmd LC_(LOAD|LOAD_WEAK|REEXPORT|LAZY_LOAD)_DYLIB/ { dep = 1 } dep && / name / { print $2; dep = 0 }' \
        | grep -E "^(/opt/homebrew|/usr/local)/" | sort -u || true)
    if [ -n "$FUERA" ]; then
        echo "La app sigue enlazando bibliotecas de fuera (revisa macdeployqt):" >&2
        echo "$FUERA" >&2
        exit 1
    fi
    DMG="target/Reproductor-$VERSION-macos-arm64.dmg"
    echo "› Creando ${DMG}…"
    DISCO="target/macos/disco"
    rm -rf "$DISCO" "$DMG"
    mkdir -p "$DISCO"
    ditto "$APP" "$DISCO/Reproductor.app"
    ln -s /Applications "$DISCO/Aplicaciones"
    cat > "$DISCO/Primera vez.txt" <<EOF
Reproductor de música $VERSION para macOS $MINIMO o posterior (Apple Silicon)

1. Arrastra «Reproductor» a «Aplicaciones».
2. Ábrela. La app no está firmada por Apple, así que macOS avisa y no la abre.
3. Ve a Ajustes del Sistema › Privacidad y seguridad y, abajo, pulsa «Abrir igualmente»
   junto a «Reproductor». Confirma con tu contraseña. Solo hace falta la primera vez.
EOF
    hdiutil create -quiet -volname "Reproductor de música" -srcfolder "$DISCO" -fs APFS -format ULMO "$DMG"
    echo "Listo: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '); la app ocupa $(du -sh "$APP" | cut -f1 | tr -d ' '))"
elif [ "$INSTALAR" = 1 ]; then
    echo "› Instalando en ${DESTINO}…"
    mkdir -p "$DESTINO"
    rm -rf "$DESTINO/Reproductor.app"
    ditto "$APP" "$DESTINO/Reproductor.app"
    echo "Listo: abre «Reproductor de música» desde Launchpad o $DESTINO."
else
    echo "Listo: $APP"
fi
