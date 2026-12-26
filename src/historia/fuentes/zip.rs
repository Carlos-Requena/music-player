//! Lector mínimo de ZIP (solo lectura, `stored` y `deflate`, con ZIP64) para los Takeout de Google
//! y las exportaciones de ListenBrainz. Lee el directorio central y descomprime cada entrada en
//! streaming con `flate2` (que ya usa la app): no copia el ZIP ni lo carga en memoria. `Escritor` hace el
//! camino contrario, para la copia de los ajustes (`src/copia.rs`).

use std::{
    fs::File,
    io::{Read, Seek, SeekFrom, Write},
};

/// Una entrada del ZIP.
#[derive(Clone, Debug)]
pub struct Entrada {
    pub nombre: String,
    metodo: u16,
    comprimido: u64,
    pub tamano: u64,
    cabecera: u64,
}

fn u16_en(datos: &[u8], en: usize) -> Option<u16> {
    datos.get(en..en + 2).map(|b| u16::from_le_bytes([b[0], b[1]]))
}

fn u32_en(datos: &[u8], en: usize) -> Option<u32> {
    datos.get(en..en + 4).map(|b| u32::from_le_bytes([b[0], b[1], b[2], b[3]]))
}

fn u64_en(datos: &[u8], en: usize) -> Option<u64> {
    datos.get(en..en + 8).map(|b| u64::from_le_bytes(b.try_into().unwrap_or([0; 8])))
}

fn leer_en(archivo: &mut File, desde: u64, largo: usize) -> Result<Vec<u8>, String> {
    let mut datos = vec![0; largo];
    archivo.seek(SeekFrom::Start(desde)).map_err(|e| format!("ZIP: {e}"))?;
    archivo.read_exact(&mut datos).map_err(|e| format!("ZIP: {e}"))?;
    Ok(datos)
}

/// Entradas del ZIP, del directorio central.
pub fn entradas(archivo: &mut File) -> Result<Vec<Entrada>, String> {
    let largo = archivo.metadata().map_err(|e| format!("ZIP: {e}"))?.len();
    let cola = largo.min(65_557);
    let fin = leer_en(archivo, largo - cola, cola as usize)?;
    let pos = (0..fin.len().saturating_sub(21)).rev().find(|&i| u32_en(&fin, i) == Some(0x0605_4b50)).ok_or("No es un ZIP.")?;
    let mut total = u16_en(&fin, pos + 10).unwrap_or(0) as u64;
    let mut tamano_dir = u32_en(&fin, pos + 12).unwrap_or(0) as u64;
    let mut inicio_dir = u32_en(&fin, pos + 16).unwrap_or(0) as u64;
    if total == 0xFFFF || tamano_dir == 0xFFFF_FFFF || inicio_dir == 0xFFFF_FFFF {
        // ZIP64: el localizador va justo antes del final normal.
        let localizador = pos.checked_sub(20).filter(|&l| u32_en(&fin, l) == Some(0x0706_4b50)).ok_or("ZIP64 ilegible.")?;
        let registro = u64_en(&fin, localizador + 8).ok_or("ZIP64 ilegible.")?;
        let datos = leer_en(archivo, registro, 56)?;
        if u32_en(&datos, 0) != Some(0x0606_4b50) {
            return Err("ZIP64 ilegible.".to_owned());
        }
        total = u64_en(&datos, 32).unwrap_or(0);
        tamano_dir = u64_en(&datos, 40).unwrap_or(0);
        inicio_dir = u64_en(&datos, 48).unwrap_or(0);
    }
    if tamano_dir > 256 * 1024 * 1024 {
        return Err("El índice del ZIP es demasiado grande.".to_owned());
    }
    let dir = leer_en(archivo, inicio_dir, tamano_dir as usize)?;
    let mut out = Vec::new();
    let mut i = 0;
    while out.len() < total as usize && u32_en(&dir, i) == Some(0x0201_4b50) {
        let metodo = u16_en(&dir, i + 10).unwrap_or(0);
        let mut comprimido = u32_en(&dir, i + 20).unwrap_or(0) as u64;
        let mut tamano = u32_en(&dir, i + 24).unwrap_or(0) as u64;
        let largo_nombre = u16_en(&dir, i + 28).unwrap_or(0) as usize;
        let largo_extra = u16_en(&dir, i + 30).unwrap_or(0) as usize;
        let largo_comentario = u16_en(&dir, i + 32).unwrap_or(0) as usize;
        let mut cabecera = u32_en(&dir, i + 42).unwrap_or(0) as u64;
        let nombre = String::from_utf8_lossy(dir.get(i + 46..i + 46 + largo_nombre).unwrap_or_default()).into_owned();
        // Campo extra ZIP64 (0x0001): los valores que en la cabecera son 0xFFFFFFFF.
        let extra = dir.get(i + 46 + largo_nombre..i + 46 + largo_nombre + largo_extra).unwrap_or_default();
        let mut j = 0;
        while j + 4 <= extra.len() {
            let (id, largo) = (u16_en(extra, j).unwrap_or(0), u16_en(extra, j + 2).unwrap_or(0) as usize);
            if id == 1 {
                let mut k = j + 4;
                for campo in [&mut tamano, &mut comprimido, &mut cabecera] {
                    if *campo == 0xFFFF_FFFF {
                        *campo = u64_en(extra, k).unwrap_or(0);
                        k += 8;
                    }
                }
            }
            j += 4 + largo;
        }
        out.push(Entrada { nombre, metodo, comprimido, tamano, cabecera });
        i += 46 + largo_nombre + largo_extra + largo_comentario;
    }
    Ok(out)
}

