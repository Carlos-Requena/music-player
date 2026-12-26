---
area: mias
titulo: Etiquetas y listas que se hacen solas
resumen: Palabras tuyas en las canciones y listas que se calculan al abrirlas con unas reglas dichas en una frase.
archivos: [src/mias.rs, src/historia/analitica/reglas.rs, qml/Reglas.qml, qml/Frase.qml, qml/HojaReglas.qml, qml/HojaEtiquetas.qml]
opciones: []
adr: [ADR-46]
---

# Etiquetas y listas que se hacen solas

Lo que el propietario escribe sobre su música, siempre en local. A las etiquetas se llega con clic derecho › «Guardar en…» ›
«Etiquetas…»; a las listas, en Playlists.

## Qué hace

- **Etiquetas:** en una canción o en varias marcadas, una hoja con las que ya se usan (marcar, desmarcar,
  renombrar, borrar entera con dos pulsaciones) y un campo para una nueva. Con varias canciones, la marca tenue dice que
  solo la llevan algunas. No se pintan en las filas: se ven en la hoja y en la franja de filtro
  ([catalogo](catalogo.md)), que filtra por una.
- **Listas que se hacen solas:** «Canciones en [japonés] que he oído [más de] [10] veces, pero no en [3] [meses]
  [+ otra regla]. Van [al azar, distintas cada día], [25 como mucho].» Lo resaltado se pulsa y se cambia; los números se
  escriben o van con `↑ ↓`; `Supr` quita la regla. Debajo, carátulas y cuántas salen ahora mismo.
- Van en Playlists, delante de las de la cuenta y también sin sesión, con «Se hace sola» como subtítulo. Se abren en el
  [detalle](detalle.md) normal; «Guardar como playlist» crea una fija en YouTube Music.
- **Reglas:** veces oída, última vez, primera vez, época, hora del día, idioma del título, artista, con o sin etiqueta, si
  se salta, dispositivo y descargada. Orden: más oídas, más olvidadas o al azar (la misma todo el día). Tope: 25, 50,
  100 o todas.
- **Tres para empezar** (Las que echo de menos, Recién descubiertas, De madrugada) en una lista nueva y vacía; ninguna
  se crea sola.

## Reglas y decisiones

- **Una frase** (elegido por el propietario entre tres, [ADR-46](../decisions/ADR-46-etiquetas-y-listas-son-datos-del-propietario.md)).
- **Son datos del propietario:** `etiquetas.json` y `listas.json` en `<config>/musicplayer/`. Se escriben de una vez; uno
  que está pero no se puede leer se aparta como `.json.roto<n>`, y si ni eso se puede, no se escribe encima en esa sesión.
- **Una etiqueta es de la obra** (`fusion::clave_obra`), no del vídeo: vale para la misma canción en otra edición. Se
  guarda lo justo para reproducirla.
- **En la copia de los ajustes se suman** ([personalizacion](personalizacion.md)): traer nunca quita ni cambia. Una lista
  con el mismo `id` y distinta entra aparte. Deshacer quita solo lo que se sumó.
- **Los valores van siempre como parámetros**; en el SQL solo entran textos fijos del código. Una regla que esta versión no conoce
  se guarda y no cuenta.
- **Solo sale lo que puede sonar** (con `videoId`).

## Cómo funciona

- `reglas::lista` recorre el índice una vez, con una fila por obra (veces, fechas, franjas, saltos, dispositivos y épocas
  pedidas), y filtra en Rust. Lo etiquetado y lo descargado que no ha sonado se añade si se pregunta por ello.
- «Suele sonar» en una franja es el 40 % de sus escuchas de hora conocida. «Me la salto a menudo», dos veces o más y la
  mitad de las que suena. Un título solo con kanji es japonés si su artista usa kana en otros.
- `Reglas.frase` ordena las reglas y pone los conectores de cada idioma: en español e inglés, lo que califica va pegado
  («de YOASOBI en japonés») y las oraciones detrás, con comas y «y»; en japonés, todo delante de 曲. `Frase` las pinta
  palabra a palabra en un `Flow`.

## Interfaz

`Mias` (singleton): `etiquetas` y `listas` (JSON), `etiquetasDe(pistas)`, `conEtiqueta(pistas, etiqueta)`,
`etiquetar`, `renombrarEtiqueta` (también en las reglas), `borrarEtiqueta`, `guardarLista` y `borrarLista`. Las canciones
las da `Historia.loadLista(lista, para)` → `listaHecha`, y la muestra de la hoja, `Historia.loadPrevia` → `previaJson`.

## Medidas

| Qué | Cuánto | Cuándo |
|---|---|---|
| Lista con cinco reglas, 87 844 escuchas | 78 ms | 2026-12-26, Mac, release, `--probe historia carga` |

## Archivos

| Archivo | Qué hay |
|---|---|
| `src/mias.rs` | Etiquetas y listas: guardar, fusionar y el puente `Mias` |
| `src/historia/analitica/reglas.rs` | Qué canciones cumplen unas reglas |
| `qml/Reglas.qml` | Tipos de regla, valores y la frase en cada idioma |
| `qml/Frase.qml` | La frase con sus fichas |
| `qml/HojaReglas.qml` | Crear o cambiar una lista |
| `qml/HojaEtiquetas.qml` | Poner, renombrar y borrar etiquetas |

### Dónde está cada cosa

| Qué | Dónde |
|---|---|
| Sumar lo de otro equipo y deshacerlo | [`fusiona`](../../src/mias.rs), [`quita`](../../src/mias.rs) |
| Una regla nueva | [`Regla`](../../src/historia/analitica/reglas.rs), [`tipos`](../../qml/Reglas.qml), [`trozo`](../../qml/Reglas.qml) |
| Conectores de la frase | [`frase`](../../qml/Reglas.qml) |
| Abrir, poner o guardar una lista | [`haceConRegla`](../../qml/Main.qml) |

## Dependencias

- **[historia](historia.md)** (`escritura`, `clave_obra`, índice SQLite): de donde salen las canciones.
- **[catalogo](catalogo.md)** (`ytm::Track`, `Catalog`): la forma de una canción y la franja de filtro.
- **[descargas](descargas.md)** (`descargas::pistas`, `miniatura_publica`): la regla «descargadas».
- **[interfaz-comun](interfaz-comun.md)** (`Hoja`, `ChoiceRow`, `PillButton`, `TextField`): las hojas.
- **[personalizacion](personalizacion.md)** (`write_atomic`, `Theme`): escribir de una vez y los textos.
- **La usan:** [ventana](ventana.md) (las hojas, los menús y abrir una lista), [catalogo](catalogo.md) (el filtro por etiqueta), [personalizacion](personalizacion.md) (la copia de los ajustes) e [historia](historia.md) (`canciones_de`).

## Estado actual

- **Última verificación:** 2026-12-26, etiquetas y listas en la app, con ratón y con teclado, en los tres idiomas, y la copia
  entre dos equipos ([historial](../history/verificacion/mias.md)).
- **Pruebas:** `mod tests` de `src/mias.rs` y `src/historia/analitica/reglas.rs`.
- **Sin verificar:** con la historia real del propietario; «Guardar como playlist» en una cuenta; Windows y Linux.
- **Historial:** [docs/history/verificacion/mias.md](../history/verificacion/mias.md).
