use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

/// Componentes QML del módulo `app.musicplayer` (se registran en el qmldir).
const QML_FILES: &[&str] = &[
    "qml/Main.qml",
    "qml/Ambient.qml",
    "qml/Glass.qml",
    "qml/Cover.qml",
    "qml/TintProbe.qml",
    "qml/Icon.qml",
    "qml/IconButton.qml",
    "qml/SearchField.qml",
    "qml/Slider.qml",
    "qml/TopNav.qml",
    "qml/ViewSwitcher.qml",
    "qml/SectionView.qml",
    "qml/MuroView.qml",
    "qml/CategoriasView.qml",
    "qml/LomosView.qml",
    "qml/BaldasView.qml",
    "qml/MesaView.qml",
    "qml/CubetaView.qml",
    "qml/NowPlayingPanel.qml",
    "qml/LyricsView.qml",
    "qml/PlayerBar.qml",
    "qml/SettingsSheet.qml",
    "qml/AjustesAcerca.qml",
    "qml/AjustesAqui.qml",
    "qml/AjustesAuriculares.qml",
    "qml/AjustesConexion.qml",
    "qml/AjustesCopia.qml",
    "qml/AjustesCuenta.qml",
    "qml/AjustesEcualizador.qml",
    "qml/AjustesImagenes.qml",
    "qml/AjustesSkin.qml",
    "qml/AjustesZonas.qml",
    "qml/LineaOpcion.qml",
    "qml/Interruptor.qml",
    "qml/AroElegida.qml",
    "qml/CarpetaCompartida.qml",
    "qml/PillButton.qml",
    "qml/ArtistHero.qml",
    "qml/AlbumFocalHero.qml",
    "qml/DetailView.qml",
    "qml/InspectView.qml",
    "qml/MiniPlayer.qml",
    "qml/TextField.qml",
    "qml/NowPlayingView.qml",
    "qml/MotionCover.qml",
    "qml/ContextMenu.qml",
    "qml/CategoryBar.qml",
    "qml/Mascot.qml",
    "qml/QueueList.qml",
    "qml/ColaLista.qml",
    "qml/Ritmo.qml",
    "qml/HojaSonido.qml",
    "qml/GloboDj.qml",
    "qml/Accesos.qml",
    "qml/FilasInicio.qml",
    "qml/ChoiceRow.qml",
    "qml/Hoja.qml",
    "qml/CercoFoco.qml",
    "qml/HojaEtiquetas.qml",
    "qml/HojaMezcla.qml",
    "qml/HojaReglas.qml",
    "qml/Frase.qml",
    "qml/Sugerencias.qml",
    "qml/LyricsTiming.qml",
    "qml/Tabs.qml",
    "qml/TabButton.qml",
    "qml/FocusRing.qml",
    "qml/TrackRow.qml",
    "qml/SongTile.qml",
    "qml/WheelScroll.qml",
    "qml/SectionLabel.qml",
    "qml/FocusedCaption.qml",
    "qml/EmptyState.qml",
    "qml/ToastStack.qml",
    "qml/HistoriaView.qml",
    "qml/Tocable.qml",
    "qml/Travesia.qml",
    "qml/CaraHistoria.qml",
    "qml/Palabras.qml",
    "qml/Reloj24.qml",
    "qml/HoyView.qml",
    "qml/FichaHistoria.qml",
    "qml/CarreraView.qml",
    "qml/Sello.qml",
    "qml/SellosView.qml",
    "qml/CompararView.qml",
    "qml/CancionesView.qml",
    "qml/RioCromatico.qml",
    "qml/ResumenMesView.qml",
    "qml/PatronesHitosView.qml",
    "qml/TuAnoView.qml",
    "qml/Decorado.qml",
    "qml/Prisma.qml",
    "qml/Capsula.qml",
    "qml/CartaViva.qml",
    "qml/Vinilo.qml",
    "qml/PistaFila.qml",
    "qml/Resalte.qml",
    "qml/Paleta.qml",
    "qml/RioCaratulas.qml",
    "qml/Descarga.qml",
    "qml/DescargasBar.qml",
    "qml/Horizonte.qml",
    "qml/Viaje.qml",
    "qml/MeGusta.qml",
    "qml/Rebote.qml",
    "qml/Rotulo.qml",
    "qml/Recorrido.qml",
    "qml/TextoVivo.qml",
    "qml/Cifras.qml",
    "qml/BotonPlay.qml",
    "qml/VolumenElastico.qml",
    "qml/CaratulaGiro.qml",
    "qml/BurbujaTiempo.qml",
    "qml/Bandeja.qml",
    "qml/AvisoVersion.qml",
    "qml/FranjaFiltro.qml",
    "qml/HojaPlaylist.qml",
    "qml/Seleccion.qml",
];

