use eframe::egui::{self, FontData, FontDefinitions, FontFamily};
use fontdb::{Database, Family, Query, Style, Weight};
use mcnotepad_core::FontStyle;
use std::collections::BTreeSet;
use std::fs;
use std::path::Path;
use std::sync::Arc;

pub const EDITOR_FONT_FAMILY: &str = "mcnotepad_editor";
pub const EDITOR_BOLD_FONT_FAMILY: &str = "mcnotepad_editor_bold";
pub const EDITOR_ITALIC_FONT_FAMILY: &str = "mcnotepad_editor_italic";

/// macOS ships static OTF SF Mono inside Terminal.app — dramatically crisper in GPU atlases
/// than the uninstanced variable font `/System/Library/Fonts/SFNSMono.ttf`.
const TERMINAL_FONTS: &str = "/System/Applications/Utilities/Terminal.app/Contents/Resources/Fonts";

pub struct FontManager {
    db: Database,
    available_families: Vec<String>,
    loaded_key: Option<(String, FontStyle)>,
}

impl FontManager {
    pub fn new() -> Self {
        let mut db = Database::new();
        db.load_system_fonts();

        let mut available_families = Vec::new();
        let apple_curated = [
            ("SF Mono", format!("{}/SF-Mono-Regular.otf", TERMINAL_FONTS)),
            ("SF Pro", "/Library/Fonts/SF-Pro-Text-Regular.otf".to_owned()),
            ("Menlo", "/System/Library/Fonts/Menlo.ttc".to_owned()),
            ("New York", "/System/Library/Fonts/NewYork.ttf".to_owned()),
        ];
        for (name, path) in apple_curated {
            if Path::new(&path).exists() {
                available_families.push(name.to_owned());
            }
        }
        if !available_families.iter().any(|f| f == "SF Pro")
            && Path::new("/System/Library/Fonts/SFNS.ttf").exists()
        {
            available_families.insert(0, "SF Pro".to_owned());
        }

        let preferred = [
            "Monaco",
            "Consolas",
            "JetBrains Mono",
            "Fira Code",
            "Cascadia Mono",
            "Helvetica Neue",
            "Courier New",
            "Georgia",
            "Arial",
        ];

        let mut all_names = BTreeSet::new();
        for face in db.faces() {
            for (name, _) in &face.families {
                if !name.starts_with('.') {
                    all_names.insert(name.clone());
                }
            }
        }

        for pref in preferred {
            if all_names.remove(pref) && !available_families.iter().any(|n| n == pref) {
                available_families.push(pref.to_owned());
            }
        }
        for name in all_names {
            if !available_families.iter().any(|n| n == &name) {
                available_families.push(name);
            }
        }

        if available_families.is_empty() {
            available_families.push("SF Mono".to_owned());
        }

        Self {
            db,
            available_families,
            loaded_key: None,
        }
    }

    pub fn available_families(&self) -> &[String] {
        &self.available_families
    }

    pub fn editor_font_family() -> FontFamily {
        FontFamily::Name(Arc::from(EDITOR_FONT_FAMILY))
    }

    pub fn editor_bold_font_family() -> FontFamily {
        FontFamily::Name(Arc::from(EDITOR_BOLD_FONT_FAMILY))
    }

    pub fn editor_italic_font_family() -> FontFamily {
        FontFamily::Name(Arc::from(EDITOR_ITALIC_FONT_FAMILY))
    }

