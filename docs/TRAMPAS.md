# Trampas conocidas

Cada línea es un error que ya costó encontrar: el síntoma, la causa y el arreglo. Lee la sección
que toque **antes** de cambiar algo ahí. Una trampa nueva se añade en su sección, en una línea
(con el detalle en la ficha del área si hace falta); cuándo pasó, al
[changelog](history/CHANGELOG-TECNICO.md).

## Compilación y cxx-qt

- **Archivo QML nuevo** → regístralo en `build.rs` (`QML_FILES` o `QML_SINGLETONS`) o QML dirá que
  el tipo no existe. Lo comprueba `scripts/docs.py`.
- **Puente Rust nuevo** → añádelo a `.files([...])` en `build.rs` y como `mod` en `main.rs`.
- **Todos los puentes en `src/`:** cxx-qt-build 0.10 entra en pánico («Only one directory is
  supported per QmlModule for rust_files», QTBUG-93443) si uno está en una subcarpeta. Un módulo
  con submódulos lleva el puente en `src/<modulo>.rs` y el resto en `src/<modulo>/`
  (`src/historia.rs`), no en `src/<modulo>/mod.rs`.
- **Nombres en QML:** `#[auto_cxx_name]` convierte `snake_case` a `camelCase` (`play_item` →
  `Player.playItem`, `vista_inicio` → `AppSettings.vistaInicio`).
- **Invocables con `&self`** y métodos de la implementación no deben colarse dentro del bloque
  `extern "RustQt"`: el generador falla con «Unsupported verbatim input in ForeignItem».
- **Pruebas con sockets Unix o carpetas temporales:** los sockets Unix tienen un límite de ~104
  bytes (`SUN_LEN` en macOS): usa una ruta corta bajo `/tmp` sin cambiar `TMPDIR` del proceso
  (como `habla_con_un_discord_simulado` en `src/plugins/discord.rs`), y para archivos temporales de
  pruebas usa una subcarpeta bajo `target/` (`env!("CARGO_MANIFEST_DIR")`).
- **Una propiedad QML llamada `bottom`, `top`, `left`…** choca con una propiedad `FINAL` de `Item`:
  el programa compila, pero al arrancar QML dice «Cannot override FINAL property» y no carga la
  ventana. Ponle otro nombre (`barTop` en el decorado de `Main.qml`).

## Qt Quick y QML

- **`visible: a.visible || b.visible` en el padre de `a` y `b`** no se enciende nunca: `visible` leído es el efectivo, y el de un
  hijo de algo oculto es falso. Pregunta por la condición, no por el hijo.
- **En macOS el tabulador solo pasa por los campos de texto** (ajuste del sistema): `QStyleHints::setTabFocusBehavior(Qt::TabFocusAllControls)`,
  en `src/window.cpp`. Y se sale de una hoja abierta a lo de detrás: `CercoFoco`.
- **Un menú que cambia de entradas al abrirse** tiene aún el alto anterior al colocarlo, y
  `Qt.callLater` no siempre basta: recoloca en `onHeightChanged` (`ContextMenu.anchorPoint`).

- **`void prop` no crea dependencia en el QML compilado:** el compilador de QML (qmlcachegen)
  descarta una lectura cuyo valor no se usa, así que `{ void AppSettings.revision; return
  AppSettings.opcion("clic") }` no se volvía a evaluar y las opciones solo se aplicaban al
  reiniciar. La dependencia tiene que ser un valor usado: `AppSettings.opcion("clic",
  AppSettings.revision)`. Se ve en el C++ generado (`target/release/build/musicplayer-*/out/qmlcachegen/`).
- **Una `NumberAnimation` relanzada a medio camino arranca desde parada:** si el destino cambia antes de
  llegar (la letra en una canción rápida), se ve un frenazo cada vez. Un muelle que conserve la velocidad
  (`mueve` de `LyricsView.qml`).
