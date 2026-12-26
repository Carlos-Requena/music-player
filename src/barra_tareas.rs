//! Botones en la miniatura de la barra de tareas de Windows: anterior, reproducir o pausar, siguiente y «Me gusta».
//!
//! `instala` se engancha a la ventana y `pon` dice cómo están los botones; las dos, desde el hilo de la interfaz. No
//! sabe nada de Qt ni del reproductor: avisa con una `Orden`. Si algo falla, se queda sin botones y ya está.
//!
//! Los dibujos son los trazos de `Theme.qml` (lo comprueba una prueba), pintados aquí al tamaño exacto que pide
//! cada pantalla y en claro u oscuro según la barra.

#![cfg_attr(not(windows), allow(dead_code))]

/// Trazos en una caja de 24×24, en el orden de los botones y con el nombre que tienen en `Theme.qml`.
const TRAZOS: [(&str, &str); 5] = [
    ("iconPrevious", "M19 5.5v13L9 12z M5 5h2v14H5z"),
    ("iconPlay", "M8 5v14l11-7z"),
    ("iconPause", "M7 5h3.5v14H7z M13.5 5H17v14h-3.5z"),
    ("iconNext", "M5 5.5v13L15 12z M17 5h2v14h-2z"),
    ("iconHeart", "M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"),
];
const ANTERIOR: usize = 0;
const REPRODUCIR: usize = 1;
const PAUSA: usize = 2;
const SIGUIENTE: usize = 3;
const CORAZON: usize = 4;

/// Grosor de línea de `Icon.qml`, en la caja de 24.
const LINEA: f64 = 1.8;

type Punto = (f64, f64);

/// Pasa un trazo SVG a polígonos. Entiende lo que usan los de arriba: `M L H V S C A Z`, en grande y en pequeño.
fn poligonos(trazo: &str) -> Vec<Vec<Punto>> {
    let mut letras = trazo.char_indices().peekable();
    // Trozos: una letra o un número (los signos y los puntos separan: `s-7-4.4-7`).
    let mut trozos: Vec<&str> = Vec::new();
    while let Some((i, c)) = letras.next() {
        if c.is_ascii_alphabetic() {
            trozos.push(&trazo[i..i + 1]);
        } else if c.is_ascii_digit() || c == '-' || c == '.' {
            let (mut fin, mut punto) = (i + 1, c == '.');
            while let Some(&(j, d)) = letras.peek() {
                if !(d.is_ascii_digit() || d == '.' && !punto) {
                    break;
                }
                punto |= d == '.';
                fin = j + 1;
                letras.next();
            }
            trozos.push(&trazo[i..fin]);
        }
    }
    let mut out: Vec<Vec<Punto>> = Vec::new();
    let (mut aqui, mut control, mut orden): (Punto, Punto, char) = ((0.0, 0.0), (0.0, 0.0), 'M');
    let mut i = 0;
    while i < trozos.len() {
        if let Some(letra) = trozos[i].chars().next().filter(char::is_ascii_alphabetic) {
            orden = letra;
            i += 1;
            if orden.eq_ignore_ascii_case(&'z') {
                if let Some(primero) = out.last().and_then(|p| p.first()).copied() {
                    aqui = primero;
                }
                continue;
            }
        }
        let cuantos = match orden.to_ascii_lowercase() { 'h' | 'v' => 1, 'm' | 'l' => 2, 's' => 4, 'c' => 6, 'a' => 7, _ => return out };
        let Some(n) = trozos.get(i..i + cuantos).and_then(|t| t.iter().map(|n| n.parse::<f64>().ok()).collect::<Option<Vec<_>>>()) else { return out };
        i += cuantos;
        let base = if orden.is_ascii_lowercase() { aqui } else { (0.0, 0.0) };
        let en = |x: f64, y: f64| (base.0 + x, base.1 + y);
        let antes = aqui;
        let mut siguiente_control = None;
        match orden.to_ascii_lowercase() {
            'm' => {
                aqui = en(n[0], n[1]);
                out.push(vec![aqui]);
                // Los pares que siguen son líneas.
                orden = if orden == 'm' { 'l' } else { 'L' };
                control = aqui;
                continue;
            }
            'l' => aqui = en(n[0], n[1]),
            'h' => aqui = (base.0 + n[0], aqui.1),
            'v' => aqui = (aqui.0, base.1 + n[0]),
            'c' | 's' => {
                let corta = n.len() == 4;
                let uno = if corta { (2.0 * antes.0 - control.0, 2.0 * antes.1 - control.1) } else { en(n[0], n[1]) };
                let resto = if corta { &n[..] } else { &n[2..] };
                let (dos, fin) = (en(resto[0], resto[1]), en(resto[2], resto[3]));
                for paso in 1..16 {
                    let t = f64::from(paso) / 16.0;
                    let u = 1.0 - t;
                    let mezcla = |a: f64, b: f64, c: f64, d: f64| u * u * u * a + 3.0 * u * u * t * b + 3.0 * u * t * t * c + t * t * t * d;
                    anade(&mut out, (mezcla(antes.0, uno.0, dos.0, fin.0), mezcla(antes.1, uno.1, dos.1, fin.1)));
                }
                aqui = fin;
                siguiente_control = Some(dos);
            }
            _ => {
                let fin = en(n[5], n[6]);
                arco(&mut out, antes, n[0], n[3] != 0.0, n[4] != 0.0, fin);
                aqui = fin;
            }
        }
        anade(&mut out, aqui);
        // Tras algo que no es una curva, el control de `S` es el propio punto.
        control = siguiente_control.unwrap_or(aqui);
    }
    out
}

