//! Caché de tintes de carátula: el color medio de cada miniatura que ya sondeó una vista (la
//! regleta de «Mesa de luz»), para no volver a descargarla ni a medirla.
//!
//! Vive en memoria durante la sesión (la comparten todas las secciones) y en disco en
//! `<caché>/musicplayer/tintes.json`. Se lee en un hilo al arrancar y se escribe en otro, de una
//! vez (archivo aparte y `rename`) y agrupando los cambios seguidos: el hilo de Qt nunca espera al
//! disco. Guarda como mucho `TOPE` tintes; al pasarse, olvida los más antiguos.

use std::{
    collections::HashMap,
    fs,
    path::{Path, PathBuf},
    sync::{Mutex, OnceLock},
    time::Duration,
};

use serde::{Deserialize, Serialize};

/// Tintes que se guardan como mucho (unos 100 KB en disco).
pub const TOPE: usize = 2000;

/// Espera antes de escribir: los tintes llegan de uno en uno cada pocas decenas de milisegundos
/// y se escriben juntos.
const AGRUPAR: Duration = Duration::from_millis(1500);

/// Tintes en orden de llegada (el primero, el más antiguo) con un índice por clave.
#[derive(Default)]
pub struct Tintes {
    orden: Vec<(String, String)>,
    indice: HashMap<String, usize>,
}

/// Forma en disco: `{ "tintes": [["clave", "#rrggbb"], …] }`, del más antiguo al más nuevo.
#[derive(Serialize, Deserialize, Default)]
#[serde(default)]
struct EnDisco {
    tintes: Vec<(String, String)>,
}

/// Quita el tamaño pedido de la URL de una miniatura (`…=w544-h544-l90-rj` → `…`), para que la
/// misma carátula coincida aunque se pida a otro tamaño. Las URL sin tamaño quedan igual.
pub fn normalizar_clave(thumb: &str) -> &str {
    if let Some(at) = thumb.rfind('=') {
        let resto = &thumb[at + 1..];
        let mut partes = resto.splitn(3, '-');
        let es_medida = |parte: Option<&str>, letra: char| {
            parte.is_some_and(|p| p.len() > 1 && p.starts_with(letra) && p[1..].chars().all(|c| c.is_ascii_digit()))
        };
        if es_medida(partes.next(), 'w') && es_medida(partes.next(), 'h') {
            return &thumb[..at];
        }
    }
    thumb
}

/// Un color válido para guardar: `#rrggbb` (o `#aarrggbb`, que pasa a `#rrggbb`).
fn normalizar_color(color: &str) -> Option<String> {
    let hex = color.strip_prefix('#')?;
    if !hex.chars().all(|c| c.is_ascii_hexdigit()) {
        return None;
    }
    match hex.len() {
        6 => Some(format!("#{}", hex.to_ascii_lowercase())),
        8 => Some(format!("#{}", hex[2..].to_ascii_lowercase())),
        _ => None,
    }
}

impl Tintes {
    fn desde(lista: Vec<(String, String)>) -> Self {
        let mut tintes = Self::default();
        for (clave, color) in lista {
            tintes.poner(&clave, &color);
        }
        tintes
    }

    /// Guarda un tinte (el más nuevo). Devuelve si cambió algo.
    pub fn poner(&mut self, clave: &str, color: &str) -> bool {
        let clave = normalizar_clave(clave);
        let Some(color) = normalizar_color(color) else { return false };
        if clave.is_empty() {
            return false;
        }
        if let Some(&at) = self.indice.get(clave) {
            if self.orden[at].1 == color {
                return false;
            }
            self.orden[at].1 = color;
            return true;
        }
        self.indice.insert(clave.to_owned(), self.orden.len());
        self.orden.push((clave.to_owned(), color));
        if self.orden.len() > TOPE {
            // Olvida los más antiguos de una vez (un 10 % más del sobrante, para no recolocar el
            // índice con cada tinte nuevo).
            let quitar = (self.orden.len() - TOPE).max(TOPE / 10).min(self.orden.len());
            self.orden.drain(..quitar);
            self.indice = self.orden.iter().enumerate().map(|(at, (clave, _))| (clave.clone(), at)).collect();
        }
        true
    }