- **Un `Repeater` dentro de un `Loader` asíncrono crea sus elementos en varios fotogramas:** lo que se
  coloque o se enseñe antes de tenerlos todos se ve recolocarse. Comprueba `itemAt` de todos (`complete`
  de `LyricsView.qml`) y repite en `onItemAdded`.
- **Las animaciones se paran con la ventana tapada, pero los avisos de mpv siguen:** lo que se acumule
  por recorrer sale de golpe al volver.
- **Texto borroso dentro de una `Matrix4x4` propia:** si la fila de z es todo ceros el determinante es
  0, y Qt lo usa para la nitidez de las letras. Deja un 1 en z (`Theme.plane`).
- **Texto en japonés o chino que cambia a menudo** (el verso en la cápsula): la caché de glifos crece
  ~70 MB. Con `renderType: Text.CurveRendering` se queda en ~14 (`TextoVivo`).
- **Una propiedad llamada `top`, `left`, `x`… en un `Item`** choca con las suyas y el componente no
  carga («Cannot override FINAL property»): la app se queda sin ventana y sin salir. `cargo build` no
  avisa; se ve en la terminal al lanzarla.
- **Clics simulados que se queda un `DragHandler`:** un `QMouseEvent` mandado con `sendEvent` no lleva
  punto de pulsación (queda en 0, 0) y el arrastre cree que se ha movido. `src/window.cpp` usa
  `qt_handleMouseEvent`, como QTest.
- **La rueda del ratón apenas mueve una lista en Windows y Linux:** Qt convierte cada muesca
  (`angleDelta` 120, sin `pixelDelta`) en un empujón corto. Se baja a mano un número de píxeles
  por muesca con `WheelScroll`; el trackpad y macOS traen `pixelDelta` y se dejan a la vista.
- **`font.pixelSize` es entero:** `12.5` hace fallar la carga del componente entero.
- **Un `Row` visible si lo está un hijo no vuelve a verse:** `visible` de un hijo es falso con el padre
  oculto, así que el enlace se queda en falso. Calcula aparte lo que quiere cada uno (`conFranja` en
  `Main.qml`).
- **`onClosing` que rechaza el cierre anula también ⌘Q**, «Salir» y SIGTERM: Qt cierra las ventanas antes de
  salir. Hace falta saber que la app sale (`saliendo`, que pone `window.cpp` al llegar `QEvent::Quit`).
- **`cargo build` no comprueba el QML:** quitar una propiedad que otro archivo escucha
  (`onTituloChanged` en Lomos) compila sin avisos y la ventana no carga («Type LomosView
  unavailable», «Cannot assign to non-existent property»). Tras tocar QML, arranca con `--shot` y
  mira la salida. `qmllint` sin el módulo compilado no sirve: marca todo `Theme` como desconocido.
- **No llames `palette`** a una propiedad propia: choca con la de `Item` y QML la ignora.
- **Un `id` tapa una propiedad con el mismo nombre:** en `NowPlayingView`, `art` era a la vez una
  propiedad de la raíz y el `id` de la carátula; en los enlaces de la raíz `art` daba el elemento
  y la cuenta salía `NaN`. Usa `root.art`.
- **Cambiar un índice dentro del aviso de cambio** de la misma propiedad (`onCurrentItemChanged`)
  deja enlaces sin actualizar: aplázalo con `Qt.callLater`.
- **Clics que atraviesan:** un `TapHandler` normal solo toma un agarre pasivo y el clic sigue hacia
  lo de debajo (cerrar «Sonando» abría las opciones). En botones y opciones,
  `gesturePolicy: TapHandler.ReleaseWithinBounds`. Un `MouseArea` debajo no basta.
- **La rueda atraviesa las capas de encima** (Opciones, menú contextual) y desplaza la sección de
  debajo: un `Flickable` que llega al tope, o que no se desplaza, la deja pasar. Debajo de la capa,
  un `MouseArea` con `acceptedButtons: Qt.NoButton` y `onWheel: wheel => wheel.accepted = true`.
- **`Window.window` dentro de un `TapHandler` es `null`** (los gestores no son `Item`): usa el del
  elemento, `delegado.Window.window.openMenu(…)`.
