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

## Hito 1 · Arreglos clave y paridad diaria (`v0.2.0`)

3. **Carátula animada en Windows**: corregir el formato de la URL local `file:///` en
   `src/player.rs`, incluir `ffmpeg.exe` y `ffprobe.exe` en el instalador y el `.zip` portátil de
   Windows (`scripts/crear-instalador-windows.ps1` y `.github/workflows/publicar.yml`), y verificar
   la reproducción con Qt Multimedia en Windows ([ventana](areas/ventana.md)).
4. **Historia sin pérdidas y metadatos completos**: guardar en
   [Historia](areas/historia.md) la pista en curso al cerrar la app (cuando no llega `Ended`) y
   propagar el álbum real en `plugins::Track.album`.
5. **Acciones de biblioteca y Explorar**: guardar/quitar álbumes en la biblioteca, dar o quitar
   «Me gusta» desde el menú contextual (hoy desde la barra y la mascota) y reforzar Explorar sin
   cuenta de ListenBrainz con una zona de LB Radio sembrada con «Me gusta»
   ([catalogo](areas/catalogo.md), [ADR-19](decisions/ADR-19-explorar-con-listenbrainz.md)).
6. **Resiliencia en uso diario**: avisos claros y accionables cuando caduca la sesión o `yt-dlp`
   falla por cambios de YouTube, y recuperación limpia si el proceso `mpv` se cierra de forma
   inesperada ([resolucion](areas/resolucion.md), [reproduccion](areas/reproduccion.md)).

## Hito 2 · Opciones simplificadas y vistas de colecciones (`v0.3.0`)

7. **Rediseñar y simplificar Opciones** **(decidir)**: la hoja `SettingsSheet.qml` está muy cargada;
   proponer 2–4 alternativas visuales (esenciales arriba y avanzado plegable, presets o agrupación
   más limpia) para reducir ruido sin perder personalización
   ([personalizacion](areas/personalizacion.md)).
8. **Mesa de luz por defecto** para Álbumes y Playlists: cambiar el valor por defecto de
   `vistaColecciones` a `mesa` ([vistas](areas/vistas.md)).
9. **Estilo visual focal para canciones en detalle**: permitir en el detalle de álbumes y playlists
   mostrar las canciones con el estilo visual de píldoras compactas (`FocalTrackPill`) sin activar
   el carrusel móvil de `AlbumFocalHero` ([detalle](areas/detalle.md)).

## Hito 3 · Empaquetado completo, CI y pruebas sin red (`v0.5.0`)

10. **Empaquetado de Linux / CachyOS**: crear `PKGBUILD` (y valorar si incluir artefacto Linux en
    `.github/workflows/publicar.yml`) y medir el coste de la letra y los sombreadores con el
    controlador de CachyOS.
11. **CI en GitHub Actions** (`.github/workflows/ci.yml`): ejecutar en cada PR y push a `master`
    `cargo build --release` sin avisos, `cargo test` (arreglando la carrera de `TMPDIR` en la prueba
    de Discord), `python3 scripts/docs.py check` y una comprobación automática de carga QML.
12. **Pruebas sin red con fixtures sanitizados**: respuestas reales anonimizadas de InnerTube para
    probar `src/ytm.rs`, `src/library.rs`, `src/resolver.rs` y `src/player.rs` sin depender de la
    red.
13. **Barrido de teclado, ventana estrecha y verificaciones**: comprobar `FocusRing` con teclado
    real, `Esc` en Zen, ventana estrecha (~1120 px) en detalle y vistas, y actualizar las fichas de
    área pendientes de registro.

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

- **Sin CI:** `cargo build --release`, `cargo test` y `python3 scripts/docs.py check` se pasan a
  mano (cubierto en Hito 3).
- **Carrera de `TMPDIR` en `cargo test`:** la prueba de Discord altera `TMPDIR` para todo el
  proceso ([TRAMPAS.md](TRAMPAS.md#compilación-y-cxx-qt)).
- **Sin pruebas de lo que habla con la red** (`ytm.rs`, `library.rs`, `resolver.rs`, `player.rs`):
  dependen de `--probe` y de capturas (cubierto en Hito 3).
- **Carátula animada rota en Windows:** URL `file://` mal formada en `src/player.rs` y ausencia de
  `ffmpeg.exe` en el paquete por defecto (cubierto en Hito 1).
- **Verificaciones sin registrar:** varias fichas aún marcan «sin registrar» o no recogen las
  pruebas recientes en Windows y Linux; se actualizan al tocar cada área.