/// Singletons QML (tema y datos de ejemplo).
const QML_SINGLETONS: &[&str] = &["qml/Theme.qml", "qml/Catalog.qml", "qml/Onda.qml", "qml/Camara.qml", "qml/Tintes.qml", "qml/Reglas.qml", "qml/Dj.qml", "qml/Ajustes.qml", "qml/Ecualizador.qml"];

/// Sombreadores ya compilados con `scripts/shaders.sh` (qsb). Van en el repositorio para que
/// compilar no necesite qsb; en QML: `qrc:/qt/qml/app/musicplayer/shaders/<nombre>.qsb`.
const SHADERS: &[&str] = &[
    "shaders/fluido.frag",
    "shaders/reflejo.frag",
    "shaders/redondeo.frag",
    "shaders/caratula.frag",
    "shaders/orbita.frag",
    "shaders/rio.frag",
    "shaders/travesia.frag",
    "shaders/arte.frag",
    "shaders/letra.frag",
    "shaders/onda.frag",
    "shaders/liquida.frag", "shaders/descarga.frag",
];

/// Iconos de la bandeja del sistema (`qml/Bandeja.qml`): el disco en silueta para la barra de menús
/// del Mac, que lo tiñe, y en color para las demás.
const TRAY_ICONS: &[&str] = &["assets/bandeja.png", "assets/bandeja@2x.png", "assets/bandeja-color.png"];

fn main() {
    // Aviso si un sombreador cambió y su .qsb no se volvió a compilar.
    for source in SHADERS {
        println!("cargo::rerun-if-changed={source}");
        let modified = |path: &str| std::fs::metadata(path).and_then(|m| m.modified()).ok();
        if let (Some(src), Some(qsb)) = (modified(source), modified(&format!("{source}.qsb"))) {
            if src > qsb {
                println!("cargo::warning={source} es más nuevo que su .qsb: ejecuta scripts/shaders.sh");
            }
        }
    }
    // Application ID de Discord que se incluye en la app (ver COMPILAR.md).
    println!("cargo::rerun-if-env-changed=MUSICPLAYER_DISCORD_ID");
    let module = QmlModule::new("app.musicplayer")
        .qml_files(QML_FILES.iter().copied())
        .qml_files(
            QML_SINGLETONS
                .iter()
                .map(|path| QmlFile::from(path).singleton(true)),
        );

    CxxQtBuilder::new_qml_module(module)
        .qt_module("Gui")
        .qt_module("Quick")
        .qt_module("Network")
        .qrc_resources(SHADERS.iter().map(|source| format!("{source}.qsb")).collect::<Vec<_>>())
        .qrc_resources(TRAY_ICONS.iter().copied())
        .cpp_file("src/window.cpp")
        .cpp_file("src/signals.cpp")
        .files(["src/account.rs", "src/descargas.rs", "src/historia.rs", "src/library.rs", "src/mias.rs", "src/player.rs", "src/plugins.rs", "src/settings.rs"])
        .build();

    // Ventana de inicio de sesión (WebKit del sistema). Solo macOS: en Linux el navegador no
    // está protegido y la sesión se importa de él directamente.
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("macos") {
        println!("cargo::rerun-if-changed=src/login_mac.mm");
        cc::Build::new()
            .cpp(true)
            .file("src/login_mac.mm")
            .flag("-fobjc-arc")
            .flag("-std=c++17")
            .compile("musicplayer_login");
        println!("cargo::rustc-link-lib=framework=Cocoa");
        println!("cargo::rustc-link-lib=framework=WebKit");
    }
}
