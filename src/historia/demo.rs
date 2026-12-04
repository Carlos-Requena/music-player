//! Datos de demostración (deterministas) para ver y capturar la Historia sin la historia real:
//! de noviembre de 2025 al 4 de diciembre de 2026, con sesiones en el Mac (esta app, con saltos y
//! contexto) y en el móvil (YouTube Music con hora estimada y, desde junio, Last.fm con hora
//! exacta), un hueco en febrero, un maratón en marzo, la obsesión de marzo, el descubrimiento de
//! junio, el regreso de octubre y notas de mes.
//!
//! Se activan con `--demo-historia` o `MUSICPLAYER_DEMO_HISTORIA=1` y van **siempre** a una
//! carpeta temporal propia (`demo::directorio`), nunca a la historia del propietario. Sin
//! `videoId` ni carátulas: nada se reproduce por error y no se pide nada a la red.

use std::path::PathBuf;

use super::{
    almacen::Almacen,
    fusion::{self, Escucha, Precision},
    tiempo::{self, Fecha},
};

/// «Hoy» de la demostración.
pub const HOY: Fecha = Fecha { anio: 2026, mes: 12, dia: 4 };
const DESDE: Fecha = Fecha { anio: 2025, mes: 11, dia: 1 };

/// Carpeta temporal de la demostración (se vacía al activarla).
pub fn directorio() -> PathBuf {
    std::env::temp_dir().join("musicplayer-demo-historia")
}

struct Artista {
    nombre: &'static str,
    album: &'static str,
    canciones: &'static [(&'static str, u32)],
}

const CATALOGO: &[Artista] = &[
    Artista { nombre: "YOASOBI", album: "THE BOOK", canciones: &[("夜に駆ける", 261), ("アイドル", 213), ("群青", 249), ("ハルジオン", 237), ("怪物", 206), ("祝福", 199), ("勇者", 196)] },
    Artista { nombre: "Kenshi Yonezu", album: "STRAY SHEEP", canciones: &[("Lemon", 255), ("KICK BACK", 193), ("感電", 254), ("馬と鹿", 252), ("さよーならまたいつか！", 223), ("Plazma", 182)] },
    Artista { nombre: "Ado", album: "", canciones: &[("うっせぇわ", 204), ("新時代", 228), ("唱", 189), ("踊", 212)] },
    Artista { nombre: "Eve", album: "", canciones: &[("廻廻奇譚", 223), ("心予報", 225), ("ファイトソング", 214), ("ドラマツルギー", 245)] },
    Artista { nombre: "Vaundy", album: "", canciones: &[("怪獣の花唄", 223), ("踊り子", 186), ("不可幸力", 254), ("東京フラッシュ", 218)] },
    Artista { nombre: "King Gnu", album: "CEREMONY", canciones: &[("白日", 275), ("一途", 186), ("SPECIALZ", 236)] },
    Artista { nombre: "Aimer", album: "", canciones: &[("残響散歌", 185), ("カタオモイ", 280)] },
    Artista { nombre: "Vetusta Morla", album: "La deriva", canciones: &[("La deriva", 255), ("Copenhague", 260), ("Maldita dulzura", 247), ("Los días raros", 230), ("Consejo de sabios", 282)] },
    Artista { nombre: "Rosalía", album: "MOTOMAMI", canciones: &[("Saoko", 137), ("Despechá", 157), ("Malamente", 150)] },
];

/// Generador pseudoaleatorio determinista (xorshift64*).
struct Azar(u64);

impl Azar {
    fn siguiente(&mut self) -> u64 {
        self.0 ^= self.0 >> 12;
        self.0 ^= self.0 << 25;
        self.0 ^= self.0 >> 27;
        self.0.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }

    /// Real en [0, 1).
    fn real(&mut self) -> f64 {
        (self.siguiente() >> 11) as f64 / (1u64 << 53) as f64
    }

    fn entre(&mut self, desde: i64, hasta: i64) -> i64 {
        desde + (self.siguiente() % (hasta - desde + 1).max(1) as u64) as i64
    }
}

/// Desfase de Madrid (horario de verano del último domingo de marzo al de octubre).
fn desfase_madrid(fecha: Fecha) -> i32 {
    let ultimo_domingo = |mes: u32| {
        let fin = Fecha::new(fecha.anio, mes, 31);
        fin.sumar_dias(-(((fin.dia_semana() + 1) % 7) as i64))
    };
    if fecha >= ultimo_domingo(3) && fecha < ultimo_domingo(10) { 120 } else { 60 }
}