- **Arrastrar dentro de una lista la desplaza** en vez de mover la fila: un `MouseArea` con
  `preventStealing: true` (como `QueueList`).
- **`FrameAnimation` (o una `NumberAnimation` larga) redibuja la ventana a la frecuencia de la pantalla** aunque te
  saltes fotogramas dentro: a 120 Hz, una deriva lenta gastaba un 24 % de CPU y con un `Timer` de 50 ms, un 6 %
  (`Travesia.qml`). También una barra de avance de varios segundos.
- **Una propiedad derivada aún vale lo de antes dentro del `onXChanged`** de la que depende: aplaza lo que la lea con
  `Qt.callLater` (la música de `TuAnoView` no arrancaba).
- **`Qt.callLater(forceActiveFocus)` no hace nada:** envuélvelo, `Qt.callLater(() => root.forceActiveFocus())`.
- **«Hover» sobre algo que se mueve:** un `HoverHandler`, un `MouseArea` con `cursorShape` o un
  `TapHandler` encima de contenido animado obligan a repasar esa parte de la escena en cada
  fotograma. En la letra llevaba la CPU de ~5 % a ~25 %. Un solo gestor para toda la vista, con
  `childAt`, y sin «hover».
- **Rotaciones 3D:** un ángulo positivo en el eje Y aleja el lado **derecho** del eje.
- **Rotaciones 3D grandes** (más de ~70°) acercan la pieza a la cámara y la agrandan: para abrir la
  caja se usa un pliegue plano (`Scale` en X).
- **Máscaras de `MultiEffect`:** sin `maskThresholdMin: 0.5` y `maskSpreadAtMin: 1` la máscara
  recorta en seco en vez de seguir el degradado.
- **«Va a tirones» sin que falte ni un fotograma:** mira el recorrido antes que el rendimiento. Una curva de entrada y salida (`easeInOutCurve`) como
  respuesta a un clic se queda quieta y luego salta; y cosas que cambian juntas con duraciones distintas parecen un fallo.
- **`thumb: url` dentro de una `Cover`** no lee la `url` del padre sino la suya (vacía): la carátula no llega nunca y no hay
  ningún error. Con el nombre de una propiedad del propio componente, `parent.url` o un id.
- **`TintProbe` debajo de una `Cover` redondeada** asoma por la esquina (un cuadradito de 8 px):
  céntrala (`anchors.centerIn`), como en `CategoriasView`.
- **`TintProbe` (Canvas):** cada lienzo debe llamar a `loadImage` aunque otro ya tenga la imagen, y
  repintar con su propio `Timer`; si no, la segunda sonda con la misma carátula no pinta. Una sonda
  fuera de la zona visible (recortada) tampoco: usa la de `Main.qml` (`playingProbe`).
- **`ShaderEffectSource` sin tamaño (`width`/`height` 0) devuelve textura vacía:** aunque fijes
  `textureSize`, dale tamaño explícito (o `anchors.fill`) con `visible: false` y dispara la
  actualización de un `Canvas` alimentado por propiedades derivadas en el `on<Prop>Changed` de la
  propiedad derivada (no antes de reevaluarla) (`RioCromatico.qml`).
- **`Shape` con CurveRenderer no se redibuja** tras liberar los gráficos de la ventana (al ocultarla
  o minimizarla): `Icon.qml` se recrea con un `Loader` cada vez que sube `Theme.renderEpoch`. Una
  `Shape` nueva con ese renderizador necesita lo mismo.
- **`ShapePath.fillItem` no usa el tamaño del elemento:** coloca la textura en la esquina de la
  forma con su tamaño en píxeles físicos (una imagen de 544 px en Retina ocupa 272 px). En una forma
  mayor, el último píxel se repite por la derecha y por abajo (la carátula del panel salía
  «corrida»). Escálala con `fillTransform`, como `Cover.qml`. La captura sin ventana
  (`offscreen`) no pinta el relleno: compruébalo con ventana.