/// Lector del contenido (descomprimido) de una entrada.
pub fn abrir<'a>(archivo: &'a mut File, entrada: &Entrada) -> Result<Box<dyn Read + 'a>, String> {
    let local = leer_en(archivo, entrada.cabecera, 30)?;
    if u32_en(&local, 0) != Some(0x0403_4b50) {
        return Err(format!("ZIP: cabecera rota en {}", entrada.nombre));
    }
    let datos = entrada.cabecera + 30 + u16_en(&local, 26).unwrap_or(0) as u64 + u16_en(&local, 28).unwrap_or(0) as u64;
    archivo.seek(SeekFrom::Start(datos)).map_err(|e| format!("ZIP: {e}"))?;
    let trozo = archivo.take(entrada.comprimido);
    match entrada.metodo {
        0 => Ok(Box::new(trozo)),
        8 => Ok(Box::new(flate2::read::DeflateDecoder::new(trozo))),
        otro => Err(format!("ZIP: método de compresión {otro} no admitido en {}", entrada.nombre)),
    }
}

/// Escribe un ZIP entrada a entrada, comprimiendo solo el texto (las imágenes ya vienen comprimidas). Hasta
/// 4 GB y 65 535 entradas: sin ZIP64.
pub struct Escritor<W: Write> {
    salida: W,
    escrito: u32,
    central: Vec<u8>,
    entradas: u16,
}

impl<W: Write> Escritor<W> {
    pub fn new(salida: W) -> Self {
        Self { salida, escrito: 0, central: Vec::new(), entradas: 0 }
    }

    pub fn mete(&mut self, nombre: &str, datos: &[u8]) -> std::io::Result<()> {
        let grande = || std::io::Error::other("la copia no cabe en un ZIP");
        let mut crc = flate2::Crc::new();
        crc.update(datos);
        let comprime = nombre.ends_with(".json");
        let cuerpo = if comprime {
            let mut codificador = flate2::write::DeflateEncoder::new(Vec::new(), flate2::Compression::default());
            codificador.write_all(datos)?;
            codificador.finish()?
        } else {
            datos.to_vec()
        };
        // Lo común a la cabecera de la entrada y a la del índice: versión, UTF-8 en los nombres, método,
        // 1 de enero de 1980, suma y tamaños.
        let mut campos = Vec::new();
        campos.extend(20u16.to_le_bytes());
        campos.extend(0x0800u16.to_le_bytes());
        campos.extend(if comprime { 8u16 } else { 0 }.to_le_bytes());
        campos.extend(0u16.to_le_bytes());
        campos.extend(0x0021u16.to_le_bytes());
        campos.extend(crc.sum().to_le_bytes());
        campos.extend(u32::try_from(cuerpo.len()).map_err(|_| grande())?.to_le_bytes());
        campos.extend(u32::try_from(datos.len()).map_err(|_| grande())?.to_le_bytes());
        campos.extend(u16::try_from(nombre.len()).map_err(|_| grande())?.to_le_bytes());
        campos.extend(0u16.to_le_bytes());

        self.central.extend(0x0201_4b50u32.to_le_bytes());
        self.central.extend(20u16.to_le_bytes());
        self.central.extend(&campos);
        self.central.extend([0; 10]);
        self.central.extend(self.escrito.to_le_bytes());
        self.central.extend(nombre.as_bytes());

        self.salida.write_all(&0x0403_4b50u32.to_le_bytes())?;
        self.salida.write_all(&campos)?;
        self.salida.write_all(nombre.as_bytes())?;
        self.salida.write_all(&cuerpo)?;
        let largo = u32::try_from(4 + campos.len() + nombre.len() + cuerpo.len()).map_err(|_| grande())?;
        self.escrito = self.escrito.checked_add(largo).ok_or_else(grande)?;
        self.entradas = self.entradas.checked_add(1).ok_or_else(grande)?;
        Ok(())
    }

    /// Escribe el índice y devuelve la salida.
    pub fn acaba(mut self) -> std::io::Result<W> {
        let mut fin = std::mem::take(&mut self.central);
        let largo = fin.len() as u32;
        fin.extend(0x0605_4b50u32.to_le_bytes());
        fin.extend([0; 4]);
        fin.extend(self.entradas.to_le_bytes());
        fin.extend(self.entradas.to_le_bytes());
        fin.extend(largo.to_le_bytes());
        fin.extend(self.escrito.to_le_bytes());
        fin.extend([0, 0]);
        self.salida.write_all(&fin)?;
        self.salida.flush()?;
        Ok(self.salida)
    }
}