    /// Loads static Apple SF Pro Text for UI chrome and static SF Mono / user-selected font
    /// (+ true static Bold & Italic faces) for razor-sharp Retina rendering.
    pub fn sync_editor_font(
        &mut self,
        ctx: &egui::Context,
        family_name: &str,
        style: FontStyle,
    ) {
        let key = (family_name.to_owned(), style);
        if self.loaded_key.as_ref() == Some(&key) {
            return;
        }
        self.loaded_key = Some(key);

        let mut defs = FontDefinitions::default();

        // 1. Static SF Pro Text Regular for razor-sharp native macOS UI chrome (zero variable-font thinning!)
        let ui_font = read_user_or_system_font("SF-Pro-Text-Regular.otf")
            .or_else(|| self.query_fontdb("Helvetica Neue", FontStyle::Regular))
            .or_else(|| read_file_font("/System/Library/Fonts/SFNS.ttf", 0));

        if let Some((ui_bytes, ui_index)) = ui_font {
            let mut data = FontData::from_owned(ui_bytes);
            data.index = ui_index;
            defs.font_data
                .insert("apple_sf_pro_ui".to_owned(), Arc::new(data));
            defs.families
                .entry(FontFamily::Proportional)
                .or_default()
                .insert(0, "apple_sf_pro_ui".to_owned());
        }

        // Vietnamese/Unicode fallback right after primary UI font
        if let Some((uni_bytes, uni_index)) = read_file_font("/System/Library/Fonts/SFNS.ttf", 0) {
            let mut data = FontData::from_owned(uni_bytes);
            data.index = uni_index;
            defs.font_data
                .insert("apple_unicode_fallback".to_owned(), Arc::new(data));
            defs.families
                .entry(FontFamily::Proportional)
                .or_default()
                .insert(1, "apple_unicode_fallback".to_owned());
        }

        // 2. Editor primary static font
        let mut editor_chain = Vec::new();
        if let Some((bytes, index)) = self.load_font_bytes(family_name, style) {
            let mut data = FontData::from_owned(bytes);
            data.index = index;
            defs.font_data
                .insert("editor_primary".to_owned(), Arc::new(data));
            editor_chain.push("editor_primary".to_owned());
        }
        if defs.font_data.contains_key("apple_unicode_fallback") {
            editor_chain.push("apple_unicode_fallback".to_owned());
        }
        if let Some(mono_defaults) = defs.families.get(&FontFamily::Monospace).cloned() {
            for name in mono_defaults {
                if !editor_chain.contains(&name) {
                    editor_chain.push(name);
                }
            }
        }
        defs.families
            .insert(Self::editor_font_family(), editor_chain.clone());

        // 3. True static Bold variant for `**bold**` and `# Headings`
        let mut bold_chain = Vec::new();
        if let Some((b_bytes, b_idx)) = self
            .load_font_bytes(family_name, FontStyle::Bold)
            .or_else(|| read_file_font(&format!("{}/SF-Mono-Bold.otf", TERMINAL_FONTS), 0))
            .or_else(|| self.query_fontdb("Menlo", FontStyle::Bold))
        {
            let mut data = FontData::from_owned(b_bytes);
            data.index = b_idx;
            defs.font_data
                .insert("editor_bold".to_owned(), Arc::new(data));
            bold_chain.push("editor_bold".to_owned());
        }
        bold_chain.extend(editor_chain.clone());
        defs.families
            .insert(Self::editor_bold_font_family(), bold_chain);

        // 4. True static Italic variant for `*italic*`
        let mut italic_chain = Vec::new();
        if let Some((i_bytes, i_idx)) = self
            .load_font_bytes(family_name, FontStyle::Italic)
            .or_else(|| {
                read_file_font(&format!("{}/SF-Mono-RegularItalic.otf", TERMINAL_FONTS), 0)
            })
            .or_else(|| self.query_fontdb("Menlo", FontStyle::Italic))
        {
            let mut data = FontData::from_owned(i_bytes);
            data.index = i_idx;
            defs.font_data
                .insert("editor_italic".to_owned(), Arc::new(data));
            italic_chain.push("editor_italic".to_owned());
        }
        italic_chain.extend(editor_chain);
        defs.families
            .insert(Self::editor_italic_font_family(), italic_chain);

        ctx.set_fonts(defs);
    }

