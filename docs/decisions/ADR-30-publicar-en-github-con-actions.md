---
adr: ADR-30
titulo: Ejecutables de Windows y macOS en las publicaciones de GitHub, compilados por GitHub Actions y sin firma de pago
estado: aceptada
fecha: 2026-12-04
areas: [reproduccion, resolucion]
---

# ADR-30 · Ejecutables de Windows y macOS en las publicaciones de GitHub, compilados por GitHub Actions y sin firma de pago

- **Estado:** Aceptada. Amplía [ADR-25](ADR-25-yt-dlp-residente-en-windows.md) (el mismo Python con
  yt-dlp, ahora también en la app de macOS) y la forma de entregar el instalador de
  [ADR-24](ADR-24-version-de-windows.md).
- **Registrada:** 2026-12-04
- **Ámbito:** [reproduccion](../areas/reproduccion.md), [resolucion](../areas/resolucion.md)

## Decisión

- **Publicaciones (Releases) de GitHub con los ejecutables**, que compila
  `.github/workflows/publicar.yml` al subir la etiqueta `v<versión>` de `Cargo.toml`. Quedan en
  un **borrador** que el propietario revisa y publica. Procedimiento:
  [runbooks/publicar-version.md](../runbooks/publicar-version.md).
- **Windows:** el instalador de ADR-24 y, además, un `.zip` portátil con la misma carpeta
  (`crear-instalador-windows.ps1 -Portable`).
- **macOS:** un `.dmg` con una app autónoma para Apple Silicon
  (`crear-app-macos.sh --distribuible`): Qt copiado con `macdeployqt` y, en `Contents/Helpers`, el
  mpv oficial (`mpv.app`, con sus bibliotecas dentro) y deno; en `Contents/Resources/python`, un
  Python autónomo (python-build-standalone) con yt-dlp instalado. Ese Python da el yt-dlp
  residente como en Windows, y el guion `Helpers/bin/yt-dlp` lo usa para el yt-dlp de cada
  petición. `audio::search_path` pone esas carpetas delante del PATH (`audio::bundled_helpers`).
- **La app quita la cuarentena de sus propios auxiliares** (mpv, deno y Python) la primera vez
  que se abre tras descargarla (`audio::release_quarantine`): macOS mata cualquier programa
  auxiliar sin firma de Apple que siga en cuarentena, aunque el usuario ya haya abierto la app
  con «Abrir igualmente». Solo toca archivos de dentro de la app, y solo después de que el
  usuario la haya aprobado. Decisión del agente, que el propietario puede cambiar por la
  alternativa de abajo. Se compila en el ejecutor `macos-15`
  de GitHub: la app pide macOS 15 o posterior (`LSMinimumSystemVersion`, calculado de los binarios).
- **Sin firma de pago** (lo eligió el propietario): firma local («ad hoc») en macOS y ninguna en
  Windows. Las notas de la publicación (`.github/notas-de-version.md`), el README y un
  `Primera vez.txt` dentro del `.dmg` explican cómo abrirlas la primera vez.

## Alternativas descartadas

- **Firmar y notarizar** (Apple Developer, 99 $/año; en Windows, un certificado o Azure Trusted
  Signing): quitaría los avisos al abrir, pero el propietario no tiene esas cuentas.
- **Compilar en el Mac del propietario y subirlo a mano:** el Qt de Homebrew de su Mac (macOS 27)
  haría una app solo para macOS 27, y el instalador de Windows necesita un PC con Windows.
- **`yt-dlp_macos` (binario autónomo de PyInstaller) en vez de Python:** sin yt-dlp residente,
  cada pista Premium pagaría el arranque de yt-dlp entero (3,5–4,2 s en el Mac, 7,2–7,8 s en
  Windows: medidas de [resolucion](../areas/resolucion.md#medidas)); su versión en carpeta,
  que arranca antes, ocupa 124 MB sin comprimir.
- **mpv de Homebrew copiado con sus bibliotecas (dylibbundler):** razonado; el mpv oficial ya trae
  sus bibliotecas y su firma, y no depende de la versión de macOS del Mac que compila más que por
  su `minos`.
- **Explicar en «Primera vez.txt» cómo quitar la cuarentena con `xattr` en la Terminal**, en vez de
  que lo haga la app: un paso más, con la Terminal, para quien la descargue.
- **El Python en `Contents/Helpers`:** `codesign` toma su carpeta `lib/python3.x` (un nombre con
  punto) por un paquete mal formado y no firma la app; en `Contents/Resources` firma y pasa
  `codesign --verify --deep --strict` (probado el 2026-12-04, M4 Pro).
- **App universal (Intel y Apple Silicon):** decisión del agente, que el propietario puede cambiar:
  macOS 27 ya no funciona en Mac con Intel, GitHub retira sus ejecutores Intel y el tamaño casi se
  duplicaría.

## Motivo

El propietario pidió «un ejecutable sencillo de distribuir para Windows en el release de mi
GitHub, igualmente para macOS». La app de macOS que creaba el script dependía de Homebrew (Qt, mpv,
yt-dlp y deno), y el instalador de Windows solo se podía crear en un PC con Windows.

## Consecuencias

- Publicar es subir la versión de `Cargo.toml`, crear la etiqueta y publicar el borrador; nada
  sale sin que el propietario lo publique.
- mpv, yt-dlp, deno y Python van en la versión del día en que se compila. Si YouTube cambia y
  yt-dlp deja de funcionar, se actualiza desde Opciones ([ADR-36](ADR-36-yt-dlp-que-actualiza-la-app.md)) o con
  una versión nueva, que la app ofrece sola ([ADR-38](ADR-38-la-app-se-actualiza-sola.md)).
- Un cambio en cómo se buscan los programas auxiliares se piensa también para
  `Contents/Helpers` de la app de macOS.
- El Python de la app se lanza con `-B`: escribir `.pyc` dentro de la app firmada rompería su sello;
  el script los deja compilados.
- La app se firma de dentro afuera y sin `--deep` (que se mete en el Python): un binario nuevo
  dentro de la app tiene que firmarse antes que ella.
