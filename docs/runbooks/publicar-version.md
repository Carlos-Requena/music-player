# Publicar una versión

Los ejecutables de Windows (instalador y `.zip` portátil) y macOS (`.dmg` para Apple Silicon) los
compila GitHub Actions con [`.github/workflows/publicar.yml`](../../.github/workflows/publicar.yml)
y los deja en un **borrador** de publicación que el propietario revisa y publica
([ADR-30](../decisions/ADR-30-publicar-en-github-con-actions.md)). Nada se publica solo.

## Pasos

1. **Todo unido en `master`** y verificado (AGENTES §8): las publicaciones salen de una etiqueta.
2. **Probar los ejecutables antes (opcional):** en GitHub, Actions › *Publicar versión* ›
   *Run workflow*. Compila los tres archivos y los deja como artefactos del workflow (abajo, en
   la página de la ejecución), sin crear ninguna publicación. Un pull request que toque el
   empaquetado (el workflow, `crear-app-macos.sh`, `crear-instalador-windows.ps1` o
   `scripts/windows/`) lo lanza solo.
3. **Subir la versión** en `Cargo.toml` (`version = "0.2.0"`), con un commit propio
   («Versión 0.2.0»), y `cargo build` para que `Cargo.lock` la recoja.
4. **Etiqueta y envío**, con el visto bueno del propietario:

   ```bash
   git tag -a v0.2.0 -m "Versión 0.2.0"
   ```

   ```bash
   git push origin master v0.2.0
   ```

   La etiqueta tiene que ser `v` + la versión de `Cargo.toml`: si no coinciden, el workflow se
   para en el primer paso.
5. **Esperar** a que termine (unos 20–30 min: Windows instala Qt la primera vez) en
   Actions › *Publicar versión*.
6. **Revisar el borrador** en Releases: los tres archivos, el texto de
   [`.github/notas-de-version.md`](../../.github/notas-de-version.md) (cómo abrirlos la primera
   vez) y, debajo, los cambios desde la anterior. Editarlo si hace falta y pulsar **Publish
   release**.

Al publicarlo, las apps instaladas lo ofrecen solas en menos de un día
([ADR-38](../decisions/ADR-38-la-app-se-actualiza-sola.md)): **no cambies los nombres de los archivos** ni
publiques un borrador que no hayas probado.

## Comprobar lo empaquetado

`scripts/comprobar-app.sh target/Reproductor-<v>-macos-arm64.dmg` (y `comprobar-app.ps1` en Windows) abre la
app empaquetada sin los programas de tu equipo a su alcance y comprueba con `--probe salud` que tiene su
yt-dlp, su deno, su mpv y certificados con los que leer de internet. El workflow lo pasa siempre y, si falla,
no hay borrador. No prueba Premium: eso pide una cuenta (`--probe premium`).

## Qué lleva cada archivo

| Archivo | Lo crea | Dentro |
|---|---|---|
| `Reproductor-<v>-instalador.exe` | `scripts/crear-instalador-windows.ps1` | Programa, Qt, mpv, yt-dlp, deno, ffmpeg y Python embebido ([ADR-24](../decisions/ADR-24-version-de-windows.md), [ADR-25](../decisions/ADR-25-yt-dlp-residente-en-windows.md)) |
| `Reproductor-<v>-windows-portable.zip` | el mismo script, con `-Portable` | La misma carpeta, para usarla sin instalar |
| `Reproductor-<v>-macos-arm64.dmg` | `scripts/crear-app-macos.sh --distribuible` | `Reproductor.app` con Qt y, en `Contents/Helpers`, mpv oficial, deno y Python con yt-dlp |

mpv, yt-dlp, deno y Python son las últimas versiones publicadas el día que se compila: si YouTube
cambia y yt-dlp deja de funcionar, se actualiza desde Opciones o con una versión nueva.

## Errores habituales

| Síntoma | Causa y arreglo |
|---|---|
| «La etiqueta vX no coincide con la versión de Cargo.toml» | Borra la etiqueta (`git push origin :refs/tags/vX` y `git tag -d vX`), corrige `Cargo.toml` y vuelve al paso 4. |
| Windows: `aqt` no encuentra Qt | Esa versión ya no está en el repositorio de Qt: cambia `QT_VERSION` en el workflow (`aqt list-qt windows desktop`). |
| Windows: «Failed to locate XML data for Qt version» | El aqtinstall instalado no entiende la carpeta por arquitectura del repositorio de Qt (`qt6_<v>_msvc2022_64`); el workflow fija un commit de aqtinstall que sí: actualízalo si vuelve a pasar. |
| macOS: «La app sigue enlazando bibliotecas de fuera» | `macdeployqt` no copió algo de Homebrew: la lista dice qué; añade su fórmula a los `-libpath` de `crear-app-macos.sh`. |
| Ya existe una publicación con esa etiqueta | `gh release create` no la pisa: borra el borrador viejo en Releases y relanza el workflow (Re-run jobs). |