fn anade(out: &mut [Vec<Punto>], punto: Punto) {
    if let Some(ultimo) = out.last_mut() {
        ultimo.push(punto);
    }
}

/// Un arco de círculo (los dos radios son iguales en estos dibujos).
fn arco(out: &mut [Vec<Punto>], de: Punto, radio: f64, largo: bool, horario: bool, a: Punto) {
    let (dx, dy) = ((a.0 - de.0) / 2.0, (a.1 - de.1) / 2.0);
    let medio = dx.hypot(dy);
    if medio == 0.0 || radio == 0.0 {
        return;
    }
    let radio = radio.max(medio);
    let lejos = (radio * radio - medio * medio).max(0.0).sqrt() / medio * if largo == horario { -1.0 } else { 1.0 };
    let centro = (de.0 + dx - dy * lejos, de.1 + dy + dx * lejos);
    let angulo = |p: Punto| (p.1 - centro.1).atan2(p.0 - centro.0);
    let vuelta = std::f64::consts::TAU;
    let mut gira = (angulo(a) - angulo(de)).rem_euclid(vuelta);
    if !horario {
        gira -= vuelta;
    }
    for paso in 1..24 {
        let ang = angulo(de) + gira * f64::from(paso) / 24.0;
        anade(out, (centro.0 + radio * ang.cos(), centro.1 + radio * ang.sin()));
    }
}

