# Índice de la documentación

Qué leer para cada tarea. Las tablas a partir de [Áreas](#áreas) las escribe
`python3 scripts/docs.py index` desde el código y el frontmatter de las fichas, y
`python3 scripts/docs.py check` falla si se desfasan.

## Por tarea

| Quiero… | Lee, en este orden |
|---|---|
| Entender el proyecto desde cero (no sé Rust ni QML) | [GUIA](GUIA.md) → [ARCHITECTURE](ARCHITECTURE.md) |
| Cambiar algo de un área | Su ficha ([áreas](#áreas); si solo sabes el archivo, [archivo → área](#archivo--área)) → la sección de [TRAMPAS](TRAMPAS.md) que toque → [verificar-interfaz](runbooks/verificar-interfaz.md) o [verificar-reproduccion](runbooks/verificar-reproduccion.md) |
| Tocar algo que usan varias áreas (`Main.qml`, `Catalog.qml`, `Theme.qml`, `player.rs`) | [Dependencias](#dependencias-entre-áreas) (quién lo usa) → las fichas de esas áreas → [ARCHITECTURE](ARCHITECTURE.md) |
| Añadir una opción | [nueva-opcion](runbooks/nueva-opcion.md) |
| Añadir un color a las skins | [nuevo-color-de-skin](runbooks/nuevo-color-de-skin.md) |
| Añadir un archivo QML o un puente de Rust | [nuevo-componente](runbooks/nuevo-componente.md) |
| Añadir animaciones, gestos o iconos en QML | [DISENO-Y-MOVIMIENTO](DISENO-Y-MOVIMIENTO.md) → [TRAMPAS](TRAMPAS.md#qt-quick-y-qml) |
| Empezar algo que no encaja en ningún área | [nueva-area](runbooks/nueva-area.md) → [plantilla](templates/area.md) |
| Tomar una decisión de arquitectura | [decisions/](decisions/README.md) (¿ya está decidido?) → [registrar-decision](runbooks/registrar-decision.md) |
| Probar la interfaz sin tocar mis datos | [verificar-interfaz](runbooks/verificar-interfaz.md) |
| Probar que suena, o por qué no suena una pista | [verificar-reproduccion](runbooks/verificar-reproduccion.md) → [resolucion](areas/resolucion.md) |
| Probar con sesión | [probar-sesion](runbooks/probar-sesion.md) |
| Probar Discord o Last.fm | [probar-plugins](runbooks/probar-plugins.md) |
| Medir memoria o CPU | [medir-rendimiento](runbooks/medir-rendimiento.md) → la sección «Medidas» de la ficha |
| Retomar una tarea a medias (otra sesión, contexto compactado) | [EN-CURSO](EN-CURSO.md) → [retomar-trabajo](runbooks/retomar-trabajo.md) |
| Saber qué falta y en qué orden | [ROADMAP](ROADMAP.md) |
| Saber por qué algo es como es, o qué medía antes | La ficha («Reglas y decisiones») → su ADR → [history/](history/README.md) |
| Compilar e instalar la app | [COMPILAR](../COMPILAR.md) |
| Probar en un PC lo que solo pasa en Windows | [probar-windows](runbooks/probar-windows.md) |
| Publicar una versión (ejecutables de Windows y macOS en GitHub) | [publicar-version](runbooks/publicar-version.md) → [ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md) |

## Áreas

<!-- generado:areas -->
> Esta tabla se genera con `python3 scripts/docs.py index`. No la edites a mano: se pierde al regenerarla.

| Área | Qué es | Opciones | ADR |
|---|---|---|---|
| [Catálogo de YouTube Music](areas/catalogo.md) | Secciones (Inicio, Explorar, Álbumes, Playlists, Me gusta, Historial), búsqueda, detalle abierto y categorías de playlists, pedidos a InnerTube (Explorar, a ListenBrainz si se elige) y publicados como JSON. | `categoria`, `categorias`, `explorarFuente`, `orden:*` | [ADR-04](decisions/ADR-04-json-hacia-qml.md), [ADR-06](decisions/ADR-06-canciones-por-la-pagina-de-la-lista.md), [ADR-09](decisions/ADR-09-cache-de-secciones-en-disco.md), [ADR-19](decisions/ADR-19-explorar-con-listenbrainz.md), [ADR-20](decisions/ADR-20-fuente-de-explorar-a-elegir.md), [ADR-22](decisions/ADR-22-explorar-por-categorias-con-recomendados.md), [ADR-34](decisions/ADR-34-descargas-en-el-equipo.md), [ADR-48](decisions/ADR-48-lo-tuyo-en-inicio-y-filas-que-se-reconocen.md), [ADR-50](decisions/ADR-50-la-edicion-de-aqui-por-el-disco.md) |
| [Descargas](areas/descargas.md) | Guarda canciones, álbumes y playlists en el equipo (audio, carátula y letra) para oírlos sin conexión o aunque YouTube los retire, con un efecto propio mientras bajan. | `descargaEfecto`, `guardarOido` | [ADR-34](decisions/ADR-34-descargas-en-el-equipo.md), [ADR-43](decisions/ADR-43-lo-que-oyes-se-guarda-solo.md), [ADR-45](decisions/ADR-45-cada-cancion-se-analiza-una-vez.md) |
| [Detalle e inspeccionar](areas/detalle.md) | Detalle de un álbum, playlist o artista con Reproducir y Aleatorio, y el modo inspeccionar que gira la caja, la abre y saca el disco. | `detalleAlbum`, `fichasAlbum`, `fichasPlaylist`, `cancionesDetalle` | [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md) |
| [Historia musical](areas/historia.md) | Registro local de lo que escuchas (en esta app, en el móvil y en el pasado importado), fusionado en una sola línea temporal con recopilaciones mensuales, patrones, hitos y «Tu año». | `historia`, `historiaCarpeta`, `rioFlujo`, `tuAnoMusica` | [ADR-27](decisions/ADR-27-historia-local-con-diario-y-sqlite.md), [ADR-28](decisions/ADR-28-fusion-de-fuentes-de-escucha.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-40](decisions/ADR-40-la-historia-se-vive-y-tu-ano-es-una-travesia.md), [ADR-44](decisions/ADR-44-los-ajustes-viajan-con-un-clic.md), [ADR-46](decisions/ADR-46-etiquetas-y-listas-son-datos-del-propietario.md), [ADR-47](decisions/ADR-47-el-dj-marca-lo-suyo-y-no-toca-lo-tuyo.md) |
| [Registro de escuchas](areas/historial.md) | Apunta en el historial de YouTube Music lo que suena, con los mismos avisos que manda su reproductor, sin retrasar el arranque. | `historial` | [ADR-12](decisions/ADR-12-historial-con-los-avisos-del-reproductor.md) |
| [Piezas comunes de la interfaz](areas/interfaz-comun.md) | Vidrio, carátula, icono, botones, deslizador, pestañas y campo de texto que usan todas las pantallas. | — | [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-51](decisions/ADR-51-opciones-portada-y-una-linea-por-opcion.md) |
| [Letra sincronizada](areas/letra.md) | Letra de LRCLIB, NetEase y Kugou, a elegir, palabra a palabra con los tiempos reales de cada sílaba, al estilo Better Lyrics, con tres calidades y retraso ajustable por canción. | `letraOrigen`, `letraTraduccion`, `letraSinTiempos`, `letraCalidad`, `letraTamano`, `letraFuente`, `letraPeso`, `letraAlineacion`, `letraAnimada`, `retraso:*`, `origen:*` | [ADR-13](decisions/ADR-13-letra-de-lrclib-con-un-solo-gestor.md), [ADR-18](decisions/ADR-18-letra-de-varias-fuentes.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-29](decisions/ADR-29-decorados-en-carpeta.md), [ADR-31](decisions/ADR-31-internacionalizacion-unificada.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-41](decisions/ADR-41-la-letra-va-recta.md), [ADR-49](decisions/ADR-49-la-velocidad-separa-el-reloj-de-la-cancion.md) |
| [Mascotas](areas/mascotas.md) | Una imagen que cambia de pose según lo que pasa en el reproductor, reacciona unos segundos a lo que haces (pincharla, pasar canción, guardar en una playlist) y puede dar «Me gusta»; carpetas del usuario con PNG por pose. | `mascotaContenido` | [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-47](decisions/ADR-47-el-dj-marca-lo-suyo-y-no-toca-lo-tuyo.md) |
| [Etiquetas y listas que se hacen solas](areas/mias.md) | Palabras tuyas en las canciones y listas que se calculan al abrirlas con unas reglas dichas en una frase. | — | [ADR-46](decisions/ADR-46-etiquetas-y-listas-son-datos-del-propietario.md) |
| [Opciones, skins y aspecto](areas/personalizacion.md) | Preferencias guardadas (vista por sección, skin, opciones genéricas), la hoja de Opciones, los tokens visuales de Theme, el vidrio y el modo ambiente. | `idioma`, `ambiente`, `ambienteMovimiento`, `desenfoque`, `esquinas`, `movimiento`, `decoradoSitios`, `decoradoPresencia`, `decoradoTamano`, `decoradoLado`, `decoradoNocturno`, `decoradoTranquila`, `decoradoZona:*`, `prisma`, `inclinacion`, `actualizar`, `actualizarOmitida`, `versionVista` | [ADR-11](decisions/ADR-11-skins-en-json-y-opciones-genericas.md), [ADR-17](decisions/ADR-17-fondo-fluido-con-sombreador-propio.md), [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-29](decisions/ADR-29-decorados-en-carpeta.md), [ADR-31](decisions/ADR-31-internacionalizacion-unificada.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-36](decisions/ADR-36-yt-dlp-que-actualiza-la-app.md), [ADR-38](decisions/ADR-38-la-app-se-actualiza-sola.md), [ADR-44](decisions/ADR-44-los-ajustes-viajan-con-un-clic.md), [ADR-46](decisions/ADR-46-etiquetas-y-listas-son-datos-del-propietario.md), [ADR-48](decisions/ADR-48-lo-tuyo-en-inicio-y-filas-que-se-reconocen.md), [ADR-51](decisions/ADR-51-opciones-portada-y-una-linea-por-opcion.md) |
| [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) | Discord Rich Presence («Escuchando…»), scrobbling a Last.fm y escuchas en ListenBrainz, alimentados por los eventos del reproductor en un hilo propio. | — | [ADR-15](decisions/ADR-15-plugins-en-un-hilo-propio.md), [ADR-19](decisions/ADR-19-explorar-con-listenbrainz.md), [ADR-24](decisions/ADR-24-version-de-windows.md), [ADR-49](decisions/ADR-49-la-velocidad-separa-el-reloj-de-la-cancion.md) |
| [Reproducción y cola](areas/reproduccion.md) | Cola, lista temporal, siguiente y anterior, repetición, volumen y estado de lo que suena, con mpv como motor en un proceso aparte. | `barra`, `ecualizador`, `ecualizadorBandas`, `amplificador`, `clic`, `reproductor`, `normalizar`, `reanudar`, `fundido`, `alAcabar`, `salida`, `salidaNombre`, `auriculares`, `ecualizadorSalida:*`, `dj`, `djCada` | [ADR-02](decisions/ADR-02-mpv-en-proceso-aparte.md), [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md), [ADR-24](decisions/ADR-24-version-de-windows.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-29](decisions/ADR-29-decorados-en-carpeta.md), [ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-34](decisions/ADR-34-descargas-en-el-equipo.md), [ADR-35](decisions/ADR-35-cerrar-sin-parar-y-recordar-la-sesion.md), [ADR-37](decisions/ADR-37-la-capsula-no-se-mueve.md), [ADR-39](decisions/ADR-39-suena-ya-y-premium-toma-el-relevo.md), [ADR-42](decisions/ADR-42-salida-de-audio-y-ecualizador-por-salida.md), [ADR-43](decisions/ADR-43-lo-que-oyes-se-guarda-solo.md), [ADR-45](decisions/ADR-45-cada-cancion-se-analiza-una-vez.md), [ADR-47](decisions/ADR-47-el-dj-marca-lo-suyo-y-no-toca-lo-tuyo.md), [ADR-49](decisions/ADR-49-la-velocidad-separa-el-reloj-de-la-cancion.md), [ADR-50](decisions/ADR-50-la-edicion-de-aqui-por-el-disco.md) |
| [Resolución del audio y arranque instantáneo](areas/resolucion.md) | Obtiene la URL de audio de cada pista (vía rápida, yt-dlp residente o yt-dlp) con caché y precarga, para que suene en décimas de segundo. | `calidad`, `ytdlp` | [ADR-03](decisions/ADR-03-via-rapida-y-yt-dlp-de-respaldo.md), [ADR-05](decisions/ADR-05-precarga-de-urls.md), [ADR-08](decisions/ADR-08-yt-dlp-residente.md), [ADR-24](decisions/ADR-24-version-de-windows.md), [ADR-25](decisions/ADR-25-yt-dlp-residente-en-windows.md), [ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md), [ADR-34](decisions/ADR-34-descargas-en-el-equipo.md), [ADR-36](decisions/ADR-36-yt-dlp-que-actualiza-la-app.md), [ADR-39](decisions/ADR-39-suena-ya-y-premium-toma-el-relevo.md), [ADR-43](decisions/ADR-43-lo-que-oyes-se-guarda-solo.md), [ADR-50](decisions/ADR-50-la-edicion-de-aqui-por-el-disco.md) |
| [Sesión de YouTube Music](areas/sesion.md) | Iniciar sesión (ventana propia o cookies del navegador), guardar solo las cookies de youtube.com y firmar las peticiones con SAPISIDHASH. | — | [ADR-07](decisions/ADR-07-inicio-de-sesion-en-proceso-aparte.md), [ADR-24](decisions/ADR-24-version-de-windows.md) |
| [Ventana y navegación](areas/ventana.md) | Arranque, ventana principal con escenario, navegación superior, panel de letra y cola, pantalla «Sonando», mini reproductor, búsqueda y menú de clic derecho. | `panel`, `sonando`, `sonandoTitulo`, `caratulaCalidad`, `caratulaAnimada`, `zenRespiracion`, `zenRitmo`, `cerrar`, `avisoCancion`, `listasUsadas` | [ADR-10](decisions/ADR-10-mini-reproductor-oculta-la-ventana.md), [ADR-21](decisions/ADR-21-caratula-animada-de-apple-music.md), [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-29](decisions/ADR-29-decorados-en-carpeta.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-35](decisions/ADR-35-cerrar-sin-parar-y-recordar-la-sesion.md), [ADR-37](decisions/ADR-37-la-capsula-no-se-mueve.md), [ADR-38](decisions/ADR-38-la-app-se-actualiza-sola.md), [ADR-41](decisions/ADR-41-la-letra-va-recta.md), [ADR-51](decisions/ADR-51-opciones-portada-y-una-linea-por-opcion.md) |
| [Vistas de las secciones](areas/vistas.md) | Muro fijo en la mayoría de secciones; Playlists y Álbumes eligen en Opciones › Pantallas entre Mesa de luz (por defecto), Baldas y Lomos. | `vistaColecciones`, `caratulas`, `brillo`, `inicioProtagonista`, `inicioAccesos`, `inicioFilas` | [ADR-14](decisions/ADR-14-lomos-con-matrices-propias.md), [ADR-22](decisions/ADR-22-explorar-por-categorias-con-recomendados.md), [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md), [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md), [ADR-33](decisions/ADR-33-interfaz-vuelo.md), [ADR-48](decisions/ADR-48-lo-tuyo-en-inicio-y-filas-que-se-reconocen.md) |
<!-- /generado -->

## Archivo → área

<!-- generado:archivos -->
> Esta tabla se genera con `python3 scripts/docs.py index`. No la edites a mano: se pierde al regenerarla.

| Archivo | Área |
|---|---|
| [`login/src/login_linux.cpp`](../login/src/login_linux.cpp) | [Sesión de YouTube Music](areas/sesion.md) |
| [`login/src/login_windows.rs`](../login/src/login_windows.rs) | [Sesión de YouTube Music](areas/sesion.md) |
| [`login/src/main.rs`](../login/src/main.rs) | [Sesión de YouTube Music](areas/sesion.md) |
| [`qml/Accesos.qml`](../qml/Accesos.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/Ajustes.qml`](../qml/Ajustes.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AjustesAcerca.qml`](../qml/AjustesAcerca.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AjustesAqui.qml`](../qml/AjustesAqui.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AjustesAuriculares.qml`](../qml/AjustesAuriculares.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/AjustesConexion.qml`](../qml/AjustesConexion.qml) | [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) |
| [`qml/AjustesCopia.qml`](../qml/AjustesCopia.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AjustesCuenta.qml`](../qml/AjustesCuenta.qml) | [Sesión de YouTube Music](areas/sesion.md) |
| [`qml/AjustesEcualizador.qml`](../qml/AjustesEcualizador.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/AjustesImagenes.qml`](../qml/AjustesImagenes.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AjustesSkin.qml`](../qml/AjustesSkin.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AjustesZonas.qml`](../qml/AjustesZonas.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AlbumFocalHero.qml`](../qml/AlbumFocalHero.qml) | [Detalle e inspeccionar](areas/detalle.md) |
| [`qml/Ambient.qml`](../qml/Ambient.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/AroElegida.qml`](../qml/AroElegida.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/ArtistHero.qml`](../qml/ArtistHero.qml) | [Detalle e inspeccionar](areas/detalle.md) |
| [`qml/AvisoVersion.qml`](../qml/AvisoVersion.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/BaldasView.qml`](../qml/BaldasView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/Bandeja.qml`](../qml/Bandeja.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/BotonPlay.qml`](../qml/BotonPlay.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/BurbujaTiempo.qml`](../qml/BurbujaTiempo.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/Camara.qml`](../qml/Camara.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/CancionesView.qml`](../qml/CancionesView.qml) | [Historia musical](areas/historia.md) |
| [`qml/Capsula.qml`](../qml/Capsula.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/CaraHistoria.qml`](../qml/CaraHistoria.qml) | [Historia musical](areas/historia.md) |
| [`qml/CaratulaGiro.qml`](../qml/CaratulaGiro.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/CarpetaCompartida.qml`](../qml/CarpetaCompartida.qml) | [Historia musical](areas/historia.md) |
| [`qml/CarreraView.qml`](../qml/CarreraView.qml) | [Historia musical](areas/historia.md) |
| [`qml/CartaViva.qml`](../qml/CartaViva.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Catalog.qml`](../qml/Catalog.qml) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`qml/CategoriasView.qml`](../qml/CategoriasView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/CategoryBar.qml`](../qml/CategoryBar.qml) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`qml/CercoFoco.qml`](../qml/CercoFoco.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/ChoiceRow.qml`](../qml/ChoiceRow.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Cifras.qml`](../qml/Cifras.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/ColaLista.qml`](../qml/ColaLista.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/CompararView.qml`](../qml/CompararView.qml) | [Historia musical](areas/historia.md) |
| [`qml/ContextMenu.qml`](../qml/ContextMenu.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/Cover.qml`](../qml/Cover.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/CubetaView.qml`](../qml/CubetaView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/Decorado.qml`](../qml/Decorado.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/Descarga.qml`](../qml/Descarga.qml) | [Descargas](areas/descargas.md) |
| [`qml/DescargasBar.qml`](../qml/DescargasBar.qml) | [Descargas](areas/descargas.md) |
| [`qml/DetailView.qml`](../qml/DetailView.qml) | [Detalle e inspeccionar](areas/detalle.md) |
| [`qml/Dj.qml`](../qml/Dj.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/Ecualizador.qml`](../qml/Ecualizador.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/EmptyState.qml`](../qml/EmptyState.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/FichaHistoria.qml`](../qml/FichaHistoria.qml) | [Historia musical](areas/historia.md) |
| [`qml/FilasInicio.qml`](../qml/FilasInicio.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/FocusRing.qml`](../qml/FocusRing.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/FocusedCaption.qml`](../qml/FocusedCaption.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/FranjaFiltro.qml`](../qml/FranjaFiltro.qml) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`qml/Frase.qml`](../qml/Frase.qml) | [Etiquetas y listas que se hacen solas](areas/mias.md) |
| [`qml/Glass.qml`](../qml/Glass.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/GloboDj.qml`](../qml/GloboDj.qml) | [Mascotas](areas/mascotas.md) |
| [`qml/HistoriaView.qml`](../qml/HistoriaView.qml) | [Historia musical](areas/historia.md) |
| [`qml/Hoja.qml`](../qml/Hoja.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/HojaEtiquetas.qml`](../qml/HojaEtiquetas.qml) | [Etiquetas y listas que se hacen solas](areas/mias.md) |
| [`qml/HojaMezcla.qml`](../qml/HojaMezcla.qml) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`qml/HojaPlaylist.qml`](../qml/HojaPlaylist.qml) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`qml/HojaReglas.qml`](../qml/HojaReglas.qml) | [Etiquetas y listas que se hacen solas](areas/mias.md) |
| [`qml/HojaSonido.qml`](../qml/HojaSonido.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/Horizonte.qml`](../qml/Horizonte.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/HoyView.qml`](../qml/HoyView.qml) | [Historia musical](areas/historia.md) |
| [`qml/Icon.qml`](../qml/Icon.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/IconButton.qml`](../qml/IconButton.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/InspectView.qml`](../qml/InspectView.qml) | [Detalle e inspeccionar](areas/detalle.md) |
| [`qml/Interruptor.qml`](../qml/Interruptor.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/LineaOpcion.qml`](../qml/LineaOpcion.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/LomosView.qml`](../qml/LomosView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/LyricsTiming.qml`](../qml/LyricsTiming.qml) | [Letra sincronizada](areas/letra.md) |
| [`qml/LyricsView.qml`](../qml/LyricsView.qml) | [Letra sincronizada](areas/letra.md) |
| [`qml/Main.qml`](../qml/Main.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/Mascot.qml`](../qml/Mascot.qml) | [Mascotas](areas/mascotas.md) |
| [`qml/MeGusta.qml`](../qml/MeGusta.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/MesaView.qml`](../qml/MesaView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/MiniPlayer.qml`](../qml/MiniPlayer.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/MotionCover.qml`](../qml/MotionCover.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/MuroView.qml`](../qml/MuroView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/NowPlayingPanel.qml`](../qml/NowPlayingPanel.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/NowPlayingView.qml`](../qml/NowPlayingView.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/Onda.qml`](../qml/Onda.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Palabras.qml`](../qml/Palabras.qml) | [Historia musical](areas/historia.md) |
| [`qml/Paleta.qml`](../qml/Paleta.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/PatronesHitosView.qml`](../qml/PatronesHitosView.qml) | [Historia musical](areas/historia.md) |
| [`qml/PillButton.qml`](../qml/PillButton.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/PistaFila.qml`](../qml/PistaFila.qml) | [Detalle e inspeccionar](areas/detalle.md) |
| [`qml/PlayerBar.qml`](../qml/PlayerBar.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/Prisma.qml`](../qml/Prisma.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/QueueList.qml`](../qml/QueueList.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/Rebote.qml`](../qml/Rebote.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Recorrido.qml`](../qml/Recorrido.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Reglas.qml`](../qml/Reglas.qml) | [Etiquetas y listas que se hacen solas](areas/mias.md) |
| [`qml/Reloj24.qml`](../qml/Reloj24.qml) | [Historia musical](areas/historia.md) |
| [`qml/Resalte.qml`](../qml/Resalte.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/ResumenMesView.qml`](../qml/ResumenMesView.qml) | [Historia musical](areas/historia.md) |
| [`qml/RioCaratulas.qml`](../qml/RioCaratulas.qml) | [Historia musical](areas/historia.md) |
| [`qml/RioCromatico.qml`](../qml/RioCromatico.qml) | [Historia musical](areas/historia.md) |
| [`qml/Ritmo.qml`](../qml/Ritmo.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/Rotulo.qml`](../qml/Rotulo.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/SearchField.qml`](../qml/SearchField.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/SectionLabel.qml`](../qml/SectionLabel.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/SectionView.qml`](../qml/SectionView.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/Seleccion.qml`](../qml/Seleccion.qml) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`qml/Sello.qml`](../qml/Sello.qml) | [Historia musical](areas/historia.md) |
| [`qml/SellosView.qml`](../qml/SellosView.qml) | [Historia musical](areas/historia.md) |
| [`qml/SettingsSheet.qml`](../qml/SettingsSheet.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/Slider.qml`](../qml/Slider.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/SongTile.qml`](../qml/SongTile.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Sugerencias.qml`](../qml/Sugerencias.qml) | [Detalle e inspeccionar](areas/detalle.md) |
| [`qml/TabButton.qml`](../qml/TabButton.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Tabs.qml`](../qml/Tabs.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/TextField.qml`](../qml/TextField.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/TextoVivo.qml`](../qml/TextoVivo.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Theme.qml`](../qml/Theme.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/TintProbe.qml`](../qml/TintProbe.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/Tintes.qml`](../qml/Tintes.qml) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`qml/ToastStack.qml`](../qml/ToastStack.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Tocable.qml`](../qml/Tocable.qml) | [Historia musical](areas/historia.md) |
| [`qml/TopNav.qml`](../qml/TopNav.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/TrackRow.qml`](../qml/TrackRow.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/Travesia.qml`](../qml/Travesia.qml) | [Historia musical](areas/historia.md) |
| [`qml/TuAnoView.qml`](../qml/TuAnoView.qml) | [Historia musical](areas/historia.md) |
| [`qml/Viaje.qml`](../qml/Viaje.qml) | [Ventana y navegación](areas/ventana.md) |
| [`qml/ViewSwitcher.qml`](../qml/ViewSwitcher.qml) | [Vistas de las secciones](areas/vistas.md) |
| [`qml/Vinilo.qml`](../qml/Vinilo.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`qml/VolumenElastico.qml`](../qml/VolumenElastico.qml) | [Reproducción y cola](areas/reproduccion.md) |
| [`qml/WheelScroll.qml`](../qml/WheelScroll.qml) | [Piezas comunes de la interfaz](areas/interfaz-comun.md) |
| [`skins/grafito.json`](../skins/grafito.json) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`skins/medianoche.json`](../skins/medianoche.json) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`skins/neon.json`](../skins/neon.json) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`skins/papel.json`](../skins/papel.json) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`skins/vidrio.json`](../skins/vidrio.json) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`src/account.rs`](../src/account.rs) | [Sesión de YouTube Music](areas/sesion.md) |
| [`src/actualizar.rs`](../src/actualizar.rs) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`src/analisis.rs`](../src/analisis.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/animada.rs`](../src/animada.rs) | [Ventana y navegación](areas/ventana.md) |
| [`src/audio.rs`](../src/audio.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/autoeq.rs`](../src/autoeq.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/barra_tareas.rs`](../src/barra_tareas.rs) | [Ventana y navegación](areas/ventana.md) |
| [`src/copia.rs`](../src/copia.rs) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`src/daemon.rs`](../src/daemon.rs) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| [`src/descargas.rs`](../src/descargas.rs) | [Descargas](areas/descargas.md) |
| [`src/dj.rs`](../src/dj.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/ediciones.rs`](../src/ediciones.rs) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| [`src/enlaces.rs`](../src/enlaces.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`src/historia.rs`](../src/historia.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/almacen.rs`](../src/historia/almacen.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/analitica.rs`](../src/historia/analitica.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/analitica/memoria.rs`](../src/historia/analitica/memoria.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/analitica/reglas.rs`](../src/historia/analitica/reglas.rs) | [Etiquetas y listas que se hacen solas](areas/mias.md) |
| [`src/historia/demo.rs`](../src/historia/demo.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fuentes/lastfm_sync.rs`](../src/historia/fuentes/lastfm_sync.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fuentes/listenbrainz_sync.rs`](../src/historia/fuentes/listenbrainz_sync.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fuentes/mod.rs`](../src/historia/fuentes/mod.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fuentes/takeout.rs`](../src/historia/fuentes/takeout.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fuentes/ytm_sync.rs`](../src/historia/fuentes/ytm_sync.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fuentes/zip.rs`](../src/historia/fuentes/zip.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/fusion.rs`](../src/historia/fusion.rs) | [Historia musical](areas/historia.md) |
| [`src/historia/tiempo.rs`](../src/historia/tiempo.rs) | [Historia musical](areas/historia.md) |
| [`src/history.rs`](../src/history.rs) | [Registro de escuchas](areas/historial.md) |
| [`src/i18n.rs`](../src/i18n.rs) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`src/inicio.rs`](../src/inicio.rs) | [Vistas de las secciones](areas/vistas.md) |
| [`src/library.rs`](../src/library.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`src/listenbrainz.rs`](../src/listenbrainz.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`src/login_mac.mm`](../src/login_mac.mm) | [Sesión de YouTube Music](areas/sesion.md) |
| [`src/lyrics.rs`](../src/lyrics.rs) | [Letra sincronizada](areas/letra.md) |
| [`src/main.rs`](../src/main.rs) | [Ventana y navegación](areas/ventana.md) |
| [`src/mezclas.rs`](../src/mezclas.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`src/mias.rs`](../src/mias.rs) | [Etiquetas y listas que se hacen solas](areas/mias.md) |
| [`src/novedades.rs`](../src/novedades.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`src/oidas.rs`](../src/oidas.rs) | [Descargas](areas/descargas.md) |
| [`src/player.rs`](../src/player.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/plugins.rs`](../src/plugins.rs) | [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) |
| [`src/plugins/discord.rs`](../src/plugins/discord.rs) | [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) |
| [`src/plugins/lastfm.rs`](../src/plugins/lastfm.rs) | [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) |
| [`src/plugins/listenbrainz.rs`](../src/plugins/listenbrainz.rs) | [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) |
| [`src/reanudar.rs`](../src/reanudar.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/rechazadas.rs`](../src/rechazadas.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
| [`src/resolver.rs`](../src/resolver.rs) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| [`src/salidas.rs`](../src/salidas.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/settings.rs`](../src/settings.rs) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`src/signals.cpp`](../src/signals.cpp) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/sonido.rs`](../src/sonido.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/stream.rs`](../src/stream.rs) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| [`src/tintes.rs`](../src/tintes.rs) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| [`src/tuberia.rs`](../src/tuberia.rs) | [Reproducción y cola](areas/reproduccion.md) |
| [`src/window.cpp`](../src/window.cpp) | [Ventana y navegación](areas/ventana.md) |
| [`src/ytdlp.rs`](../src/ytdlp.rs) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| [`src/ytdlp_daemon.py`](../src/ytdlp_daemon.py) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| [`src/ytm.rs`](../src/ytm.rs) | [Catálogo de YouTube Music](areas/catalogo.md) |
<!-- /generado -->

## Opciones

Claves de `AppSettings.opcion`. Vacío es el valor por defecto (el `fallback` de su fila en
`SettingsSheet.qml`).

<!-- generado:opciones -->
> Esta tabla se genera con `python3 scripts/docs.py index`. No la edites a mano: se pierde al regenerarla.

| Clave | En Opciones | Área |
|---|---|---|
| `actualizar` | Avisar de versiones nuevas (app) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `actualizarOmitida` | — (interna) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `alAcabar` | Al acabar la cola (escuchar) | [Reproducción y cola](areas/reproduccion.md) |
| `ambiente` | Modo ambiente (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `ambienteMovimiento` | Movimiento del ambiente (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `amplificador` | — (interna) | [Reproducción y cola](areas/reproduccion.md) |
| `auriculares` | — (interna) | [Reproducción y cola](areas/reproduccion.md) |
| `avisoCancion` | Avisar al cambiar de canción (app) | [Ventana y navegación](areas/ventana.md) |
| `barra` | Barra de reproducción (aspecto) | [Reproducción y cola](areas/reproduccion.md) |
| `brillo` | Brillo al pasar el ratón (aspecto) | [Vistas de las secciones](areas/vistas.md) |
| `calidad` | Calidad del audio (sonido) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| `cancionesDetalle` | Canciones de un álbum o una playlist (pantallas) | [Detalle e inspeccionar](areas/detalle.md) |
| `caratulaAnimada` | Carátula animada (pantallas) | [Ventana y navegación](areas/ventana.md) |
| `caratulaCalidad` | Carátula de «Sonando» (pantallas) | [Ventana y navegación](areas/ventana.md) |
| `caratulas` | Carátulas del Muro (pantallas) | [Vistas de las secciones](areas/vistas.md) |
| `categoria` | — (interna) | [Catálogo de YouTube Music](areas/catalogo.md) |
| `categorias` | — (interna) | [Catálogo de YouTube Music](areas/catalogo.md) |
| `cerrar` | Al cerrar la ventana (app) | [Ventana y navegación](areas/ventana.md) |
| `clic` | Clic en una canción (escuchar) | [Reproducción y cola](areas/reproduccion.md) |
| `decoradoLado` | Lado sin mascota (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `decoradoNocturno` | Modo nocturno (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `decoradoPresencia` | Presencia (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `decoradoSitios` | Dónde se ve (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `decoradoTamano` | Tamaño (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `decoradoTranquila` | Escucha tranquila (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `decoradoZona:*` | — (interna) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `descargaEfecto` | Efecto al descargar (pantallas) | [Descargas](areas/descargas.md) |
| `desenfoque` | Desenfoque (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `detalleAlbum` | Detalle de un álbum (pantallas) | [Detalle e inspeccionar](areas/detalle.md) |
| `dj` | DJ invitado (escuchar) | [Reproducción y cola](areas/reproduccion.md) |
| `djCada` | Una del DJ cada… (escuchar) | [Reproducción y cola](areas/reproduccion.md) |
| `ecualizador` | — (interna) | [Reproducción y cola](areas/reproduccion.md) |
| `ecualizadorBandas` | — (interna) | [Reproducción y cola](areas/reproduccion.md) |
| `ecualizadorSalida:*` | — (interna) | [Reproducción y cola](areas/reproduccion.md) |
| `esquinas` | Esquinas de las carátulas (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `explorarFuente` | Fuente de Explorar (pantallas) | [Catálogo de YouTube Music](areas/catalogo.md) |
| `fichasAlbum` | Fichas de un álbum (pantallas) | [Detalle e inspeccionar](areas/detalle.md) |
| `fichasPlaylist` | Fichas de una playlist (pantallas) | [Detalle e inspeccionar](areas/detalle.md) |
| `fundido` | Fundido entre canciones (sonido) | [Reproducción y cola](areas/reproduccion.md) |
| `guardarOido` | Guardar lo que vas oyendo (escuchar) | [Descargas](areas/descargas.md) |
| `historia` | Guardar historia local (cuenta) | [Historia musical](areas/historia.md) |
| `historiaCarpeta` | Carpeta compartida de historia (cuenta) | [Historia musical](areas/historia.md) |
| `historial` | Registrar en YouTube Music (cuenta) | [Registro de escuchas](areas/historial.md) |
| `idioma` | Idioma (app) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `inclinacion` | Vista inclinada (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `inicioAccesos` | — (interna) | [Vistas de las secciones](areas/vistas.md) |
| `inicioFilas` | — (interna) | [Vistas de las secciones](areas/vistas.md) |
| `inicioProtagonista` | Protagonista en Inicio (pantallas) | [Vistas de las secciones](areas/vistas.md) |
| `letraAlineacion` | Alineación de la letra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraAnimada` | — (interna) | [Letra sincronizada](areas/letra.md) |
| `letraCalidad` | Calidad de la letra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraFuente` | Fuente de la letra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraOrigen` | Origen de la letra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraPeso` | Grosor de la letra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraSinTiempos` | Letra sin tiempo por palabra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraTamano` | Tamaño de la letra (letra) | [Letra sincronizada](areas/letra.md) |
| `letraTraduccion` | Traducción y romaji (letra) | [Letra sincronizada](areas/letra.md) |
| `listasUsadas` | — (interna) | [Ventana y navegación](areas/ventana.md) |
| `mascotaContenido` | Mascota sobre el contenido (aspecto) | [Mascotas](areas/mascotas.md) |
| `movimiento` | Movimiento (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `normalizar` | Igualar el volumen (sonido) | [Reproducción y cola](areas/reproduccion.md) |
| `orden:*` | — (interna) | [Catálogo de YouTube Music](areas/catalogo.md) |
| `origen:*` | — (interna) | [Letra sincronizada](areas/letra.md) |
| `panel` | Panel de letra y cola (pantallas) | [Ventana y navegación](areas/ventana.md) |
| `prisma` | Detalles prismáticos (aspecto) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `reanudar` | Al abrir la app (app) | [Reproducción y cola](areas/reproduccion.md) |
| `reproductor` | Reproductor (aspecto) | [Reproducción y cola](areas/reproduccion.md) |
| `retraso:*` | — (interna) | [Letra sincronizada](areas/letra.md) |
| `rioFlujo` | Flujo del Río Cromático (pantallas) | [Historia musical](areas/historia.md) |
| `salida` | Salida de audio (sonido) | [Reproducción y cola](areas/reproduccion.md) |
| `salidaNombre` | — (interna) | [Reproducción y cola](areas/reproduccion.md) |
| `sonando` | Pantalla Sonando (pantallas) | [Ventana y navegación](areas/ventana.md) |
| `sonandoTitulo` | Título en Sonando (pantallas) | [Ventana y navegación](areas/ventana.md) |
| `tuAnoMusica` | — (interna) | [Historia musical](areas/historia.md) |
| `versionVista` | — (interna) | [Opciones, skins y aspecto](areas/personalizacion.md) |
| `vistaColecciones` | Vista de Álbumes y Playlists (pantallas) | [Vistas de las secciones](areas/vistas.md) |
| `ytdlp` | yt-dlp residente (app) | [Resolución del audio y arranque instantáneo](areas/resolucion.md) |
| `zenRespiracion` | Respiración en Zen (pantallas) | [Ventana y navegación](areas/ventana.md) |
| `zenRitmo` | Ritmo de la respiración (pantallas) | [Ventana y navegación](areas/ventana.md) |
<!-- /generado -->

## Dependencias entre áreas

Sale del código: módulos de Rust (`crate::x`, `x::`), singletons de QML (`Player.`, `Library.`…) y
componentes QML que monta cada archivo. No cuenta las piezas que usa todo (`Theme`, las de
[interfaz-comun](areas/interfaz-comun.md)).

<!-- generado:dependencias -->
> Esta tabla se genera con `python3 scripts/docs.py index`. No la edites a mano: se pierde al regenerarla.

| Área | Usa | La usan |
|---|---|---|
| [Catálogo de YouTube Music](areas/catalogo.md) | [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Vistas de las secciones](areas/vistas.md) | [Descargas](areas/descargas.md), [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Registro de escuchas](areas/historial.md), [Letra sincronizada](areas/letra.md), [Mascotas](areas/mascotas.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Ventana y navegación](areas/ventana.md), [Vistas de las secciones](areas/vistas.md) |
| [Descargas](areas/descargas.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Letra sincronizada](areas/letra.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Ventana y navegación](areas/ventana.md) | [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Ventana y navegación](areas/ventana.md) |
| [Detalle e inspeccionar](areas/detalle.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Sesión de YouTube Music](areas/sesion.md), [Vistas de las secciones](areas/vistas.md) | [Ventana y navegación](areas/ventana.md) |
| [Historia musical](areas/historia.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Reproducción y cola](areas/reproduccion.md), [Sesión de YouTube Music](areas/sesion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Detalle e inspeccionar](areas/detalle.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Reproducción y cola](areas/reproduccion.md), [Ventana y navegación](areas/ventana.md), [Vistas de las secciones](areas/vistas.md) |
| [Registro de escuchas](areas/historial.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Sesión de YouTube Music](areas/sesion.md) | [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md) |
| [Piezas comunes de la interfaz](areas/interfaz-comun.md) | [Descargas](areas/descargas.md), [Opciones, skins y aspecto](areas/personalizacion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Ventana y navegación](areas/ventana.md), [Vistas de las secciones](areas/vistas.md) |
| [Letra sincronizada](areas/letra.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md) | [Descargas](areas/descargas.md), [Reproducción y cola](areas/reproduccion.md), [Ventana y navegación](areas/ventana.md) |
| [Mascotas](areas/mascotas.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md) | [Ventana y navegación](areas/ventana.md) |
| [Etiquetas y listas que se hacen solas](areas/mias.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Opciones, skins y aspecto](areas/personalizacion.md) | [Historia musical](areas/historia.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Ventana y navegación](areas/ventana.md) |
| [Opciones, skins y aspecto](areas/personalizacion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Historia musical](areas/historia.md), [Registro de escuchas](areas/historial.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Ventana y navegación](areas/ventana.md), [Vistas de las secciones](areas/vistas.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Letra sincronizada](areas/letra.md), [Mascotas](areas/mascotas.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Ventana y navegación](areas/ventana.md), [Vistas de las secciones](areas/vistas.md) |
| [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Historia musical](areas/historia.md), [Reproducción y cola](areas/reproduccion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Historia musical](areas/historia.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Ventana y navegación](areas/ventana.md) |
| [Reproducción y cola](areas/reproduccion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Historia musical](areas/historia.md), [Registro de escuchas](areas/historial.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Letra sincronizada](areas/letra.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Ventana y navegación](areas/ventana.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Letra sincronizada](areas/letra.md), [Mascotas](areas/mascotas.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Ventana y navegación](areas/ventana.md), [Vistas de las secciones](areas/vistas.md) |
| [Resolución del audio y arranque instantáneo](areas/resolucion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Sesión de YouTube Music](areas/sesion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Ventana y navegación](areas/ventana.md) |
| [Sesión de YouTube Music](areas/sesion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Registro de escuchas](areas/historial.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Ventana y navegación](areas/ventana.md) |
| [Ventana y navegación](areas/ventana.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Descargas](areas/descargas.md), [Detalle e inspeccionar](areas/detalle.md), [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Letra sincronizada](areas/letra.md), [Mascotas](areas/mascotas.md), [Etiquetas y listas que se hacen solas](areas/mias.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Plugins (Discord, Last.fm y ListenBrainz)](areas/plugins.md), [Reproducción y cola](areas/reproduccion.md), [Resolución del audio y arranque instantáneo](areas/resolucion.md), [Sesión de YouTube Music](areas/sesion.md), [Vistas de las secciones](areas/vistas.md) | [Descargas](areas/descargas.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md) |
| [Vistas de las secciones](areas/vistas.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Historia musical](areas/historia.md), [Piezas comunes de la interfaz](areas/interfaz-comun.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Reproducción y cola](areas/reproduccion.md) | [Catálogo de YouTube Music](areas/catalogo.md), [Detalle e inspeccionar](areas/detalle.md), [Opciones, skins y aspecto](areas/personalizacion.md), [Ventana y navegación](areas/ventana.md) |
<!-- /generado -->
