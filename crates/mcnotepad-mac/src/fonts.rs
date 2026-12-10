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

pub struct FontManager {
    db: Database,
    available_families: Vec<String>,
    loaded_key: Option<(String, FontStyle)>,
}

impl FontManager {
    pub fn new() -> Self {
        let mut db = Database::new();
        db.load_system_fonts();

        // Curated crisp macOS + Windows Notepad fonts at the top, followed by all installed families.
        let mut available_families = Vec::new();
        let apple_curated = [
            ("SF Mono", "/System/Library/Fonts/SFNSMono.ttf"),
            ("SF Pro", "/System/Library/Fonts/SFNS.ttf"),
            ("SF Rounded", "/System/Library/Fonts/SFNSRounded.ttf"),
            ("New York", "/System/Library/Fonts/NewYork.ttf"),
        ];
        for (name, path) in apple_curated {
            if Path::new(path).exists() {
                available_families.push(name.to_owned());
            }
        }

        let preferred = [
            "Menlo",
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

    /// Loads real macOS SF Pro for UI chrome and the user's selected font (+ Bold/Italic) for the editor.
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

        // 1. Real Apple SF Pro for razor-sharp native macOS UI chrome (menus, tabs, status bar, settings)
        if let Some((ui_bytes, ui_index)) = read_file_font("/System/Library/Fonts/SFNS.ttf", 0)
            .or_else(|| self.load_font_bytes("Helvetica Neue", FontStyle::Regular))
        {
            let mut data = FontData::from_owned(ui_bytes);
            data.index = ui_index;
            defs.font_data
                .insert("apple_sf_pro".to_owned(), Arc::new(data));
            defs.families
                .entry(FontFamily::Proportional)
                .or_default()
                .insert(0, "apple_sf_pro".to_owned());
        }

        // 2. Editor primary font (direct Apple system paths first so SF Mono / SF Pro / New York always load!)
        let mut editor_chain = Vec::new();
        if let Some((bytes, index)) = self.load_font_bytes(family_name, style) {
            let mut data = FontData::from_owned(bytes);
            data.index = index;
            defs.font_data
                .insert("editor_primary".to_owned(), Arc::new(data));
            editor_chain.push("editor_primary".to_owned());
        }

        // Fallback to SF Pro (complete Vietnamese & Unicode glyphs) then Menlo
        if let Some((fb_bytes, fb_index)) = read_file_font("/System/Library/Fonts/SFNS.ttf", 0)
            .or_else(|| read_file_font("/System/Library/Fonts/Menlo.ttc", 0))
        {
            let mut data = FontData::from_owned(fb_bytes);
            data.index = fb_index;
            defs.font_data
                .insert("editor_fallback_unicode".to_owned(), Arc::new(data));
            editor_chain.push("editor_fallback_unicode".to_owned());
        }

        if let Some(mono_defaults) = defs.families.get(&FontFamily::Monospace).cloned() {
            for name in mono_defaults {
                if !editor_chain.contains(&name) {
                    editor_chain.push(name);
                }
            }
        }
        if let Some(prop_defaults) = defs.families.get(&FontFamily::Proportional).cloned() {
            for name in prop_defaults {
                if !editor_chain.contains(&name) {
                    editor_chain.push(name);
                }
            }
        }

        defs.families
            .insert(Self::editor_font_family(), editor_chain.clone());

        // 3. True Bold editor font variant for live Markdown `**bold**` & `# Heading`
        let mut bold_chain = Vec::new();
        if let Some((b_bytes, b_idx)) = self
            .load_font_bytes(family_name, FontStyle::Bold)
            .or_else(|| self.load_font_bytes("Menlo", FontStyle::Bold))
            .or_else(|| self.load_font_bytes("Helvetica Neue", FontStyle::Bold))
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

        // 4. True Italic editor font variant for live Markdown `*italic*`
        let mut italic_chain = Vec::new();
        if let Some((i_bytes, i_idx)) = self
            .load_font_bytes(family_name, FontStyle::Italic)
            .or_else(|| read_file_font("/System/Library/Fonts/SFNSMonoItalic.ttf", 0))
            .or_else(|| read_file_font("/System/Library/Fonts/SFNSItalic.ttf", 0))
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
        // Fast direct macOS system font resolution for Apple's dot-prefixed SF / New York families
        match (family_name, style) {
            ("SF Mono", FontStyle::Regular) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNSMono.ttf", 0) {
                    return Some(f);
                }
            }
            ("SF Mono", FontStyle::Italic | FontStyle::BoldItalic) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNSMonoItalic.ttf", 0) {
                    return Some(f);
                }
            }
            ("SF Mono", FontStyle::Bold) => {
                // Menlo Bold matches SF Mono metrics closely when variable font bold axis isn't instanced
                if let Some(f) = self.query_fontdb("Menlo", FontStyle::Bold) {
                    return Some(f);
                }
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNSMono.ttf", 0) {
                    return Some(f);
                }
            }
            ("SF Pro" | "SF Pro Text", FontStyle::Regular) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNS.ttf", 0) {
                    return Some(f);
                }
            }
            ("SF Pro" | "SF Pro Text", FontStyle::Italic | FontStyle::BoldItalic) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNSItalic.ttf", 0) {
                    return Some(f);
                }
            }
            ("SF Pro" | "SF Pro Text", FontStyle::Bold) => {
                if let Some(f) = self.query_fontdb("Helvetica Neue", FontStyle::Bold) {
                    return Some(f);
                }
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNS.ttf", 0) {
                    return Some(f);
                }
            }
            ("SF Rounded", _) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/SFNSRounded.ttf", 0) {
                    return Some(f);
                }
            }
            ("New York", FontStyle::Italic | FontStyle::BoldItalic) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/NewYorkItalic.ttf", 0) {
                    return Some(f);
                }
            }
            ("New York", _) => {
                if let Some(f) = read_file_font("/System/Library/Fonts/NewYork.ttf", 0) {
                    return Some(f);
                }
            }
            _ => {}
        }

        self.query_fontdb(family_name, style)
            .or_else(|| read_file_font("/System/Library/Fonts/SFNSMono.ttf", 0))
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

fn read_file_font(path: &str, index: u32) -> Option<(Vec<u8>, u32)> {
    let bytes = fs::read(path).ok()?;
    Some((bytes, index))
}