/// Lo tapado que queda cada píxel (0–255) de un trazo pintado a `lado` × `lado`: relleno o solo su línea.
fn pinta(trazo: &str, lado: usize, relleno: bool) -> Vec<u8> {
    const MUESTRAS: usize = 4;
    let poligonos = poligonos(trazo);
    let escala = 24.0 / lado as f64;
    let dentro = |p: Punto| {
        // Por vueltas: los trozos de un mismo dibujo se suman.
        let mut vueltas = 0;
        for poligono in &poligonos {
            for (i, &a) in poligono.iter().enumerate() {
                let b = poligono[(i + 1) % poligono.len()];
                if (a.1 <= p.1) != (b.1 <= p.1) && p.0 < a.0 + (p.1 - a.1) / (b.1 - a.1) * (b.0 - a.0) {
                    vueltas += if b.1 > a.1 { 1 } else { -1 };
                }
            }
        }
        vueltas != 0
    };
    let en_la_linea = |p: Punto| {
        poligonos.iter().any(|poligono| {
            poligono.iter().enumerate().any(|(i, &a)| {
                let b = poligono[(i + 1) % poligono.len()];
                let (dx, dy) = (b.0 - a.0, b.1 - a.1);
                let largo = dx * dx + dy * dy;
                let t = if largo == 0.0 { 0.0 } else { (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / largo).clamp(0.0, 1.0) };
                (p.0 - a.0 - t * dx).hypot(p.1 - a.1 - t * dy) <= LINEA / 2.0
            })
        })
    };
    let mut out = Vec::with_capacity(lado * lado);
    for y in 0..lado {
        for x in 0..lado {
            let tapadas = (0..MUESTRAS * MUESTRAS)
                .filter(|m| {
                    let en = |pixel: usize, m: usize| (pixel as f64 + (m as f64 + 0.5) / MUESTRAS as f64) * escala;
                    let p = (en(x, m % MUESTRAS), en(y, m / MUESTRAS));
                    if relleno { dentro(p) } else { en_la_linea(p) }
                })
                .count();
            out.push((tapadas * 255 / (MUESTRAS * MUESTRAS)) as u8);
        }
    }
    out
}

/// Lo que se ha pulsado.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Orden {
    Anterior,
    Alternar,
    Siguiente,
    MeGusta,
}

/// Cómo están los botones, con sus nombres ya traducidos.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Estado {
    /// Hay algo puesto: sin ello, apagados.
    pub hay: bool,
    pub sonando: bool,
    pub gusta: bool,
    /// Con sesión y una canción de YouTube.
    pub puede_gustar: bool,
    /// Anterior, reproducir o pausar, siguiente y «Me gusta».
    pub nombres: [String; 4],
}

impl Estado {
    /// Trazo de cada botón, si va relleno y si se puede pulsar.
    fn botones(&self) -> [(usize, bool, bool); 4] {
        [
            (ANTERIOR, true, self.hay),
            (if self.sonando { PAUSA } else { REPRODUCIR }, true, self.hay),
            (SIGUIENTE, true, self.hay),
            (CORAZON, self.gusta, self.hay && self.puede_gustar),
        ]
    }
}

/// Deja los botones de la ventana (su `HWND`) como dice `estado`; la primera vez se engancha a ella y avisa por
/// `avisa`. Desde el hilo de la interfaz. Fuera de Windows no hace nada.
pub fn actualiza(ventana: *mut std::ffi::c_void, estado: Estado, avisa: impl Fn(Orden) + 'static) {
    #[cfg(windows)]
    {
        ventana::instala(ventana, avisa);
        ventana::pon(estado);
    }
    #[cfg(not(windows))]
    let _ = (ventana, estado, avisa);
}

#[cfg(windows)]
mod ventana {
    use std::{cell::RefCell, ffi::c_void};

    use windows::{
        core::{w, Result, PCWSTR},
        Win32::{
            Foundation::{HWND, LPARAM, LRESULT, WPARAM},
            Graphics::Gdi::{CreateBitmap, CreateDIBSection, DeleteObject, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS, HGDIOBJ},
            System::{
                Com::{CoCreateInstance, CLSCTX_INPROC_SERVER},
                Registry::{RegGetValueW, HKEY_CURRENT_USER, RRF_RT_REG_DWORD},
            },
            UI::{
                HiDpi::{GetDpiForWindow, GetSystemMetricsForDpi},
                Shell::{
                    DefSubclassProc, ITaskbarList3, RemoveWindowSubclass, SetWindowSubclass, TaskbarList, THBF_DISABLED, THBF_ENABLED, THBN_CLICKED,
                    THB_FLAGS, THB_ICON, THB_TOOLTIP, THUMBBUTTON,
                },
                WindowsAndMessaging::{
                    ChangeWindowMessageFilterEx, CreateIconIndirect, DestroyIcon, RegisterWindowMessageW, HICON, ICONINFO, MSGFLT_ALLOW,
                    SM_CXSMICON, WM_COMMAND, WM_DPICHANGED, WM_NCDESTROY, WM_SETTINGCHANGE,
                },
            },
        },
    };