/// Peso de cada artista en una fecha (gustos que cambian a lo largo del año).
fn pesos(fecha: Fecha) -> Vec<f64> {
    let mes = (fecha.anio - 2025) * 12 + fecha.mes as i32; // 11 = nov 2025, 23 = nov 2026
    CATALOGO
        .iter()
        .map(|a| match a.nombre {
            "YOASOBI" => if mes == 15 { 6.0 } else { 3.0 },
            "Kenshi Yonezu" => if mes >= 22 { 5.0 } else { 3.0 },
            // Eve desaparece de marzo a septiembre y vuelve en octubre.
            "Eve" => if (15..=21).contains(&mes) { 0.0 } else if mes >= 22 { 3.5 } else { 2.0 },
            // Descubrimiento de junio de 2026.
            "Vetusta Morla" => if fecha < Fecha::new(2026, 6, 5) { 0.0 } else if mes <= 20 { 4.5 } else { 2.0 },
            "Ado" | "Vaundy" => 2.0,
            _ => 1.0,
        })
        .collect()
}

fn elegir(azar: &mut Azar, fecha: Fecha) -> (&'static Artista, &'static str, u32) {
    // Marzo: obsesión con «アイドル»; noviembre: con «KICK BACK».
    if fecha.anio == 2026 && fecha.mes == 3 && azar.real() < 0.3 {
        return (&CATALOGO[0], "アイドル", 213);
    }
    if fecha.anio == 2026 && fecha.mes == 11 && azar.real() < 0.22 {
        return (&CATALOGO[1], "KICK BACK", 193);
    }
    let pesos = pesos(fecha);
    let total: f64 = pesos.iter().sum();
    let mut punto = azar.real() * total;
    let mut artista = &CATALOGO[0];
    for (a, peso) in CATALOGO.iter().zip(&pesos) {
        if punto < *peso {
            artista = a;
            break;
        }
        punto -= peso;
    }
    let (titulo, duracion) = artista.canciones[(azar.siguiente() % artista.canciones.len() as u64) as usize];
    (artista, titulo, duracion)
}

/// Una sesión: `n` canciones seguidas desde `inicio`.
#[allow(clippy::too_many_arguments)]
fn sesion(azar: &mut Azar, lote: &mut Vec<Escucha>, fecha: Fecha, inicio: i64, n: usize, movil: bool, n_uid: &mut u64) {
    let desfase = desfase_madrid(fecha);
    let contextos = ["album", "playlist", "radio", "lista", "radio"];
    let contexto = contextos[(azar.siguiente() % contextos.len() as u64) as usize];
    let mut t = inicio;
    for _ in 0..n {
        let (artista, titulo, duracion) = elegir(azar, fecha);
        *n_uid += 1;
        let probabilidad_salto = if contexto == "radio" { 0.22 } else { 0.07 };
        let saltada = !movil && azar.real() < probabilidad_salto;
        let segundos = if saltada { azar.entre(8, 70) as u32 } else { duracion - azar.entre(0, 4) as u32 };
        let fuente = if !movil {
            fusion::L
        } else if fecha >= Fecha::new(2026, 6, 1) {
            fusion::F
        } else {
            fusion::Y
        };
        let mut e = Escucha::exacta(fuente, format!("demo:{n_uid}"), t, desfase);
        e.titulo = titulo.to_owned();
        e.artista = artista.nombre.to_owned();
        e.album = artista.album.to_owned();
        e.duracion = duracion as f64;
        e.dispositivo = if movil { "movil".to_owned() } else { "mac".to_owned() };
        if fuente == fusion::L {
            e.segundos = segundos;
            e.saltada = saltada;
            e.completada = !saltada;
            e.contexto = contexto.to_owned();
        } else {
            e.completada = true;
        }
        if fuente == fusion::Y {
            // YouTube Music: hora estimada entre dos consultas.
            e.inicio_min = t - azar.entre(600, 3600);
            e.inicio_max = t + azar.entre(600, 3600);
            e.precision = Precision::Intervalo;
        }
        e.marcar_origen();
        // Lo que suena en el Mac también lo ve YouTube Music (se une a la escucha local).
        if fuente == fusion::L && azar.real() < 0.3 {
            *n_uid += 1;
            let mut y = e.clone();
            y.uid = format!("demo:{n_uid}");
            y.fuentes = fusion::Y;
            y.inicio_min = t - 1800;
            y.inicio_max = t + 1800;
            y.precision = Precision::Intervalo;
            y.segundos = 0;
            y.contexto.clear();
            y.dispositivo = "movil".to_owned();
            y.marcar_origen();
            lote.push(y);
        }
        lote.push(e);
        t += segundos as i64 + azar.entre(1, 6);
    }
}

/// Rellena `almacen` con la historia de demostración. Devuelve cuántas crudas se generaron.
pub fn generar(almacen: &mut Almacen) -> Result<usize, String> {
    let mut total = 0;
    for lote in lotes() {
        total += lote.len();
        almacen.importar(lote)?;
    }
    almacen.guardar_nota("2026-04", "Mes de exámenes")?;
    almacen.guardar_nota("2026-08", "Viaje a Tokio")?;
    almacen.guardar_nota("2026-03-14", "Maratón de sábado")?;
    Ok(total)
}

