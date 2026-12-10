use eframe::egui::{self, FontData, FontDefinitions, FontFamily};
use fontdb::{Database, Family, Query, Style, Weight};
use mcnotepad_core::FontStyle;
use std::collections::BTreeSet;
use std::fs;
use std::sync::Arc;

pub const EDITOR_FONT_FAMILY: &str = "mcnotepad_editor";

pub struct FontManager {
    db: Database,
    available_families: Vec<String>,
    loaded_key: Option<(String, FontStyle)>,
}

impl FontManager {
    pub fn new() -> Self {
        let mut db = Database::new();
        db.load_system_fonts();

        // Curated popular Notepad/macOS fonts first, followed by all installed system families.
        let preferred = [
            "SF Mono",
            "Menlo",
            "Monaco",
            "Consolas",
            "Courier New",
            "JetBrains Mono",
            "Fira Code",
            "Cascadia Mono",
            "Helvetica Neue",
            "SF Pro Text",
            "Arial",
            "Georgia",
            "Times New Roman",
        ];

        let mut all_names = BTreeSet::new();
        for face in db.faces() {
            for (name, _) in &face.families {
                if !name.starts_with('.') {
                    all_names.insert(name.clone());
                }
            }
        }

        let mut available_families = Vec::new();
        for pref in preferred {
            if all_names.remove(pref) {
                available_families.push(pref.to_owned());
            }
        }
        available_families.extend(all_names);

        if available_families.is_empty() {
            available_families.push("Monospace".to_owned());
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

    /// Ensures the chosen editor font family & style is installed in egui's font definitions.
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

        // Install a clean system UI font (with Vietnamese diacritics!) for Proportional UI chrome.
        if let Some((ui_bytes, ui_index)) =
            self.load_font_bytes("Helvetica Neue", FontStyle::Regular)
                .or_else(|| self.load_font_bytes("Arial", FontStyle::Regular))
        {
            let mut data = FontData::from_owned(ui_bytes);
            data.index = ui_index;
            defs.font_data
                .insert("system_ui".to_owned(), Arc::new(data));
            defs.families
                .entry(FontFamily::Proportional)
                .or_default()
                .insert(0, "system_ui".to_owned());
        }

        // Install the user's selected editor font with fallback to Menlo / built-in monospace.
        let mut editor_chain = Vec::new();
        if let Some((bytes, index)) = self.load_font_bytes(family_name, style) {
            let mut data = FontData::from_owned(bytes);
            data.index = index;
            defs.font_data
                .insert("editor_primary".to_owned(), Arc::new(data));
            editor_chain.push("editor_primary".to_owned());
        }

        if let Some((fb_bytes, fb_index)) = self
            .load_font_bytes("Menlo", FontStyle::Regular)
            .or_else(|| self.load_font_bytes("Arial", FontStyle::Regular))
        {
            let mut data = FontData::from_owned(fb_bytes);
            data.index = fb_index;
            defs.font_data
                .insert("editor_fallback".to_owned(), Arc::new(data));
            editor_chain.push("editor_fallback".to_owned());
        }

        if let Some(mono_defaults) = defs.families.get(&FontFamily::Monospace).cloned() {
            editor_chain.extend(mono_defaults);
        }
        if let Some(prop_defaults) = defs.families.get(&FontFamily::Proportional).cloned() {
            for name in prop_defaults {
                if !editor_chain.contains(&name) {
                    editor_chain.push(name);
                }
            }
        }

        defs.families
            .insert(Self::editor_font_family(), editor_chain);

        ctx.set_fonts(defs);
    }

    fn load_font_bytes(&self, family_name: &str, style: FontStyle) -> Option<(Vec<u8>, u32)> {
        let (weight, slant) = match style {
            FontStyle::Regular => (Weight::NORMAL, Style::Normal),
            FontStyle::Bold => (Weight::BOLD, Style::Normal),
            FontStyle::Italic => (Weight::NORMAL, Style::Italic),
            FontStyle::BoldItalic => (Weight::BOLD, Style::Italic),
        };

        let families = [Family::Name(family_name), Family::Monospace];
        let id = self
            .db
            .query(&Query {
                families: &families[..1],
                weight,
                stretch: fontdb::Stretch::Normal,
                style: slant,
            })
            .or_else(|| {
                self.db.query(&Query {
                    families: &families[..1],
                    weight: Weight::NORMAL,
                    stretch: fontdb::Stretch::Normal,
                    style: Style::Normal,
                })
            })
            .or_else(|| {
                self.db.query(&Query {
                    families: &families[1..],
                    weight,
                    stretch: fontdb::Stretch::Normal,
                    style: slant,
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