- **Una `ListView` vertical pone cada delegado en x = 0** aunque el delegado diga otra `x`: el
  margen va en `leftMargin` de la lista (el Muro salía pegado al borde).
- **Un `Loader` que pone propiedades en `onLoaded`** las pone después del `Component.onCompleted`
  del componente: un `MediaPlayer` que llama a `play()` al crearse no tiene aún su `source` y no
  arranca, y en macOS puede terminar de cargarse tras `play()`. Arráncalo en `Component.onCompleted`,
  `onSourceChanged` y `onMediaStatusChanged` (`LoadedMedia`/`BufferedMedia`) (`MotionCover.qml`).
- **Limpiar un token después de emitir `set_*` descarta la petición nueva:** en `src/player.rs`,
  llamar a `clear_animada()` (que incrementa `animada_token`) después de `set_title`/`set_artist`
  hacía que QML pidiera la carátula con el token viejo y se descartara al instante al cambiar de
  canción. Limpia el estado y el token **antes** de emitir los setters, sube el token en cada
  búsqueda nueva y agrupa las señales seguidas en QML con `Qt.callLater`.
- **Vídeo con `layer` y `MultiEffect`** (máscara de esquinas): ~20 MB y ~5 % de CPU más, porque la
  capa se rehace en cada fotograma. Un `ShaderEffect` propio sobre la textura (`redondeo.frag`).
- **Letra en japonés o chino:** partir la línea por espacios deja una sola «palabra» enorme que se
  encoge en vez de pasar al renglón siguiente, y unir las sílabas con espacios separa los
  caracteres. Cada sílaba lleva `join` y los renglones se parten entre caracteres CJK (`layout` de
  `LyricsView`).

- **Bucle de tamaño con texto que se recorta** («Binding loop detected for property "implicitWidth"»): el ancho
  implícito no puede salir de un `Text` cuyo ancho depende del propio elemento. Mide con `TextMetrics` o
  con `implicitWidth` del texto (`TabButton`).

## YouTube, yt-dlp y mpv

- **`rubberband` delante de un `lavfi` con otra velocidad:** mpv avisa «speed changing filters before libavfilter… can cause
  desyncs». El filtro del tono va el último de `af` (`audio::full_chain`). Y el `rubberband` de `lavfi` no está en el ffmpeg de
  Homebrew: con él no abre ninguna canción.