#[cfg(test)]
pub mod tests {

    /// ZIP de prueba (sin CRC: el lector no lo comprueba).
    pub fn crear_zip(entradas: &[(&str, &[u8], bool)]) -> Vec<u8> {
        let mut zip = Vec::new();
        let mut central = Vec::new();
        for (nombre, contenido, comprimir) in entradas {
            let datos = if *comprimir {
                let mut codificador = flate2::write::DeflateEncoder::new(Vec::new(), flate2::Compression::default());
                codificador.write_all(contenido).unwrap();
                codificador.finish().unwrap()
            } else {
                contenido.to_vec()
            };
            let metodo: u16 = if *comprimir { 8 } else { 0 };
            let cabecera = zip.len() as u32;
            zip.extend(0x0403_4b50u32.to_le_bytes());
            zip.extend([20, 0, 0, 0]);
            zip.extend(metodo.to_le_bytes());
            zip.extend([0; 8]);
            zip.extend((datos.len() as u32).to_le_bytes());
            zip.extend((contenido.len() as u32).to_le_bytes());
            zip.extend((nombre.len() as u16).to_le_bytes());
            zip.extend([0, 0]);
            zip.extend(nombre.as_bytes());
            zip.extend(&datos);
            central.extend(0x0201_4b50u32.to_le_bytes());
            central.extend([20, 0, 20, 0, 0, 0]);
            central.extend(metodo.to_le_bytes());
            central.extend([0; 8]);
            central.extend((datos.len() as u32).to_le_bytes());
            central.extend((contenido.len() as u32).to_le_bytes());
            central.extend((nombre.len() as u16).to_le_bytes());
            central.extend([0; 12]);
            central.extend(cabecera.to_le_bytes());
            central.extend(nombre.as_bytes());
        }
        let inicio = zip.len() as u32;
        zip.extend(&central);
        zip.extend(0x0605_4b50u32.to_le_bytes());
        zip.extend([0; 4]);
        zip.extend((entradas.len() as u16).to_le_bytes());
        zip.extend((entradas.len() as u16).to_le_bytes());
        zip.extend((central.len() as u32).to_le_bytes());
        zip.extend(inicio.to_le_bytes());
        zip.extend([0, 0]);
        zip
    }

    #[test]
    fn lee_entradas_guardadas_y_comprimidas() {
        let dir = crate::historia::almacen::tests::Temporal::new("zip");
        let ruta = dir.0.join("prueba.zip");
        std::fs::write(&ruta, crear_zip(&[("a.txt", b"hola", false), ("b/c.json", "[1,2,3] ñ".as_bytes(), true)])).unwrap();
        let mut archivo = std::fs::File::open(&ruta).unwrap();
        let entradas = super::entradas(&mut archivo).unwrap();
        assert_eq!(entradas.iter().map(|e| e.nombre.as_str()).collect::<Vec<_>>(), ["a.txt", "b/c.json"]);
        let mut texto = String::new();
        super::abrir(&mut archivo, &entradas[1]).unwrap().read_to_string(&mut texto).unwrap();
        assert_eq!(texto, "[1,2,3] ñ");
        let mut texto = String::new();
        super::abrir(&mut archivo, &entradas[0]).unwrap().read_to_string(&mut texto).unwrap();
        assert_eq!(texto, "hola");
    }

    #[test]
    fn lo_que_escribe_se_vuelve_a_leer() {
        let dir = crate::historia::almacen::tests::Temporal::new("zip-escribe");
        let ruta = dir.0.join("propio.zip");
        let mut zip = super::Escritor::new(std::fs::File::create(&ruta).unwrap());
        zip.mete("a.json", "{\"ñ\": 1}".repeat(50).as_bytes()).unwrap();
        zip.mete("mía/foto.png", &[0, 1, 2]).unwrap();
        zip.acaba().unwrap();
        let mut archivo = std::fs::File::open(&ruta).unwrap();
        let entradas = super::entradas(&mut archivo).unwrap();
        assert_eq!(entradas.iter().map(|e| e.nombre.as_str()).collect::<Vec<_>>(), ["a.json", "mía/foto.png"]);
        let mut datos = Vec::new();
        super::abrir(&mut archivo, &entradas[0]).unwrap().read_to_end(&mut datos).unwrap();
        assert_eq!(datos, "{\"ñ\": 1}".repeat(50).as_bytes());
        let mut datos = Vec::new();
        super::abrir(&mut archivo, &entradas[1]).unwrap().read_to_end(&mut datos).unwrap();
        assert_eq!(datos, [0, 1, 2]);
    }

    use std::io::{Read, Write};
}