    use super::{pinta, Estado, Orden, TRAZOS};

    /// Identificadores de los botones y del enganche; cualquiera que no use Qt vale.
    const PRIMERO: u32 = 0x4d50;
    const ENGANCHE: usize = 0x4d50;

    /// Un icono que se suelta solo.
    struct Icono(HICON);

    impl Drop for Icono {
        fn drop(&mut self) {
            // SAFETY: lo ha creado `icono` y nadie más lo suelta.
            let _ = unsafe { DestroyIcon(self.0) };
        }
    }

    struct Barra {
        ventana: HWND,
        creada: u32,
        avisa: Box<dyn Fn(Orden)>,
        estado: Estado,
        /// El botón de la barra existe y ya tiene los nuestros.
        lista: Option<ITaskbarList3>,
        /// Los que se ven: la barra los sigue usando.
        iconos: Vec<Icono>,
    }

    thread_local! {
        /// Solo del hilo de la interfaz.
        static BARRA: RefCell<Option<Barra>> = const { RefCell::new(None) };
    }

    /// Se engancha a la ventana. Repetirlo no hace nada.
    ///
    /// Mientras se habla con la barra pueden entrar mensajes en esta misma ventana: por eso nunca se le pregunta
    /// nada con `BARRA` cogida, y si está cogida no se insiste.
    pub fn instala(ventana: *mut c_void, avisa: impl Fn(Orden) + 'static) {
        let ventana = HWND(ventana);
        if ventana.is_invalid() || BARRA.with(|b| b.try_borrow().map_or(true, |b| b.is_some())) {
            return;
        }
        // SAFETY: `ventana` es de este hilo y `atiende` vive tanto como el programa; se desengancha al destruirse.
        let creada = unsafe {
            let creada = RegisterWindowMessageW(w!("TaskbarButtonCreated"));
            if creada == 0 || !SetWindowSubclass(ventana, Some(atiende), ENGANCHE, 0).as_bool() {
                eprintln!("barra de tareas: no se puede enganchar a la ventana");
                return;
            }
            // Si la app va como administrador, Windows no deja pasar los mensajes del Explorador.
            let _ = ChangeWindowMessageFilterEx(ventana, creada, MSGFLT_ALLOW, None);
            let _ = ChangeWindowMessageFilterEx(ventana, WM_COMMAND, MSGFLT_ALLOW, None);
            creada
        };
        BARRA.with(|b| {
            if let Ok(mut b) = b.try_borrow_mut() {
                *b = Some(Barra { ventana, creada, avisa: Box::new(avisa), estado: Estado::default(), lista: None, iconos: Vec::new() });
            }
        });
        // La ventana ya se ve: el aviso de que tiene botón pudo pasar antes de engancharse.
        monta();
    }

    /// Cambia los botones, si ha cambiado algo.
    pub fn pon(estado: Estado) {
        let cambia = BARRA.with(|b| {
            let Ok(mut b) = b.try_borrow_mut() else { return false };
            let Some(barra) = b.as_mut().filter(|barra| barra.estado != estado) else { return false };
            barra.estado = estado;
            true
        });
        if cambia {
            refresca();
        }
    }