- **No castigues a YouTube:** muchas peticiones seguidas y rechaza la IP un rato («Requested format
  is not available», 403, «Sign in to confirm you're not a bot»). Espera y compruébalo con `yt-dlp`
  directamente antes de culparte.
- **mpv y las URLs de googlevideo:** las de yt-dlp se cargan como `lavf://URL` (ffmpeg), porque el
  cliente HTTP de mpv puede recibir 403; las de la vía rápida se atascan con ffmpeg y se cargan tal
  cual. `resolver::run_ytdlp` deja el prefijo puesto según el origen; si ffmpeg no la abre, `Player`
  prueba la misma URL sin él.
- **«Peer certificate failed verification» solo en Premium:** el mpv oficial que lleva la app de macOS no
  trae certificados y su ffmpeg los exige, así que nada con `lavf://` se abre. Con el mpv de Homebrew no
  pasa. Se le da `--tls-ca-file` (`audio::system_certificates`). Prueba Premium con los auxiliares de la
  app, no con los tuyos.
- **La vía rápida necesita «visitor data»** (`stream.rs`); sin él YouTube responde `LOGIN_REQUIRED`.
- **yt-dlp sin sesión:** con los clientes por defecto YouTube pide verificación anti-bot en pistas
  de YouTube Music. Se usan `web_embedded,mweb` (`resolver::ytdlp_clients`).
- **yt-dlp con sesión:** solo `web_music` da las pistas reservadas a cuentas y los formatos
  Premium. Se salta la página (`player_skip=webpage`) pero **no** `configs`: desde 2026.12.12, sin ella
  no tiene reproductor con el que descifrar y descarta todos los audios («Some web_music client https
  formats have been skipped as they are missing a URL»). Diagnóstico: `--probe premium`, `--probe
  playable ID` y `--probe account`.
- **`bestaudio/best` puede dar un vídeo:** si yt-dlp descarta los audios queda el formato 18 (360p, audio a
  ~96 kbps) y «Premium» suena peor que la calidad normal, sin ningún error (`resolver::video_only`).
- **Que yt-dlp dé una URL no quiere decir que suene:** YouTube puede rechazarla (403) al abrirla, y
  pedirla otra vez da otra igual. Al fallar en mpv se cambia de vía (`resolver::rejected`).
- **Un 403 suelto con una URL recién dada** pasa de vez en cuando y con otra va bien. mpv, por su cuenta, la
  manda a yt-dlp, que no sabe qué hacer con ella y tarda dos segundos: se excluye `googlevideo.com`
  (`ytdl_hook-exclude`) y la app pide otra.
- **Dos mpv a la par:** compara `time-pos` con la hora de llegada de cada aviso y corrige **esperando**; un
  `seek` cae donde quiere y tarda en llenar.
- **yt-dlp reescribe el archivo de `--cookies`** al terminar: nunca le pases el `cookies.txt`
  original, usa `account::cookies_copy`.
- **La cola de una playlist llega por páginas** de ~50: la continuación es `nextContinuationData`, y la de una radio,
  `nextRadioContinuationData`. Mirando solo la segunda, una lista larga parece acabarse en la canción 50.
- **`loadfile` con opciones cambió de posición** entre versiones de mpv (0.38 metió un índice delante):
  manda la orden con nombres (`{"name": "loadfile", "url": …, "options": {…}}`), que vale en todas.
- **Una `audio-device` que no existe acaba la canción** («audio output initialization failed», `end-file` con
  error) y se pierde el punto. `--audio-fallback-to-null=yes` la deja seguir en silencio, pero mpv no vuelve a
  probar solo: hay que cambiar `audio-device` o mandar `ao-reload`.
- **mpv solo avisa de la pausa cuando cambia:** al empezar una pista se aplica la última conocida
  (`mpv_paused`); si no, «sonando» se queda desfasado.
- **Historial de YouTube Music:** los avisos de escucha necesitan `c=WEB_REMIX`; sin él la canción
  aparece en el historial de YouTube y no en el de YouTube Music.
- **Cola `next` para un álbum:** trae versiones en vídeo, se corta en ~50 y mezcla canciones
  ajenas; se usa la página `VL<id>` ([ADR-06](decisions/ADR-06-canciones-por-la-pagina-de-la-lista.md)).
- **`ytm::find` recorre las claves en orden alfabético** (serde_json sin `preserve_order`): en la
  página de un álbum encuentra antes el carrusel lateral («otras versiones») que la cabecera, y en
  la cabecera `straplineThumbnail` (la foto del artista) antes que `thumbnail`. Busca dentro del
  nodo que toca (`header_thumb`, la cabecera de `album_info`), no en toda la página.
- **`gl` y `hl` no cambian de país lo que se puede escuchar:** con `gl=JP`, `/player` da el mismo `UNPLAYABLE`; cuenta la dirección
  de red. Lo que sí contestan `next` y `browse` de una canción o un disco bloqueados: título, duraciones y orden, en gris
  (`musicItemRendererDisplayPolicy: …GREY_OUT`).
- **Tras unas decenas de `/player` sin sesión, YouTube contesta `LOGIN_REQUIRED` a todo**, también a lo que sonaba: no
  es la canción. Con el buscador, un 403 a todo.
- **La sesión cambia el `videoId` de una canción:** con la cuenta, YouTube Music puede dar la
  edición de otra región (p. ej. la japonesa de un single), que solo suena con yt-dlp y las
  cookies; la vía rápida (sin cuenta) responde `UNPLAYABLE`. Sin sesión, la misma fila trae la
  edición local. Si yt-dlp falla, «no suenan las canciones de anime/juegos»: se busca otra
  edición sin la cuenta (`resolver::alternative`) y se comprueba yt-dlp (`yt-dlp --version`).
- **Los videoclips no traen álbum** en la ficha de `next`, solo el artista: busca la versión de
  audio de la misma canción (`song_links`).

## macOS y Linux

- **`ffmpeg` con listas HLS de Apple** (fragmentos `BYTERANGE` de un solo archivo MP4) se queda en
  el primer fragmento: un vídeo de 20 s salía de 4 s. Se descarga el archivo entero y `ffmpeg` lo
  copia desde el disco (`animada::single_file`).
- **Las carátulas animadas de Apple no acaban como empiezan:** en bucle, corte en seco. Se funde el
  último segundo con el primero al guardarla (`animada::loop_filter`). Para medir una costura,
  compara con SSIM codificando sin pérdida (`-qp 0`): con pérdida, el primer fotograma (clave)
  siempre se parece menos al último.

- **Una ventana tapada del todo no se dibuja:** las animaciones y las capturas esperan hasta que asoma.
- **Minimizar no libera memoria gráfica en macOS;** ocultar la ventana sí (`window.cpp`).
- **Apps gráficas en macOS no heredan el `PATH`** de la terminal: `audio::search_path` añade
  `/opt/homebrew/bin` y `/usr/local/bin`.
- **Auxiliares en cuarentena en una app descargada:** macOS mata (`SIGKILL`, salida 137) un
  binario sin firma de Apple que tenga `com.apple.quarantine`, aunque lo lance una app ya abierta
  con «Abrir igualmente». La app distribuible se la quita a sus auxiliares la primera vez
  (`audio::release_quarantine`).
- **`codesign --deep` y carpetas con punto en el nombre:** toma `lib/python3.14` o `itcl4.3.8` por
  un paquete y falla con «bundle format unrecognized». El Python de la app distribuible va en
  `Contents/Resources` y la app se firma de dentro afuera, sin `--deep` (`crear-app-macos.sh`).
- **`macdeployqt` y los módulos de otra fórmula de Homebrew:** resuelve el `@rpath` de un plugin
  QML desde una ruta equivocada y, con solo un «ERROR: Cannot resolve rpath» que no para nada, deja
  fuera QtMultimedia (la carátula animada). `completar_qt` de `crear-app-macos.sh` copia lo que
  falte y la comprobación final se para si queda algo.
- **Bash con `LANG=C` (GitHub Actions):** `"$nombre…"` falla con «unbound variable», porque lee
  los bytes de «…» como parte del nombre. Junto a un carácter no ASCII, `${nombre}`.
- **Proxy del sistema:** Qt ignora el proxy de macOS (`window.cpp`); con WPAD roto cada descarga
  fallaba con «NSURLErrorDomain -1003». Se respeta `HTTPS_PROXY`/`HTTP_PROXY`.
- **Inicio de sesión en WebKit:** la prevención de rastreo pierde las cookies en las redirecciones
  de Google y YouTube acaba en `/oops`; se desactiva ([sesion](areas/sesion.md#macos)). En
  WebView2 (Windows) pasa lo mismo: `EnableTrackingPrevention` a falso
  ([sesion](areas/sesion.md#windows)).
- **WebView2: opciones distintas en la misma carpeta de datos:** si otra ventana ya la usa con
  otras opciones, falla al crear el controlador con `0x8007139F` (`ERROR_INVALID_STATE`), y un
  segundo intento en el mismo proceso también; se usa otra carpeta.
- **Disfrazar el agente de usuario** de Chrome en Qt WebEngine: Google lo bloquea («este navegador
  puede no ser seguro») porque contradice `Sec-CH-UA`.
- **Sockets Unix** admiten ~104 bytes de ruta: en pruebas de Discord usa una ruta relativa corta.

## Windows

- **Una tubería con nombre abierta en modo síncrono se atasca:** Windows pone en fila las
  operaciones de un mismo manejador, y la lectura que espera los eventos de mpv bloquea cada orden
  hasta que llega un evento. Se abre «overlapped» y cada operación espera solo a sí misma
  (`tuberia::Tuberia`).
- **`mpv.exe` no arranca sin `vulkan-1.dll`** (salida `0xc0000135`): la ponen los controladores gráficos, así que
  falta en máquinas virtuales y en GitHub Actions. El instalador lleva la oficial de LunarG junto a mpv.
- **Un archivo descargado con otro nombre se empaqueta con ese nombre:** `Descargar` le pone delante el
  identificador de GitHub y `yt-dlp.exe` acabó como `872332768-yt-dlp.exe`, que la app no encuentra. Copia
  siempre con el nombre de destino.
- **Cada proceso auxiliar abre una ventana de consola** si lo lanza una app gráfica: lánzalos con
  `audio::command` (`CREATE_NO_WINDOW`), nunca con `Command::new` a secas.
- **Sin señales, los hijos quedan huérfanos** al cerrar la app a la fuerza: el «job» con
  `KILL_ON_JOB_CLOSE` de `tuberia::kill_children_on_exit` los cierra con ella.
- **souvlaki entra en pánico sin HWND** en Windows (`expect`): `Player.apply_media_controls` pide
  antes la ventana principal y, si no hay, no crea los controles.
- **WebView2 se ve borroso** si el proceso no se declara consciente del DPI por monitor antes de
  crear la ventana (`SetProcessDpiAwarenessContext`): Windows lo dibuja a 96 ppp y lo amplía.
- **Con Qt 6.8 la interfaz no carga** («RectangularShadow is not a type» y la ventana no sale):
  `RectangularShadow` es de Qt 6.9. Hace falta Qt 6.9 o superior también en Windows.
- **PowerShell 5.1 lee los `.ps1` sin BOM como ANSI:** las tildes salen mal. Guarda
  `scripts/crear-instalador-windows.ps1` en UTF-8 **con BOM**.
- **URLs `file://` en Windows:** `format!("file://{}", path.display())` produce `file://C:\...`, que
  Qt interpreta como host en vez de ruta local (la carátula animada o las carpetas de skins fallan
  en silencio). Usa `animada::file_url` (`file:///C:/...` y espacios/`%`/`#`/`?` codificados).
- **`fs::rename` falla en Windows si el destino existe:** borra antes el archivo destino con
  `let _ = fs::remove_file(destino)` al mover temporales (como en `src/animada.rs`).
- **El instalador que lanza la app muere con ella** si hereda su «job»: hace falta
  `JOB_OBJECT_LIMIT_BREAKAWAY_OK` en el «job» y `CREATE_BREAKAWAY_FROM_JOB` al lanzarlo
  (`actualizar.rs`).
- **`cargo check --target x86_64-pc-windows-msvc` desde macOS** necesita el Rust de rustup (el de
  Homebrew no trae ese destino): `PATH=$HOME/.cargo/bin:$PATH cargo check -p musicplayer-login
  --target x86_64-pc-windows-msvc`. El reproductor entero no se puede comprobar así: su `build.rs`
  compila C++ contra Qt.

## Medir

- **Mide siempre en release.** Depuración cambia memoria y tiempos.
- **Mide la CPU con tiempo acumulado:** `ps -o time=` al principio y al final de 25 s, y comprueba
  en la línea `estado:` que sonaba la canción esperada (Inicio cambia de una ejecución a otra).
  `ps %cpu` es una foto de un instante y engaña.
- **Compara memoria entre dos apps hechas igual:** el mismo código con el Qt de Homebrew ocupa ~35 MB más que
  empaquetado. `target/release` contra la app instalada parece una regresión que no existe.
- **Memoria con `footprint`**, la que muestra el Monitor de Actividad; cualquier ventana de Qt Quick
  que se redibuje reserva ~100 MB en el controlador gráfico de macOS
  ([ARCHITECTURE](ARCHITECTURE.md#memoria-y-arranque)).
