# Decisiones de arquitectura (ADR)

Una decisión por archivo: qué se decidió, qué se descartó, por qué y qué consecuencias tiene.
Sirve para no reabrir una decisión sin un motivo nuevo. El detalle de cada área está en su ficha
([docs/areas/](../areas/)); aquí van las decisiones que cruzan la arquitectura o que fijó el
propietario. Cómo se escribe una: [runbooks/registrar-decision.md](../runbooks/registrar-decision.md)
y [la plantilla](../templates/adr.md).

**Estados:** *aceptada* (vigente) · *ampliada por ADR-NN* (vigente, pero otra la completa o cambia
una parte) · *sustituida por ADR-NN* (ya no vale; manda la nueva). El texto de una ADR no se
reescribe: si algo cambia, se añade otra y se actualiza el estado de la antigua.

## Índice

<!-- generado:adr -->
> Esta tabla se genera con `python3 scripts/docs.py index`. No la edites a mano: se pierde al regenerarla.

| ADR | Decisión | Estado | Áreas | Registrada |
|---|---|---|---|---|
| [ADR-01](ADR-01-qt-qml-y-rust.md) | Qt 6 / QML para la interfaz y Rust con cxx-qt para el núcleo | aceptada | — | 2026-11-13 |
| [ADR-02](ADR-02-mpv-en-proceso-aparte.md) | mpv en un proceso aparte, controlado por su socket IPC JSON | aceptada | [reproduccion](../areas/reproduccion.md) | 2026-11-13 |
| [ADR-03](ADR-03-via-rapida-y-yt-dlp-de-respaldo.md) | Vía rápida por la API /player con el cliente de visionOS, y yt-dlp de respaldo | aceptada | [resolucion](../areas/resolucion.md) | 2026-11-13 |
| [ADR-04](ADR-04-json-hacia-qml.md) | Datos estructurados de Rust a QML como JSON en una propiedad QString | aceptada | [catalogo](../areas/catalogo.md) | 2026-11-13 |
| [ADR-05](ADR-05-precarga-de-urls.md) | Precargar la URL de lo que probablemente se va a pedir | aceptada | [resolucion](../areas/resolucion.md) | 2026-11-13 |
| [ADR-06](ADR-06-canciones-por-la-pagina-de-la-lista.md) | Canciones de un álbum o playlist desde su página VL, no desde la cola next | aceptada | [catalogo](../areas/catalogo.md) | 2026-11-14 |
| [ADR-07](ADR-07-inicio-de-sesion-en-proceso-aparte.md) | La ventana de inicio de sesión va en un proceso aparte; el reproductor no carga ningún motor web | aceptada | [sesion](../areas/sesion.md) | 2026-11-14 |
| [ADR-08](ADR-08-yt-dlp-residente.md) | yt-dlp residente para no pagar el arranque de Python en cada pista | aceptada | [resolucion](../areas/resolucion.md) | 2026-11-13 |
| [ADR-09](ADR-09-cache-de-secciones-en-disco.md) | Cada sección se guarda en disco y se muestra al abrir mientras llega la nueva | aceptada | [catalogo](../areas/catalogo.md) | 2026-11-13 |
| [ADR-10](ADR-10-mini-reproductor-oculta-la-ventana.md) | El mini reproductor oculta la ventana grande y libera su memoria gráfica | aceptada | [ventana](../areas/ventana.md) | 2026-11-13 |
| [ADR-11](ADR-11-skins-en-json-y-opciones-genericas.md) | Skins en JSON y opciones de disposición como un mapa clave → valor | aceptada | [personalizacion](../areas/personalizacion.md) | 2026-11-13 |
| [ADR-12](ADR-12-historial-con-los-avisos-del-reproductor.md) | Registrar las escuchas con los avisos del reproductor de YouTube Music, activado por defecto | aceptada | [historial](../areas/historial.md) | 2026-11-14 |
| [ADR-13](ADR-13-letra-de-lrclib-con-un-solo-gestor.md) | Letra de LRCLIB y un solo gestor de clics para toda la vista, sin hover | ampliada por ADR-18 | [letra](../areas/letra.md) | 2026-11-14 |
| [ADR-14](ADR-14-lomos-con-matrices-propias.md) | La estantería Lomos con matrices 3D propias y funciones continuas | aceptada | [vistas](../areas/vistas.md) | 2026-11-13 |
| [ADR-15](ADR-15-plugins-en-un-hilo-propio.md) | Los plugins reciben los eventos del reproductor en un hilo propio | aceptada | [plugins](../areas/plugins.md) | 2026-11-13 |
| [ADR-16](ADR-16-documentacion-por-areas.md) | Documentación por áreas, una fuente por tema y comprobada con scripts/docs.py | aceptada | — | 2026-11-15 |
| [ADR-17](ADR-17-fondo-fluido-con-sombreador-propio.md) | El fondo «Fluido» es un sombreador propio, precompilado con qsb y guardado en el repositorio | aceptada | [personalizacion](../areas/personalizacion.md) | 2026-11-16 |
| [ADR-18](ADR-18-letra-de-varias-fuentes.md) | Letra de varias fuentes (LRCLIB, NetEase y Kugou), pedidas a la vez y elegidas en la interfaz | aceptada | [letra](../areas/letra.md) | 2026-11-16 |
| [ADR-19](ADR-19-explorar-con-listenbrainz.md) | Explorar muestra las recomendaciones de ListenBrainz (Troi) pedidas a su API desde Rust | ampliada por ADR-20 | [catalogo](../areas/catalogo.md), [plugins](../areas/plugins.md) | 2026-11-17 |
| [ADR-20](ADR-20-fuente-de-explorar-a-elegir.md) | La fuente de Explorar se elige en Opciones (ListenBrainz por defecto o YouTube Music) | aceptada | [catalogo](../areas/catalogo.md) | 2026-11-17 |
| [ADR-21](ADR-21-caratula-animada-de-apple-music.md) | La carátula animada se toma de la página pública de Apple Music y se reproduce con Qt Multimedia desde la caché | aceptada | [ventana](../areas/ventana.md) | 2026-11-20 |
| [ADR-22](ADR-22-explorar-por-categorias-con-recomendados.md) | Explorar se muestra por categorías y empieza por «Recomendados», sacada del Inicio de YouTube Music | aceptada | [catalogo](../areas/catalogo.md), [vistas](../areas/vistas.md) | 2026-11-21 |
| [ADR-23](ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md) | La interfaz se unifica con medidas de Theme, piezas comunes y la regla de dos | aceptada | [interfaz-comun](../areas/interfaz-comun.md), [personalizacion](../areas/personalizacion.md), [vistas](../areas/vistas.md), [ventana](../areas/ventana.md), [detalle](../areas/detalle.md), [reproduccion](../areas/reproduccion.md) | 2026-11-21 |
| [ADR-24](ADR-24-version-de-windows.md) | Windows con el mismo código, WebView2 para iniciar sesión y un instalador por usuario con mpv, yt-dlp y deno dentro | ampliada por ADR-25 | [sesion](../areas/sesion.md), [reproduccion](../areas/reproduccion.md), [plugins](../areas/plugins.md), [resolucion](../areas/resolucion.md) | 2026-11-22 |
| [ADR-25](ADR-25-yt-dlp-residente-en-windows.md) | yt-dlp residente también en Windows, con un Python embebido en el instalador | ampliada por ADR-30 | [resolucion](../areas/resolucion.md) | 2026-11-22 |
| [ADR-26](ADR-26-movimiento-interaccion-y-microinteracciones.md) | Sistema de movimiento, microinteracciones y norma de cero emojis en la interfaz | aceptada | [interfaz-comun](../areas/interfaz-comun.md), [personalizacion](../areas/personalizacion.md), [ventana](../areas/ventana.md), [vistas](../areas/vistas.md), [detalle](../areas/detalle.md), [reproduccion](../areas/reproduccion.md), [mascotas](../areas/mascotas.md), [letra](../areas/letra.md) | 2026-12-04 |
| [ADR-27](ADR-27-historia-local-con-diario-y-sqlite.md) | Historia local con diarios de solo añadir y un índice SQLite reconstruible | ampliada por ADR-40 | [historia](../areas/historia.md) | 2026-12-04 |
| [ADR-28](ADR-28-fusion-de-fuentes-de-escucha.md) | Las escuchas de varias fuentes se fusionan por reglas, y gana la mejor fuente de cada campo | aceptada | [historia](../areas/historia.md) | 2026-12-04 |
| [ADR-29](ADR-29-decorados-en-carpeta.md) | Los decorados son ilustraciones en carpeta, aparte de skins y mascotas, recortadas por luz con un sombreador propio | aceptada | [personalizacion](../areas/personalizacion.md), [ventana](../areas/ventana.md), [letra](../areas/letra.md), [reproduccion](../areas/reproduccion.md) | 2026-12-04 |
| [ADR-30](ADR-30-publicar-en-github-con-actions.md) | Ejecutables de Windows y macOS en las publicaciones de GitHub, compilados por GitHub Actions y sin firma de pago | aceptada | [reproduccion](../areas/reproduccion.md), [resolucion](../areas/resolucion.md) | 2026-12-04 |
| [ADR-31](ADR-31-internacionalizacion-unificada.md) | Internacionalización unificada en JSON (es, en, ja) y traducción de letra solo en español | aceptada | [personalizacion](../areas/personalizacion.md), [letra](../areas/letra.md) | 2026-12-04 |
| [ADR-33](ADR-33-interfaz-vuelo.md) | Interfaz «Vuelo», una cápsula que cambia de forma y todo responde al ratón | ampliada por ADR-37 | [ventana](../areas/ventana.md), [reproduccion](../areas/reproduccion.md), [vistas](../areas/vistas.md), [detalle](../areas/detalle.md), [historia](../areas/historia.md), [letra](../areas/letra.md), [interfaz-comun](../areas/interfaz-comun.md), [personalizacion](../areas/personalizacion.md), [mascotas](../areas/mascotas.md) | 2026-12-23 |
| [ADR-34](ADR-34-descargas-en-el-equipo.md) | Descargas en la carpeta de datos, que el resolutor da antes que la red | aceptada | [descargas](../areas/descargas.md), [resolucion](../areas/resolucion.md), [reproduccion](../areas/reproduccion.md), [catalogo](../areas/catalogo.md) | 2026-12-23 |
| [ADR-35](ADR-35-cerrar-sin-parar-y-recordar-la-sesion.md) | Cerrar la ventana no para la música y la sesión se recuerda | aceptada | [ventana](../areas/ventana.md), [reproduccion](../areas/reproduccion.md) | 2026-12-24 |
| [ADR-36](ADR-36-yt-dlp-que-actualiza-la-app.md) | Un yt-dlp propio que la app actualiza desde GitHub | aceptada | [resolucion](../areas/resolucion.md), [personalizacion](../areas/personalizacion.md) | 2026-12-24 |
| [ADR-37](ADR-37-la-capsula-no-se-mueve.md) | En la cápsula nada de lo que se ve cambia de sitio | aceptada | [reproduccion](../areas/reproduccion.md), [ventana](../areas/ventana.md) | 2026-12-24 |
| [ADR-38](ADR-38-la-app-se-actualiza-sola.md) | La app avisa de una versión nueva y se cambia a sí misma con un clic | aceptada | [personalizacion](../areas/personalizacion.md), [ventana](../areas/ventana.md) | 2026-12-24 |
| [ADR-39](ADR-39-suena-ya-y-premium-toma-el-relevo.md) | Con Premium, la canción suena ya y la calidad Premium toma el relevo | aceptada | [reproduccion](../areas/reproduccion.md), [resolucion](../areas/resolucion.md) | 2026-12-24 |
| [ADR-40](ADR-40-la-historia-se-vive-y-tu-ano-es-una-travesia.md) | La Historia es un sitio al que volver y «Tu año», una travesía por el río | aceptada | [historia](../areas/historia.md) | 2026-12-24 |
| [ADR-41](ADR-41-la-letra-va-recta.md) | La letra va recta y se funde en los bordes | aceptada | [letra](../areas/letra.md), [ventana](../areas/ventana.md) | 2026-12-24 |
| [ADR-42](ADR-42-salida-de-audio-y-ecualizador-por-salida.md) | La salida de audio se elige en la app y puede tener su ecualizador | aceptada | [reproduccion](../areas/reproduccion.md) | 2026-12-26 |
| [ADR-43](ADR-43-lo-que-oyes-se-guarda-solo.md) | Lo que oyes se guarda solo, en la caché y con tope | aceptada | [descargas](../areas/descargas.md), [resolucion](../areas/resolucion.md), [reproduccion](../areas/reproduccion.md) | 2026-12-26 |
| [ADR-44](ADR-44-los-ajustes-viajan-con-un-clic.md) | Los ajustes viajan a otro equipo con un clic y sin nada privado | aceptada | [personalizacion](../areas/personalizacion.md), [historia](../areas/historia.md) | 2026-12-26 |
| [ADR-45](ADR-45-cada-cancion-se-analiza-una-vez.md) | Cada canción se analiza una vez, y la siguiente se baja entera antes de que le toque | aceptada | [reproduccion](../areas/reproduccion.md), [descargas](../areas/descargas.md) | 2026-12-26 |
| [ADR-46](ADR-46-etiquetas-y-listas-son-datos-del-propietario.md) | Etiquetas y listas con reglas son datos del propietario, en local, y viajan sumándose | aceptada | [mias](../areas/mias.md), [historia](../areas/historia.md), [personalizacion](../areas/personalizacion.md) | 2026-12-26 |
| [ADR-47](ADR-47-el-dj-marca-lo-suyo-y-no-toca-lo-tuyo.md) | El DJ invitado marca lo suyo en la cola y no toca lo tuyo | aceptada | [reproduccion](../areas/reproduccion.md), [mascotas](../areas/mascotas.md), [historia](../areas/historia.md) | 2026-12-26 |
| [ADR-48](ADR-48-lo-tuyo-en-inicio-y-filas-que-se-reconocen.md) | Lo tuyo en Inicio va arriba, y sus filas se reconocen por su clase y no por su rótulo | aceptada | [vistas](../areas/vistas.md), [catalogo](../areas/catalogo.md), [personalizacion](../areas/personalizacion.md) | 2026-12-26 |
| [ADR-49](ADR-49-la-velocidad-separa-el-reloj-de-la-cancion.md) | La velocidad y el tono son de la sesión, y separan los segundos de reloj de los de canción | aceptada | [reproduccion](../areas/reproduccion.md), [letra](../areas/letra.md), [plugins](../areas/plugins.md) | 2026-12-26 |
| [ADR-50](ADR-50-la-edicion-de-aqui-por-el-disco.md) | Una canción guardada en la edición de otro país suena por la de aquí, emparejadas por su disco | aceptada | [resolucion](../areas/resolucion.md), [reproduccion](../areas/reproduccion.md), [catalogo](../areas/catalogo.md) | 2026-12-26 |
| [ADR-51](ADR-51-opciones-portada-y-una-linea-por-opcion.md) | Opciones se abre en una portada, y cada opción es una línea que dice cómo está | aceptada | [personalizacion](../areas/personalizacion.md), [interfaz-comun](../areas/interfaz-comun.md), [ventana](../areas/ventana.md) | 2026-12-26 |
<!-- /generado -->