    #[cfg(test)]
    pub fn len(&self) -> usize {
        self.orden.len()
    }

    #[cfg(test)]
    pub fn color(&self, clave: &str) -> Option<&str> {
        self.indice.get(normalizar_clave(clave)).map(|&at| self.orden[at].1.as_str())
    }

    /// Para QML: `{ "clave": "#rrggbb", … }`.
    pub fn json_mapa(&self) -> String {
        let mapa: serde_json::Map<String, serde_json::Value> =
            self.orden.iter().map(|(clave, color)| (clave.clone(), color.clone().into())).collect();
        serde_json::Value::Object(mapa).to_string()
    }

    fn json_disco(&self) -> String {
        serde_json::to_string(&EnDisco { tintes: self.orden.clone() }).unwrap_or_default()
    }
}

/// Lee los tintes guardados; sin archivo, o con uno roto, ninguno.
pub fn leer(path: &Path) -> Tintes {
    let lista = fs::read_to_string(path)
        .ok()
        .and_then(|text| serde_json::from_str::<EnDisco>(&text).ok())
        .map(|disco| disco.tintes)
        .unwrap_or_default();
    Tintes::desde(lista)
}

/// Escribe los tintes de una vez: un archivo aparte que se pone en su sitio con `rename`.
#[cfg(test)]
pub fn escribir(path: &Path, tintes: &Tintes) -> std::io::Result<()> {
    escribir_texto(path, &tintes.json_disco())
}

fn escribir_texto(path: &Path, texto: &str) -> std::io::Result<()> {
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir)?;
    }
    let parcial = path.with_extension("json.nuevo");
    fs::write(&parcial, texto)?;
    fs::rename(&parcial, path)
}

fn ruta() -> Option<PathBuf> {
    dirs::cache_dir().map(|dir| dir.join("musicplayer").join("tintes.json"))
}

/// Estado de la sesión: los tintes, si hay cambios sin escribir y si hay un hilo escribiendo.
struct Estado {
    tintes: Tintes,
    sucio: bool,
    escribiendo: bool,
}

static ESTADO: OnceLock<Mutex<Estado>> = OnceLock::new();

fn estado() -> &'static Mutex<Estado> {
    ESTADO.get_or_init(|| {
        let tintes = ruta().map(|path| leer(&path)).unwrap_or_default();
        Mutex::new(Estado { tintes, sucio: false, escribiendo: false })
    })
}

/// Empieza a leer el archivo en un hilo, para que esté listo cuando una vista lo pida.
pub fn precargar() {
    std::thread::spawn(|| {
        let _ = estado();
    });
}

/// Todos los tintes conocidos, como JSON para QML.
pub fn mapa() -> String {
    estado().lock().map(|estado| estado.tintes.json_mapa()).unwrap_or_else(|_| "{}".into())
}

/// Guarda un tinte y programa la escritura (agrupada, en un hilo).
pub fn guardar(clave: &str, color: &str) {
    let Ok(mut estado) = estado().lock() else { return };
    if !estado.tintes.poner(clave, color) {
        return;
    }
    estado.sucio = true;
    if estado.escribiendo {
        return;
    }
    estado.escribiendo = true;
    std::thread::spawn(|| loop {
        std::thread::sleep(AGRUPAR);
        if !escribir_pendiente(true) {
            return;
        }
    });
}

/// Escribe si hay cambios. Con `hilo`, es el hilo de escritura: al no quedar nada, se marca como
/// terminado y devuelve `false`.
fn escribir_pendiente(hilo: bool) -> bool {
    let texto = {
        let Ok(mut estado) = estado().lock() else { return false };
        if !estado.sucio {
            if hilo {
                estado.escribiendo = false;
            }
            return false;
        }
        estado.sucio = false;
        estado.tintes.json_disco()
    };
    let Some(path) = ruta() else { return false };
    if let Err(error) = escribir_texto(&path, &texto) {
        eprintln!("tintes: no se pudieron guardar en {}: {error}", path.display());
    }
    true
}