    fn load_font_bytes(&self, family_name: &str, style: FontStyle) -> Option<(Vec<u8>, u32)> {
        match (family_name, style) {
            ("SF Mono", FontStyle::Regular) => {
                read_file_font(&format!("{}/SF-Mono-Regular.otf", TERMINAL_FONTS), 0)
                    .or_else(|| read_user_or_system_font("SF-Mono-Regular.otf"))
                    .or_else(|| self.query_fontdb("Menlo", FontStyle::Regular))
            }
            ("SF Mono", FontStyle::Bold) => {
                read_file_font(&format!("{}/SF-Mono-Bold.otf", TERMINAL_FONTS), 0)
                    .or_else(|| read_user_or_system_font("SF-Mono-Bold.otf"))
                    .or_else(|| self.query_fontdb("Menlo", FontStyle::Bold))
            }
            ("SF Mono", FontStyle::Italic) => {
                read_file_font(&format!("{}/SF-Mono-RegularItalic.otf", TERMINAL_FONTS), 0)
                    .or_else(|| read_user_or_system_font("SF-Mono-RegularItalic.otf"))
                    .or_else(|| self.query_fontdb("Menlo", FontStyle::Italic))
            }
            ("SF Mono", FontStyle::BoldItalic) => {
                read_file_font(&format!("{}/SF-Mono-BoldItalic.otf", TERMINAL_FONTS), 0)
                    .or_else(|| read_user_or_system_font("SF-Mono-BoldItalic.otf"))
                    .or_else(|| self.query_fontdb("Menlo", FontStyle::BoldItalic))
            }
            ("SF Pro" | "SF Pro Text", FontStyle::Regular) => {
                read_user_or_system_font("SF-Pro-Text-Regular.otf")
                    .or_else(|| self.query_fontdb("Helvetica Neue", FontStyle::Regular))
            }
            ("SF Pro" | "SF Pro Text", FontStyle::Bold) => {
                read_user_or_system_font("SF-Pro-Text-Semibold.otf")
                    .or_else(|| read_user_or_system_font("SF-Pro-Text-Bold.otf"))
                    .or_else(|| self.query_fontdb("Helvetica Neue", FontStyle::Bold))
            }
            ("SF Pro" | "SF Pro Text", FontStyle::Italic) => {
                read_user_or_system_font("SF-Pro-Text-RegularItalic.otf")
                    .or_else(|| self.query_fontdb("Helvetica Neue", FontStyle::Italic))
            }
            ("SF Pro" | "SF Pro Text", FontStyle::BoldItalic) => {
                read_user_or_system_font("SF-Pro-Text-BoldItalic.otf")
                    .or_else(|| self.query_fontdb("Helvetica Neue", FontStyle::BoldItalic))
            }
            ("New York", FontStyle::Italic | FontStyle::BoldItalic) => {
                read_file_font("/System/Library/Fonts/NewYorkItalic.ttf", 0)
            }
            ("New York", _) => read_file_font("/System/Library/Fonts/NewYork.ttf", 0),
            _ => self.query_fontdb(family_name, style),
        }
        .or_else(|| read_file_font(&format!("{}/SF-Mono-Regular.otf", TERMINAL_FONTS), 0))
    }

    fn query_fontdb(&self, family_name: &str, style: FontStyle) -> Option<(Vec<u8>, u32)> {
        let (weight, slant) = match style {
            FontStyle::Regular => (Weight::NORMAL, Style::Normal),
            FontStyle::Bold => (Weight::BOLD, Style::Normal),
            FontStyle::Italic => (Weight::NORMAL, Style::Italic),
            FontStyle::BoldItalic => (Weight::BOLD, Style::Italic),
        };

        let families = [Family::Name(family_name)];
        let id = self
            .db
            .query(&Query {
                families: &families,
                weight,
                stretch: fontdb::Stretch::Normal,
                style: slant,
            })
            .or_else(|| {
                self.db.query(&Query {
                    families: &families,
                    weight: Weight::NORMAL,
                    stretch: fontdb::Stretch::Normal,
                    style: Style::Normal,
                })
            })?;

        let face = self.db.face(id)?;
        match &face.source {
            fontdb::Source::File(path) => {
                let bytes = fs::read(path).ok()?;
                Some((bytes, face.index))
            }
            fontdb::Source::Binary(data) => Some((data.as_ref().as_ref().to_vec(), face.index)),
            fontdb::Source::SharedFile(path, _) => {
                let bytes = fs::read(path).ok()?;
                Some((bytes, face.index))
            }
        }
    }
}

fn read_user_or_system_font(filename: &str) -> Option<(Vec<u8>, u32)> {
    if let Some(home) = std::env::var_os("HOME") {
        let user_path = Path::new(&home).join("Library/Fonts").join(filename);
        if let Ok(bytes) = fs::read(user_path) {
            return Some((bytes, 0));
        }
    }
    let sys_path = Path::new("/Library/Fonts").join(filename);
    if let Ok(bytes) = fs::read(sys_path) {
        return Some((bytes, 0));
    }
    None
}

fn read_file_font(path: &str, index: u32) -> Option<(Vec<u8>, u32)> {
    let bytes = fs::read(path).ok()?;
    Some((bytes, index))
}