    /// Añade los botones a una miniatura que aún no los tiene.
    fn monta() {
        let Some(ventana) = BARRA.with(|b| b.try_borrow().ok()?.as_ref().map(|barra| barra.ventana)) else { return };
        let monta = || -> Result<(ITaskbarList3, Vec<Icono>)> {
            let (botones, iconos) = botones()?;
            // SAFETY: llamadas COM corrientes desde el hilo de la interfaz, que Qt ya ha preparado para COM.
            unsafe {
                let lista: ITaskbarList3 = CoCreateInstance(&TaskbarList, None, CLSCTX_INPROC_SERVER)?;
                lista.HrInit()?;
                lista.ThumbBarAddButtons(ventana, &botones)?;
                Ok((lista, iconos))
            }
        };
        match monta() {
            Ok((lista, iconos)) => guarda(Some(lista), iconos),
            // Sin botón en la barra todavía (o con la ventana en la bandeja): llegará su aviso.
            Err(error) => eprintln!("barra de tareas: {error}"),
        }
    }

    fn refresca() {
        let Some((ventana, lista)) = BARRA.with(|b| {
            let b = b.try_borrow().ok()?;
            let barra = b.as_ref()?;
            Some((barra.ventana, barra.lista.clone()?))
        }) else {
            return;
        };
        let nuevos = botones().and_then(|(botones, iconos)| {
            // SAFETY: como en `monta`; los iconos siguen vivos hasta que `guarda` pone estos en su sitio.
            unsafe { lista.ThumbBarUpdateButtons(ventana, &botones) }.map(|()| iconos)
        });
        match nuevos {
            Ok(iconos) => guarda(None, iconos),
            Err(error) => eprintln!("barra de tareas: {error}"),
        }
    }

    /// Se queda con los iconos que ya usa la barra y suelta los de antes.
    fn guarda(lista: Option<ITaskbarList3>, iconos: Vec<Icono>) {
        let viejos = BARRA.with(|b| {
            let Ok(mut b) = b.try_borrow_mut() else { return iconos };
            let Some(barra) = b.as_mut() else { return iconos };
            if lista.is_some() {
                barra.lista = lista;
            }
            std::mem::replace(&mut barra.iconos, iconos)
        });
        drop(viejos);
    }

