# Hoja de ruta hacia `v1.0.0`

Plan ordenado para llevar el reproductor a su versión **1.0** cubriendo los tres sistemas de
escritorio (**macOS**, **Windows** y **Linux / CachyOS**), manteniendo las prioridades del proyecto
(memoria baja · respuesta instantánea · personalización · estética) y la distribución en GitHub
Releases sin firma de pago ([ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md)).

Lo marcado **(decidir)** necesita una decisión del propietario antes de empezar; en diseño, con
2–4 alternativas ([AGENTES §6](AGENTES.md#6-normas-de-interfaz)). Lo ya hecho está en el
[changelog técnico](history/CHANGELOG-TECNICO.md).

## Hito 0 · Base limpia (`v0.1.x`)

1. Cerrar la publicación de `v0.1.0` en GitHub Releases y comprobar los artefactos generados por
   Actions (`.dmg`, `.exe` y `.zip` portátil).
2. Dejar al día [EN-CURSO.md](EN-CURSO.md) (retirando las ramas ya integradas en `master`),
   purgar ramas/worktrees antiguos ya unidos y registrar en las fichas de área las verificaciones ya
   hechas por el propietario en Windows y Linux.

## Hito 1 · Arreglos clave y paridad diaria (`v0.2.0`) · unido en `master`

- Carátula animada en Windows (`animada::file_url`, borrado previo a `fs::rename`, `ffmpeg.exe`/`ffprobe.exe` y `plugins\multimedia` en el instalador/portable de Windows), cierre limpio de Historia al salir + `album` en `plugins::Track`, guardar álbumes y «Me gusta» en menú contextual, Explorar sin cuenta ListenBrainz y resiliencia de sesión/`yt-dlp`/`mpv` (pendiente prueba en Windows real y con sesión real).

## Hito 2 · Opciones simplificadas y vistas de colecciones (`v0.3.0`) · unido en `master`

- Rediseño de Opciones (`SettingsSheet.qml`, Propuesta A: Esencial + Avanzado + categoría `Letra` + buscador instantáneo), **Mesa de luz** como vista por defecto de Álbumes y Playlists (`vistaColecciones = mesa`), y estilo visual **Píldoras** (`FocalTrackPill`) para canciones en detalle de álbumes y playlists sin carrusel móvil.

## Hito 3 · Empaquetado completo, CI y pruebas sin red (`v0.5.0`) · hecho en `feature/hito-3-ci-y-empaquetado`

- `scripts/arch/PKGBUILD` + `musicplayer.desktop` documentados en [COMPILAR.md](../COMPILAR.md),
  `.github/workflows/ci.yml` (`docs.py check`, `bash -n`, BOM PowerShell, `RUSTFLAGS="-D warnings"`,
  `cargo test` y smoke test QML sin ventana en Linux y macOS), prueba de Discord aislada sin mutar
  `TMPDIR`, y pruebas sin red con fixtures sanitizados para `src/ytm.rs`, `src/library.rs`,
  `src/resolver.rs` y `src/player.rs` (pendiente ejecutar `makepkg -si` en CachyOS y comprobar
  el primer pase del CI en GitHub).

## Hito 4 · Idiomas (`es`, `en`, `ja`) y traducción de letra (`v0.7.0`)

14. **Sistema de internacionalización (ADR)**: definir cómo se traducen de forma unificada QML y las
    cadenas generadas en Rust (errores, categorías, opciones y textos/fechas de Historia), con
    cambio de idioma en caliente y verificación automática de claves faltantes en `scripts/docs.py`.
15. **Interfaz en inglés y japonés**: extraer y traducir todos los textos a `en` y `ja`, añadir
    selector de idioma en Opciones y revisar anchos de pestañas/botones y saltos de línea CJK.
16. **Traducción y romaji de la letra** (NetEase y Kugou): mostrarlos **solo cuando el idioma de la
    interfaz esté en español** ([letra](areas/letra.md)).

## Hito 5 · Rendimiento, skins claras y acabado de producto (`v0.8.0`)

17. **Memoria al minimizar en macOS** **(decidir)**: destruir y recrear la ventana principal o pasar
    al mini reproductor automáticamente al minimizar ([ventana](areas/ventana.md)).
18. **Auditoría de rendimiento en release**: actualizar las medidas globales de
    [ARCHITECTURE.md](ARCHITECTURE.md#memoria-y-arranque) y de las fichas (arranque, reposo,
    reproducción, Fluido, Órbita, Río Cromático e Historia).
19. **Skins claras**: añadir tokens para los velos y fondos de superposición que asumen fondo oscuro
    ([personalizacion](areas/personalizacion.md)).
20. **Acabado 1.0**: sección «Acerca de» en Opciones (versión, versiones de `mpv`/`yt-dlp`,
    comprobación discreta opcional de nueva versión en GitHub y copia de diagnóstico), primer
    arranque limpio sin sesión, sincronización de versión con `login/Cargo.toml` y plugin opcional
    de notificaciones ([plugins](areas/plugins.md)).

## Hito 6 · Release Candidate y `v1.0.0` (`v0.9.0-rc1` → `v1.0.0`)

21. **Congelación de funciones (`v0.9.0-rc1`)**: uso diario real en macOS, Windows y Linux/CachyOS
    (solo arreglos) y validación de instalación limpia de todos los paquetes finales.
22. **Documentación y publicación `v1.0.0`**: revisar [README.md](../README.md),
    [COMPILAR.md](../COMPILAR.md), [ARCHITECTURE.md](ARCHITECTURE.md) y
    `.github/notas-de-version.md` con capturas actualizadas, etiquetar `v1.0.0` y publicar en GitHub
    Releases.

## Posterior a 1.0 (`v1.1+`)

Hitos separados para no bloquear la salida de `v1.0.0`:

- **Versión para la TV (webOS)**: extraer el núcleo sin Qt a un crate aparte, servidor HTTP local,
  app web y empaquetado `.ipk` ([EN-CURSO.md](EN-CURSO.md)).
- **Editor de disposición** **(decidir)**: arrastrar, ocultar y redimensionar paneles (letra, cola,
  barra, navegación) sobre la propia ventana, guardando en `opciones`
  ([personalizacion](areas/personalizacion.md)).
- **Skins con QML propio** **(decidir)**: sustituir componentes enteros, no solo colores.
- **libmpv embebido**: evaluar solo si la auditoría del Hito 5 muestra que los ~20 MB del proceso
  `mpv` merecen cambiar [ADR-02](decisions/ADR-02-mpv-en-proceso-aparte.md).
- **Ampliaciones de Historia**: excluir contextos (P5), unir o separar obras a mano (I8), resumen
  semanal y estacional (R20, R21) ([historia](areas/historia.md)).

## Deuda conocida

Lo que falta para poder confiar en un cambio sin probarlo todo a mano. Si tu tarea toca uno de
estos puntos, no lo empeores ([AGENTES §10](AGENTES.md#10-deuda-conocida-no-la-empeores)).

- **Verificaciones reales pendientes en Windows/Linux y con sesión**: varias fichas aún tienen
  puntos marcados en «Sin verificar» (carátula animada en Windows tras el arreglo, acciones con
  sesión real, `makepkg -si` y medidas de CPU de la letra en CachyOS); se cierran al probar en cada
  equipo y en el RC del Hito 6.
- **Barrido de teclado y ventana estrecha (~1120 px)**: `FocusRing` con teclado real, `Esc` en Zen
  y diseño en 1120 px en detalle y vistas.
