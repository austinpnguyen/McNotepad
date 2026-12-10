use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
pub enum ThemeMode {
    Light,
    Dark,
    #[default]
    System,
}

impl ThemeMode {
    pub fn display_name(self) -> &'static str {
        match self {
            ThemeMode::Light => "Light",
            ThemeMode::Dark => "Dark",
            ThemeMode::System => "Use system setting",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
pub enum FontStyle {
    #[default]
    Regular,
    Bold,
    Italic,
    BoldItalic,
}

impl FontStyle {
    pub const ALL: [FontStyle; 4] = [
        FontStyle::Regular,
        FontStyle::Bold,
        FontStyle::Italic,
        FontStyle::BoldItalic,
    ];

    pub fn display_name(self) -> &'static str {
        match self {
            FontStyle::Regular => "Regular",
            FontStyle::Bold => "Bold",
            FontStyle::Italic => "Italic",
            FontStyle::BoldItalic => "Bold Italic",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
pub enum StartupBehavior {
    #[default]
    ContinuePreviousSession,
    OpenNewWindow,
}

impl StartupBehavior {
    pub fn display_name(self) -> &'static str {
        match self {
            StartupBehavior::ContinuePreviousSession => "Open content from the previous session",
            StartupBehavior::OpenNewWindow => "Open a new window",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
pub enum OpenFileBehavior {
    #[default]
    NewTab,
    NewWindow,
}

impl OpenFileBehavior {
    pub fn display_name(self) -> &'static str {
        match self {
            OpenFileBehavior::NewTab => "Open in a new tab",
            OpenFileBehavior::NewWindow => "Open in a new window",
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct AppSettings {
    pub theme: ThemeMode,
    pub font_family: String,
    pub font_style: FontStyle,
    pub font_size: f32,
    pub word_wrap: bool,
    pub show_status_bar: bool,
    pub startup_behavior: StartupBehavior,
    pub open_file_behavior: OpenFileBehavior,
    pub tab_width: usize,
    pub auto_indent: bool,
    pub zoom_percent: u16,
    pub recent_files: Vec<PathBuf>,
    pub search_engine_url: String,
    pub window_size: [f32; 2],
    pub icloud_sync_enabled: bool,
    pub formatting_enabled: bool,
    pub show_line_numbers: bool,
}

impl Default for AppSettings {
    fn default() -> Self {
        Self {
            theme: ThemeMode::System,
            font_family: "SF Mono".to_owned(),
            font_style: FontStyle::Regular,
            font_size: 14.0,
            word_wrap: true,
            show_status_bar: true,
            startup_behavior: StartupBehavior::ContinuePreviousSession,
            open_file_behavior: OpenFileBehavior::NewTab,
            tab_width: 4,
            auto_indent: false,
            zoom_percent: 100,
            recent_files: Vec::new(),
            search_engine_url: "https://www.bing.com/search?q=".to_owned(),
            window_size: [1040.0, 700.0],
            icloud_sync_enabled: true,
            formatting_enabled: true,
            show_line_numbers: false,
        }
    }
}

impl AppSettings {
    pub fn app_data_dir() -> Option<PathBuf> {
        dirs::data_local_dir().map(|d| d.join("McNotepad"))
    }

    pub fn settings_path() -> Option<PathBuf> {
        Self::app_data_dir().map(|d| d.join("settings.json"))
    }

    pub fn load() -> Self {
        let Some(path) = Self::settings_path() else {
            return Self::default();
        };
        match fs::read_to_string(&path) {
            Ok(raw) => serde_json::from_str(&raw).unwrap_or_default(),
            Err(_) => Self::default(),
        }
    }

    pub fn save(&self) {
        let Some(path) = Self::settings_path() else {
            return;
        };
        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if let Ok(json) = serde_json::to_string_pretty(self) {
            let _ = fs::write(path, json);
        }
    }

    pub fn add_recent_file(&mut self, path: PathBuf) {
        self.recent_files.retain(|p| p != &path);
        self.recent_files.insert(0, path);
        self.recent_files.truncate(12);
    }

    pub fn zoom_in(&mut self) {
        self.zoom_percent = (self.zoom_percent + 10).min(500);
    }

    pub fn zoom_out(&mut self) {
        self.zoom_percent = self.zoom_percent.saturating_sub(10).max(10);
    }

    pub fn reset_zoom(&mut self) {
        self.zoom_percent = 100;
    }

    pub fn effective_font_size(&self) -> f32 {
        (self.font_size * (self.zoom_percent as f32 / 100.0)).clamp(6.0, 180.0)
    }
}