/// Al cerrar la app: escribe lo que quede sin esperar al hilo.
pub fn guardar_ya() {
    if ESTADO.get().is_some() {
        escribir_pendiente(false);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn carpeta(nombre: &str) -> PathBuf {
        // Dentro de `target/`, no en `temp_dir()` (TRAMPAS).
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("target")
            .join(format!("prueba-tintes-{nombre}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        dir
    }

    #[test]
    fn clave_sin_tamano() {
        let base = "https://lh3.googleusercontent.com/abc_DEF";
        assert_eq!(normalizar_clave(&format!("{base}=w544-h544-l90-rj")), base);
        assert_eq!(normalizar_clave(&format!("{base}=w60-h60")), base);
        assert_eq!(normalizar_clave(base), base);
        // Un `=` que no es un tamaño se queda.
        assert_eq!(normalizar_clave("https://x/y?a=b"), "https://x/y?a=b");
        assert_eq!(normalizar_clave("https://x/y=s120"), "https://x/y=s120");
    }

    #[test]
    fn colores_validos() {
        let mut tintes = Tintes::default();
        assert!(tintes.poner("a=w544-h544", "#AABBCC"));
        assert_eq!(tintes.color("a=w60-h60"), Some("#aabbcc"));
        assert!(tintes.poner("b", "#ff112233"));
        assert_eq!(tintes.color("b"), Some("#112233"));
        assert!(!tintes.poner("c", "rojo"));
        assert!(!tintes.poner("", "#000000"));
        assert!(!tintes.poner("a", "#aabbcc"));
        assert_eq!(tintes.len(), 2);
    }

    #[test]
    fn escribe_de_una_vez_y_relee() {
        let dir = carpeta("disco");
        let path = dir.join("tintes.json");
        // Sin archivo, o roto: vacío, sin fallar.
        assert_eq!(leer(&path).len(), 0);
        fs::create_dir_all(&dir).unwrap();
        fs::write(&path, "no es json").unwrap();
        assert_eq!(leer(&path).len(), 0);

        let mut tintes = Tintes::default();
        tintes.poner("https://x/1=w544-h544", "#102030");
        tintes.poner("https://x/2", "#405060");
        escribir(&path, &tintes).unwrap();
        tintes.poner("https://x/3", "#708090");
        escribir(&path, &tintes).unwrap();
        assert!(!path.with_extension("json.nuevo").exists());

        let leidos = leer(&path);
        assert_eq!(leidos.len(), 3);
        assert_eq!(leidos.color("https://x/1=w60-h60"), Some("#102030"));
        assert_eq!(leidos.color("https://x/3"), Some("#708090"));
        let mapa: serde_json::Value = serde_json::from_str(&leidos.json_mapa()).unwrap();
        assert_eq!(mapa["https://x/2"], "#405060");
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn no_pasa_del_tope_y_olvida_los_antiguos() {
        let dir = carpeta("tope");
        let path = dir.join("tintes.json");
        let mut tintes = Tintes::default();
        for i in 0..TOPE + 50 {
            tintes.poner(&format!("https://x/{i}"), "#123456");
            assert!(tintes.len() <= TOPE);
        }
        assert!(tintes.color("https://x/0").is_none());
        assert_eq!(tintes.color(&format!("https://x/{}", TOPE + 49)), Some("#123456"));
        escribir(&path, &tintes).unwrap();
        let leidos = leer(&path);
        assert_eq!(leidos.len(), tintes.len());
        assert!(leidos.color(&format!("https://x/{}", TOPE + 49)).is_some());
        // Un archivo con más de la cuenta (de otra versión) también se recorta al leerlo.
        let sobrado = EnDisco { tintes: (0..TOPE + 300).map(|i| (format!("k{i}"), "#000000".to_owned())).collect() };
        fs::write(&path, serde_json::to_string(&sobrado).unwrap()).unwrap();
        let leidos = leer(&path);
        assert!(leidos.len() <= TOPE);
        assert!(leidos.color(&format!("k{}", TOPE + 299)).is_some());
        let _ = fs::remove_dir_all(dir);
    }
}
