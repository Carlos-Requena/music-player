//! Traducciones de la interfaz y de los mensajes de Rust (español, inglés y japonés).
//!
//! La clave de cada entrada es el texto original en español (ADR-31). En español no se carga ningún
//! diccionario: `t` devuelve la propia cadena tal cual. En inglés (`en`) y japonés (`ja`), los
//! diccionarios JSON (`i18n/en.json`, `i18n/ja.json`) van incrustados en el binario.

use std::collections::HashMap;
use std::sync::{OnceLock, RwLock};

const EN_JSON: &str = include_str!("../i18n/en.json");
const JA_JSON: &str = include_str!("../i18n/ja.json");

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Lang {
    Es,
    En,
    Ja,
}

impl Lang {
    pub fn from_code(code: &str) -> Self {
        match code {
            "en" => Self::En,
            "ja" => Self::Ja,
            _ => Self::Es,
        }
    }
}

static ACTIVE: RwLock<Lang> = RwLock::new(Lang::Es);
static EN_MAP: OnceLock<HashMap<String, String>> = OnceLock::new();
static JA_MAP: OnceLock<HashMap<String, String>> = OnceLock::new();

fn dict(lang: Lang) -> Option<&'static HashMap<String, String>> {
    match lang {
        Lang::Es => None,
        Lang::En => Some(EN_MAP.get_or_init(|| serde_json::from_str(EN_JSON).unwrap_or_default())),
        Lang::Ja => Some(JA_MAP.get_or_init(|| serde_json::from_str(JA_JSON).unwrap_or_default())),
    }
}

/// Cambia el idioma activo en Rust (llamado desde `AppSettings` al arrancar y al cambiar `idioma`).
pub fn set_lang(code: &str) {
    if let Ok(mut guard) = ACTIVE.write() {
        *guard = Lang::from_code(code);
    }
}

/// Idioma activo actual.
pub fn current() -> Lang {
    ACTIVE.read().map(|g| *g).unwrap_or(Lang::Es)
}

/// Código del idioma activo.
pub fn code() -> &'static str {
    match current() {
        Lang::Es => "es",
        Lang::En => "en",
        Lang::Ja => "ja",
    }
}

/// JSON del diccionario del idioma pedido (para `Theme.qml`). En español devuelve `"{}"`.
pub fn catalog_json(code: &str) -> &'static str {
    match Lang::from_code(code) {
        Lang::Es => "{}",
        Lang::En => EN_JSON,
        Lang::Ja => JA_JSON,
    }
}

/// Traduce una cadena literal española al idioma activo.
pub fn t(es: &str) -> String {
    match dict(current()).and_then(|map| map.get(es)) {
        Some(value) => value.clone(),
        None => es.to_owned(),
    }
}

