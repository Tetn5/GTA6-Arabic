use std::path::{Path, PathBuf};

#[derive(Debug, Clone)]
pub struct ModConfig {
    pub enabled: bool,
    /// Target locale prefix (default: `"fr"` for full mod, `"en"` for subtitles-only mod).
    /// Use `"all"` to activate regardless of game language.
    pub target_language: String,
    /// When `true`, translates ONLY spoken dialogue / story / NPC subtitles (leaving
    /// all UI, menus, HUD, map, phone, and widgets in the game's original language).
    pub subtitles_only: bool,
    /// Font preset (`tajawal_comfort`, `cairo_comfort`, `ibm_plex`, `thmanyah_sans`,
    /// `thmanyah_serif`, `tahoma`) or explicit path to a `.bin` LAF1 font pack.
    pub font: String,
    pub pack_path: PathBuf,
    pub font_path: PathBuf,
}

impl ModConfig {
    pub fn load(mod_dir: &Path, dll_stem: &str) -> Self {
        let default_subs_only = dll_stem.to_ascii_lowercase().contains("subs");
        let ini_path = mod_dir.join(format!("{dll_stem}.ini"));
        let raw = std::fs::read_to_string(&ini_path).unwrap_or_default();
        Self::parse(&raw, mod_dir, default_subs_only)
    }

    pub fn parse(raw: &str, mod_dir: &Path, default_subs_only: bool) -> Self {
        let mut enabled = true;
        let mut subtitles_only = default_subs_only;
        let mut target_language = if default_subs_only {
            "all".to_owned()
        } else {
            "fr".to_owned()
        };
        let mut font = "tajawal_comfort".to_owned();
        let mut custom_pack: Option<String> = None;
        let mut custom_font_path: Option<String> = None;

        for line in raw.lines() {
            let line = line.trim();
            if line.is_empty()
                || line.starts_with('#')
                || line.starts_with(';')
                || line.starts_with('[')
            {
                continue;
            }
            let Some((k, v)) = line.split_once('=') else {
                continue;
            };
            let key = k.trim().to_ascii_lowercase();
            let val = v
                .split(['#', ';'])
                .next()
                .unwrap_or("")
                .trim()
                .trim_matches('"')
                .to_owned();
            if val.is_empty() {
                continue;
            }
            match key.as_str() {
                "enabled" => {
                    enabled = !matches!(
                        val.to_ascii_lowercase().as_str(),
                        "0" | "false" | "off" | "no"
                    );
                }
                "subtitles_only" => {
                    subtitles_only = matches!(
                        val.to_ascii_lowercase().as_str(),
                        "1" | "true" | "on" | "yes"
                    );
                }
                "target_language" | "language" => {
                    target_language = val;
                }
                "font" => {
                    font = val;
                }
                "pack_path" => {
                    custom_pack = Some(val);
                }
                "font_path" => {
                    custom_font_path = Some(val);
                }
                _ => {}
            }
        }

        if let Ok(env_font) = std::env::var("VODKA_ARABIC_FONT")
            && !env_font.trim().is_empty()
        {
            font = env_font.trim().to_owned();
        }
        if let Ok(env_lang) = std::env::var("VODKA_ARABIC_TARGET_LANG")
            && !env_lang.trim().is_empty()
        {
            target_language = env_lang.trim().to_owned();
        }

        let data_dir = mod_dir.join("arabic_data");
        let pack_path = match custom_pack {
            Some(p) => resolve_path(mod_dir, &p),
            None => {
                if subtitles_only {
                    data_dir.join("ar_subtitles_only.bin")
                } else {
                    data_dir.join("ar_strings_packed.bin")
                }
            }
        };

        let font_path = match custom_font_path {
            Some(p) => resolve_path(mod_dir, &p),
            None => resolve_font_preset(&data_dir, &font),
        };

        Self {
            enabled,
            target_language,
            subtitles_only,
            font,
            pack_path,
            font_path,
        }
    }
}

fn resolve_path(base: &Path, raw: &str) -> PathBuf {
    let p = PathBuf::from(raw);
    if p.is_absolute() { p } else { base.join(p) }
}

fn resolve_font_preset(data_dir: &Path, font: &str) -> PathBuf {
    let fonts_dir = data_dir.join("fonts");
    let lower = font.trim().to_ascii_lowercase();
    let filename = match lower.as_str() {
        "tajawal_comfort" | "tajawal" | "1" | "default" | "comfort" => "ar_font_tajawal_comfort.bin",
        "cairo_comfort" | "cairo" | "2" => "ar_font_cairo_comfort.bin",
        "ibm_plex" | "ibm" | "3" => "ar_font_ibm_plex.bin",
        "thmanyah_sans" | "sans" | "4" => "ar_font_thmanyah_sans.bin",
        "thmanyah_serif" | "serif" | "5" => "ar_font_thmanyah_serif.bin",
        "tahoma" | "6" => "ar_font_tahoma.bin",
        _ => {
            let p = PathBuf::from(font);
            return if p.is_absolute() { p } else { data_dir.join(p) };
        }
    };
    fonts_dir.join(filename)
}

/// Returns `true` when `active_locale` (e.g. `"fr-FR"`, `"en-US"`)
/// matches `target` (e.g. `"fr"`, `"en"`, `"all"`).
pub fn matches_target_language(active_locale: &str, target: &str) -> bool {
    let tgt = target.trim().to_ascii_lowercase().replace('_', "-");
    if tgt.is_empty() || tgt == "all" || tgt == "*" {
        return true;
    }
    let loc = active_locale.trim().to_ascii_lowercase().replace('_', "-");
    if loc.is_empty() {
        return false;
    }
    let normalized = match tgt.as_str() {
        "french" => "fr",
        "english" => "en",
        other => other,
    };
    loc == normalized || loc.starts_with(&format!("{normalized}-"))
}
