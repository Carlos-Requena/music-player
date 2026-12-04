---
adr: ADR-31
titulo: Internacionalización unificada en JSON (es, en, ja) y traducción de letra solo en español
estado: aceptada
fecha: 2026-12-04
areas: [personalizacion, letra]
---

# ADR-31 · Internacionalización unificada en JSON (es, en, ja) y traducción de letra solo en español

- **Estado:** Aceptada. Amplía [ADR-11](ADR-11-skins-en-json-y-opciones-genericas.md) (opción
  `idioma` en `AppSettings`) y [ADR-18](ADR-18-letra-de-varias-fuentes.md) (traducción y romaji de
  NetEase y Kugou).
- **Registrada:** 2026-12-04
- **Ámbito:** [personalizacion](../areas/personalizacion.md), [letra](../areas/letra.md)

## Decisión

- **Tres idiomas de interfaz:** español (`es`, por defecto), inglés (`en`) y japonés (`ja`), elegidos
  en Opciones › Apariencia mediante la opción `idioma`. Cambiar de idioma actualiza la interfaz al
  momento, sin reiniciar.
- **Un solo formato de diccionarios para QML y Rust:** archivos `i18n/en.json` e `i18n/ja.json`
  (clave = texto original en español, valor = traducción), incrustados en el binario con
  `include_str!` desde `src/i18n.rs`.
  - **En español (`es`):** coste cero. No se parsea ningún JSON ni se asigna tabla en memoria;
    `Theme.t(es)` y `i18n::t(es)` devuelven la propia cadena.
  - **En `en` o `ja`:** `AppSettings.traducciones(idioma)` entrega el JSON a `Theme.qml` (que lo
    parsea una sola vez al cambiar `Theme.lang`) y expone `Theme.t(es)` y `Theme.tf(es, …)`. En Rust,
    `src/i18n.rs` mantiene el idioma activo en un estado compartido actualizado por `AppSettings` y
    expone `i18n::t(es)` y `i18n::tf(es, &[…])` para los errores y avisos visibles al usuario.
- **Comprobación automática en `cargo test`:** las pruebas de `src/i18n.rs` validan que
  `i18n/en.json` e `i18n/ja.json` sean JSON válidos con exactamente las mismas claves, sin valores
  vacíos, con marcadores `{0}`, `{1}`, … coincidentes y que toda cadena literal pasada a
  `Theme.t`/`Theme.tf` en `qml/` o `i18n::t`/`i18n::tf` en `src/` tenga entrada en ambos idiomas.
- **YouTube Music mantiene `hl: "es"`** en `src/ytm.rs` para no romper el análisis de subtítulos,
  secciones ni historial de InnerTube cuando el usuario cambia la interfaz a inglés o japonés.
- **Traducción y romaji de la letra solo en español** (petición explícita del propietario):
  NetEase (`tv=1`, `rv=1`) y Kugou (cabecera `[language:…]` en KRC) traen traducción y romaji;
  `src/lyrics.rs` los adjunta a cada `Line` (`tr` y `roma`), y `qml/LyricsView.qml` los muestra bajo
  la línea **únicamente cuando `Theme.lang === "es"`** (configurable con la opción `letraTraduccion`
  en Opciones › Letra: `si`, `romaji`, `traduccion`, `no`). En inglés o japonés se ocultan siempre.

## Alternativas descartadas

- **`qsTr()` + `QTranslator` (`.ts` / `.qm` con `lupdate` y `lrelease`):** exigiría instalar y
  sincronizar las herramientas de Qt Linguist en macOS, Windows, Linux y CI, separaría las
  traducciones de QML de las de Rust (avisos de `resolver.rs`, `player.rs`, `library.rs`), y haría
  más engorroso el cambio de idioma en caliente y la comprobación automática de claves.
- **Traducir también las peticiones de InnerTube (`hl` dinámico):** cambiar el idioma que devuelve
  YouTube Music alteraría los separadores y nombres de secciones que analiza `src/ytm.rs` y rompería
  la caché local al alternar de idioma.
- **Mostrar traducción/romaji de letra en todos los idiomas:** descartado por instrucción directa
  del propietario («solo si está en español el idioma de la app debe aparecer»).

## Motivo

El propietario pidió soporte de inglés y japonés para la versión 1.0 y añadir la traducción de la
letra disponible en NetEase y Kugou mostrándola únicamente cuando el idioma de la aplicación sea
español.

## Consecuencias

- Añadir una cadena visible nueva en QML o Rust solo requiere envolverla en `Theme.t("…")` o
  `i18n::t("…")` y añadir su entrada en `i18n/en.json` e `i18n/ja.json`; `cargo test` avisa al
  instante si falta en alguno de los dos idiomas.
- Las `optionRows` de `qml/SettingsSheet.qml` mantienen `label: "…"` en español como literal para
  que `scripts/docs.py` siga generando la tabla de opciones del índice, y traducen al pintar con
  `Theme.t(modelData.label)`.
- Los textos largos en japonés e inglés deben caber en `TopNav`, los segmentos de `SettingsSheet` y
  `ContextMenu` sin cortarse; se comprueba con capturas en los tres idiomas.