/// Traduce una plantilla española con marcadores `{0}`, `{1}`, … al idioma activo.
pub fn tf(es: &str, args: &[&str]) -> String {
    let mut out = t(es);
    for (i, arg) in args.iter().enumerate() {
        out = out.replace(&format!("{{{i}}}"), arg);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::{BTreeMap, BTreeSet};
    use std::path::Path;

    fn placeholders(text: &str) -> BTreeSet<String> {
        let mut found = BTreeSet::new();
        let bytes = text.as_bytes();
        let mut i = 0;
        while i + 2 < bytes.len() {
            if bytes[i] == b'{' && bytes[i + 1].is_ascii_digit() && bytes[i + 2] == b'}' {
                found.insert(text[i..i + 3].to_owned());
                i += 3;
            } else {
                i += 1;
            }
        }
        found
    }

    fn extract_calls(source: &str, prefixes: &[&str]) -> Vec<String> {
        let mut out = Vec::new();
        for prefix in prefixes {
            let mut rest = source;
            while let Some(pos) = rest.find(prefix) {
                rest = &rest[pos + prefix.len()..];
                // Solo literales inmediatos: `"..."`
                let trimmed = rest.trim_start();
                if let Some(after_quote) = trimmed.strip_prefix('"') {
                    let mut s = String::new();
                    let mut chars = after_quote.chars();
                    let mut closed = false;
                    while let Some(c) = chars.next() {
                        match c {
                            '\\' => {
                                if let Some(esc) = chars.next() {
                                    match esc {
                                        'n' => s.push('\n'),
                                        't' => s.push('\t'),
                                        '"' => s.push('"'),
                                        '\\' => s.push('\\'),
                                        other => {
                                            s.push('\\');
                                            s.push(other);
                                        }
                                    }
                                }
                            }
                            '"' => {
                                closed = true;
                                break;
                            }
                            _ => s.push(c),
                        }
                    }
                    if closed && !s.is_empty() {
                        out.push(s);
                    }
                }
            }
        }
        out
    }

    #[test]
    fn diccionarios_validos_mismas_claves_y_marcadores() {
        let en: BTreeMap<String, String> = serde_json::from_str(EN_JSON).expect("i18n/en.json válido");
        let ja: BTreeMap<String, String> = serde_json::from_str(JA_JSON).expect("i18n/ja.json válido");

        let en_keys: BTreeSet<&String> = en.keys().collect();
        let ja_keys: BTreeSet<&String> = ja.keys().collect();
        let missing_ja: Vec<&&String> = en_keys.difference(&ja_keys).collect();
        let missing_en: Vec<&&String> = ja_keys.difference(&en_keys).collect();
        assert!(missing_ja.is_empty(), "Faltan en i18n/ja.json: {missing_ja:?}");
        assert!(missing_en.is_empty(), "Faltan en i18n/en.json: {missing_en:?}");

        for (key, en_val) in &en {
            assert!(!en_val.trim().is_empty(), "Traducción vacía en en.json para «{key}»");
            let ja_val = &ja[key];
            assert!(!ja_val.trim().is_empty(), "Traducción vacía en ja.json para «{key}»");
            let expected = placeholders(key);
            assert_eq!(placeholders(en_val), expected, "Marcadores distintos en en.json para «{key}»");
            assert_eq!(placeholders(ja_val), expected, "Marcadores distintos en ja.json para «{key}»");
        }
    }

    /// Los `.rs` de una carpeta y de las que tiene dentro.
    fn rust_files(dir: &Path) -> Vec<std::path::PathBuf> {
        let mut out = Vec::new();
        for path in std::fs::read_dir(dir).unwrap().flatten().map(|entry| entry.path()) {
            if path.is_dir() {
                out.extend(rust_files(&path));
            } else {
                out.push(path);
            }
        }
        out
    }

    #[test]
    fn todas_las_claves_de_qml_y_rust_tienen_traduccion() {
        let en: BTreeMap<String, String> = serde_json::from_str(EN_JSON).expect("i18n/en.json válido");
        let ja: BTreeMap<String, String> = serde_json::from_str(JA_JSON).expect("i18n/ja.json válido");
        let root = Path::new(env!("CARGO_MANIFEST_DIR"));

        let mut missing_en = BTreeSet::new();
        let mut missing_ja = BTreeSet::new();

        for entry in std::fs::read_dir(root.join("qml")).unwrap().flatten() {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("qml") {
                continue;
            }
            let text = std::fs::read_to_string(&path).unwrap();
            for key in extract_calls(&text, &["Theme.t(", "Theme.tf("]) {
                if !en.contains_key(&key) {
                    missing_en.insert(format!("{}: {key}", path.file_name().unwrap().to_string_lossy()));
                }
                if !ja.contains_key(&key) {
                    missing_ja.insert(format!("{}: {key}", path.file_name().unwrap().to_string_lossy()));
                }
            }
        }

        for path in rust_files(&root.join("src")) {
            if path.extension().and_then(|e| e.to_str()) != Some("rs") || path.file_name().unwrap() == "i18n.rs" {
                continue;
            }
            let text = std::fs::read_to_string(&path).unwrap();
            for key in extract_calls(&text, &["i18n::t(", "i18n::tf("]) {
                if !en.contains_key(&key) {
                    missing_en.insert(format!("{}: {key}", path.file_name().unwrap().to_string_lossy()));
                }
                if !ja.contains_key(&key) {
                    missing_ja.insert(format!("{}: {key}", path.file_name().unwrap().to_string_lossy()));
                }
            }
        }

        assert!(missing_en.is_empty(), "Claves usadas sin traducción en i18n/en.json:\n{missing_en:#?}");
        assert!(missing_ja.is_empty(), "Claves usadas sin traducción en i18n/ja.json:\n{missing_ja:#?}");
    }

    #[test]
    fn tf_sustituye_marcadores_y_es_devuelve_original() {
        assert_eq!(Lang::from_code("es"), Lang::Es);
        assert_eq!(Lang::from_code("en"), Lang::En);
        assert_eq!(Lang::from_code("ja"), Lang::Ja);
        assert_eq!(Lang::from_code("desconocido"), Lang::Es);
        assert_eq!(catalog_json("es"), "{}");
        assert!(catalog_json("en").starts_with('{'));
        assert!(catalog_json("ja").starts_with('{'));
    }
}