    /// Los cuatro botones tal como tienen que estar, con sus iconos.
    fn botones() -> Result<([THUMBBUTTON; 4], Vec<Icono>)> {
        let (ventana, estado) = BARRA
            .with(|b| b.try_borrow().ok()?.as_ref().map(|barra| (barra.ventana, barra.estado.clone())))
            .ok_or_else(windows::core::Error::empty)?;
        // SAFETY: consultas sin efectos sobre una ventana de este hilo.
        let lado = unsafe { GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForWindow(ventana).max(96)) }.clamp(16, 256) as usize;
        let gris = if barra_clara() { 0x20 } else { 0xff };
        let mut iconos = Vec::with_capacity(4);
        let mut botones = [THUMBBUTTON::default(); 4];
        for (i, (trazo, relleno, activo)) in estado.botones().into_iter().enumerate() {
            let icono = icono(&pinta(TRAZOS[trazo].1, lado, relleno), lado, gris)?;
            let boton = &mut botones[i];
            boton.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
            boton.iId = PRIMERO + i as u32;
            boton.hIcon = icono.0;
            boton.dwFlags = if activo { THBF_ENABLED } else { THBF_DISABLED };
            // Queda sitio para el cero del final.
            let sitio = boton.szTip.len() - 1;
            for (hueco, letra) in boton.szTip[..sitio].iter_mut().zip(estado.nombres[i].encode_utf16()) {
                *hueco = letra;
            }
            iconos.push(icono);
        }
        Ok((botones, iconos))
    }

    /// La barra va en claro (`SystemUsesLightTheme`); si no se sabe, en oscuro, que es como viene Windows.
    fn barra_clara() -> bool {
        let (mut valor, mut largo) = (0u32, size_of::<u32>() as u32);
        // SAFETY: `valor` y `largo` viven durante la llamada y miden lo que se dice.
        let leido = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                w!(r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"),
                w!("SystemUsesLightTheme"),
                RRF_RT_REG_DWORD,
                None,
                Some((&raw mut valor).cast()),
                Some(&raw mut largo),
            )
        };
        leido.is_ok() && valor != 0
    }

    /// Un icono de un solo tono con la transparencia de `tapado`.
    fn icono(tapado: &[u8], lado: usize, gris: u8) -> Result<Icono> {
        let cabecera = BITMAPINFO {
            bmiHeader: BITMAPINFOHEADER {
                biSize: size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: lado as i32,
                // Negativo: de arriba abajo.
                biHeight: -(lado as i32),
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            },
            ..Default::default()
        };
        // SAFETY: `CreateDIBSection` deja en `bits` sitio para `lado * lado` píxeles de 4 bytes, que es lo que se
        // escribe. Los dos mapas de bits se copian en el icono y se sueltan aquí.
        unsafe {
            let mut bits = std::ptr::null_mut();
            let color = CreateDIBSection(None, &cabecera, DIB_RGB_COLORS, &mut bits, None, 0)?;
            let pixeles = std::slice::from_raw_parts_mut(bits.cast::<u32>(), lado * lado);
            for (pixel, &alfa) in pixeles.iter_mut().zip(tapado) {
                *pixel = u32::from_be_bytes([alfa, gris, gris, gris]);
            }
            let mascara = CreateBitmap(lado as i32, lado as i32, 1, 1, None);
            let icono = CreateIconIndirect(&ICONINFO { fIcon: true.into(), xHotspot: 0, yHotspot: 0, hbmMask: mascara, hbmColor: color });
            let _ = DeleteObject(HGDIOBJ(color.0));
            let _ = DeleteObject(HGDIOBJ(mascara.0));
            icono.map(Icono)
        }
    }

    /// Mensajes de la ventana, antes de que los vea Qt. Todo lo que no es nuestro sigue su camino.
    unsafe extern "system" fn atiende(ventana: HWND, mensaje: u32, w: WPARAM, l: LPARAM, _: usize, _: usize) -> LRESULT {
        // El botón de la barra es nuevo: al enseñar la ventana, al volver de la bandeja o si se reinicia el Explorador.
        if BARRA.with(|b| b.try_borrow().is_ok_and(|b| b.as_ref().is_some_and(|barra| barra.creada == mensaje))) {
            monta();
        }
        match mensaje {
            WM_COMMAND if (w.0 >> 16) as u32 & 0xffff == THBN_CLICKED => {
                let orden = match (w.0 as u32 & 0xffff).wrapping_sub(PRIMERO) {
                    0 => Some(Orden::Anterior),
                    1 => Some(Orden::Alternar),
                    2 => Some(Orden::Siguiente),
                    3 => Some(Orden::MeGusta),
                    _ => None,
                };
                if let Some(orden) = orden {
                    BARRA.with(|b| {
                        if let Some(barra) = b.try_borrow().ok().as_ref().and_then(|b| b.as_ref()) {
                            (barra.avisa)(orden);
                        }
                    });
                    return LRESULT(0);
                }
            }
            // Otra pantalla, u otra barra: los iconos se pintan otra vez.
            WM_DPICHANGED => refresca(),
            WM_SETTINGCHANGE if es(l, "ImmersiveColorSet") => refresca(),
            WM_NCDESTROY => {
                // SAFETY: es el enganche que puso `instala`.
                let _ = unsafe { RemoveWindowSubclass(ventana, Some(atiende), ENGANCHE) };
                let fuera = BARRA.with(|b| b.try_borrow_mut().ok().and_then(|mut b| b.take()));
                drop(fuera);
            }
            _ => {}
        }
        // SAFETY: lo mismo que ha llegado, para el siguiente.
        unsafe { DefSubclassProc(ventana, mensaje, w, l) }
    }

    /// El texto al que apunta `l` es `texto`.
    fn es(l: LPARAM, texto: &str) -> bool {
        // SAFETY: en `WM_SETTINGCHANGE`, `l` es nulo o un texto acabado en cero.
        l.0 != 0 && unsafe { PCWSTR(l.0 as *const u16).to_string() }.is_ok_and(|t| t == texto)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn los_trazos_son_los_de_la_interfaz() {
        let theme = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/qml/Theme.qml")).unwrap();
        for (nombre, trazo) in TRAZOS {
            assert!(theme.contains(&format!("{nombre}: \"{trazo}\"")), "{nombre}");
        }
    }

    /// Parte tapada de la caja, de 0 a 1.
    fn tapado(trazo: usize, lado: usize, relleno: bool) -> f64 {
        pinta(TRAZOS[trazo].1, lado, relleno).iter().map(|a| f64::from(*a) / 255.0).sum::<f64>() / (lado * lado) as f64
    }

    #[test]
    fn se_pintan_a_cualquier_tamano() {
        // El triángulo de reproducir mide 14 × 11 / 2 de los 576 de la caja; las dos barras de la pausa, 3,5 × 14.
        for lado in [16, 20, 24, 32, 48] {
            assert!((tapado(REPRODUCIR, lado, true) - 77.0 / 576.0).abs() < 0.012, "{lado}: {}", tapado(REPRODUCIR, lado, true));
            assert!((tapado(PAUSA, lado, true) - 98.0 / 576.0).abs() < 0.012, "{lado}: {}", tapado(PAUSA, lado, true));
        }
        let play = pinta(TRAZOS[REPRODUCIR].1, 24, true);
        assert_eq!((play[12 * 24 + 10], play[12 * 24 + 4], play[2 * 24 + 10]), (255, 0, 0));
        // Anterior y siguiente son el mismo dibujo del revés.
        let (previo, siguiente) = (pinta(TRAZOS[ANTERIOR].1, 24, true), pinta(TRAZOS[SIGUIENTE].1, 24, true));
        for y in 0..24 {
            for x in 0..24 {
                assert!(previo[y * 24 + x].abs_diff(siguiente[y * 24 + 23 - x]) <= 32, "{x},{y}");
            }
        }
    }

    #[test]
    fn el_corazon_con_curvas_y_arcos() {
        let lleno = pinta(TRAZOS[CORAZON].1, 24, true);
        let en = |dibujo: &[u8], x: usize, y: usize| dibujo[y * 24 + x];
        // Lleno en el centro y en los dos lóbulos; vacío en el valle de arriba y en las esquinas.
        assert_eq!((en(&lleno, 12, 13), en(&lleno, 7, 9), en(&lleno, 16, 9)), (255, 255, 255));
        assert_eq!((en(&lleno, 12, 5), en(&lleno, 3, 3), en(&lleno, 4, 18), en(&lleno, 20, 18)), (0, 0, 0, 0));
        // Sin dar, solo la línea: hueco por dentro.
        let linea = pinta(TRAZOS[CORAZON].1, 24, false);
        assert_eq!(en(&linea, 12, 13), 0);
        assert!(en(&linea, 5, 10) > 128 && tapado(CORAZON, 24, false) < tapado(CORAZON, 24, true));
        // No se sale de la caja.
        let bordes = |d: &[u8]| (0..24).all(|i| en(d, i, 0) == 0 && en(d, i, 23) == 0 && en(d, 0, i) == 0 && en(d, 23, i) == 0);
        assert!(bordes(&lleno) && bordes(&linea));
    }

    #[test]
    fn cada_boton_segun_lo_que_suena() {
        assert!(Estado::default().botones().iter().all(|(_, _, activo)| !activo));
        let sonando = Estado { hay: true, sonando: true, gusta: true, puede_gustar: true, ..Default::default() };
        assert_eq!(sonando.botones(), [(ANTERIOR, true, true), (PAUSA, true, true), (SIGUIENTE, true, true), (CORAZON, true, true)]);
        let sin_sesion = Estado { hay: true, ..Default::default() };
        assert_eq!(sin_sesion.botones()[1..], [(REPRODUCIR, true, true), (SIGUIENTE, true, true), (CORAZON, false, false)]);
    }
}