/// Prueba de carga (`--probe historia carga`): la demostración repetida `veces` hacia atrás,
/// un año más vieja cada vez (unas 6 400 crudas por vuelta).
pub fn generar_carga(almacen: &mut Almacen, veces: i64) -> Result<usize, String> {
    let mut total = 0;
    for vuelta in 1..=veces {
        for lote in lotes() {
            let lote: Vec<Escucha> = lote
                .into_iter()
                .map(|mut e| {
                    let atras = vuelta * 365 * 86_400;
                    e.uid = format!("{vuelta}:{}", e.uid);
                    e.inicio -= atras;
                    e.inicio_min -= atras;
                    e.inicio_max -= atras;
                    e
                })
                .collect();
            total += lote.len();
            almacen.importar(lote)?;
        }
    }
    Ok(total)
}

/// Las crudas de la demostración, en un lote por mes.
fn lotes() -> Vec<Vec<Escucha>> {
    let mut azar = Azar(0x9E37_79B9_7F4A_7C15);
    let mut lotes = Vec::new();
    let mut n_uid = 0;
    let mut fecha = DESDE;
    let mut lote = Vec::new();
    while fecha <= HOY {
        let desfase = desfase_madrid(fecha);
        let a_las = |hora: u32, minuto: u32| tiempo::ts_de_local(fecha, hora, minuto, desfase);
        let laborable = fecha.dia_semana() < 5;
        let hueco = fecha >= Fecha::new(2026, 2, 10) && fecha <= Fecha::new(2026, 2, 20);
        let maraton = fecha == Fecha::new(2026, 3, 14);
        if maraton {
            sesion(&mut azar, &mut lote, fecha, a_las(11, 0), 95, false, &mut n_uid);
        } else if !hueco && azar.real() < if laborable { 0.9 } else { 0.8 } {
            if laborable && azar.real() < 0.7 {
                let inicio = a_las(7, 50) + azar.entre(-1800, 2400);
                let n = azar.entre(4, 9) as usize;
                sesion(&mut azar, &mut lote, fecha, inicio, n, true, &mut n_uid);
            }
            if azar.real() < 0.75 {
                let inicio = a_las(20, 30) + azar.entre(-3600, 5400);
                let n = azar.entre(6, 22) as usize;
                sesion(&mut azar, &mut lote, fecha, inicio, n, false, &mut n_uid);
            }
            if !laborable && azar.real() < 0.5 {
                let inicio = a_las(17, 0) + azar.entre(-3600, 3600);
                let n = azar.entre(5, 15) as usize;
                sesion(&mut azar, &mut lote, fecha, inicio, n, false, &mut n_uid);
            }
            // Alguna madrugada.
            if azar.real() < 0.05 {
                let inicio = a_las(1, 10) + azar.entre(0, 3600);
                sesion(&mut azar, &mut lote, fecha, inicio, 3, false, &mut n_uid);
            }
        }
        // Un lote por mes.
        let siguiente = fecha.sumar_dias(1);
        if siguiente.mes != fecha.mes || siguiente > HOY {
            lotes.push(std::mem::take(&mut lote));
        }
        fecha = siguiente;
    }
    lotes
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::historia::{almacen::tests::Temporal, analitica};

    #[test]
    fn demo_rica_y_determinista() {
        let dir = Temporal::new("demo");
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        let crudas = generar(&mut almacen).unwrap();
        assert!(crudas > 4000, "{crudas}");
        let total = almacen.total_escuchas();
        // Una parte de lo del Mac también la vio YouTube Music y se unió.
        let unidas: i64 = almacen.conn.query_row("SELECT COUNT(*) FROM escuchas WHERE fuentes = 3", [], |f| f.get(0)).unwrap();
        assert!(unidas > 500 && (total as usize) < crudas, "{unidas} {total}");
        let marzo = analitica::resumen_mes(&almacen.conn, "2026-03", HOY).unwrap();
        assert_eq!(marzo["obsesion"]["title"], "アイドル");
        let junio = analitica::resumen_mes(&almacen.conn, "2026-06", HOY).unwrap();
        assert_eq!(junio["descubrimiento"]["artist"], "Vetusta Morla");
        let octubre = analitica::resumen_mes(&almacen.conn, "2026-10", HOY).unwrap();
        assert_eq!(octubre["regreso"]["artist"], "Eve");
        let febrero = analitica::linea(&almacen.conn, "mes", "2026-02-01", "", HOY).unwrap();
        assert!(febrero["huecos"].as_array().unwrap().iter().any(|h| h["desde"] == "2026-02-10"));
        let hitos = analitica::hitos(&almacen.conn, HOY).unwrap();
        assert_eq!(hitos["talDiaComoHoy"][0]["fecha"], "2025-12-04");
        // Determinista: otra carpeta da lo mismo.
        let dir2 = Temporal::new("demo2");
        let mut otro = Almacen::abrir(&dir2.0).unwrap();
        generar(&mut otro).unwrap();
        assert_eq!(otro.total_escuchas(), total);
    }
}
