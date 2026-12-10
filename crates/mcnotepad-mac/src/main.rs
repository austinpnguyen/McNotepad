mod app;
mod editor;
mod find_bar;
mod fonts;
mod icons;
mod markdown_preview;
mod menu_bar;
mod native_menu;
mod settings_ui;
mod status_bar;
mod tab_bar;
mod theme;

use app::McNotepadApp;
use eframe::egui;
use mcnotepad_core::AppSettings;
use std::path::PathBuf;
use std::sync::Arc;

fn main() -> eframe::Result {
    let mut cli_files = Vec::new();
    let mut force_new_window = false;

    for arg in std::env::args().skip(1) {
        if arg == "--new-window" {
            force_new_window = true;
        } else if !arg.starts_with('-') {
            cli_files.push(PathBuf::from(arg));
        }
    }

    let settings = AppSettings::load();
    let icon = build_app_icon();

    let native_options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_title("Untitled - McNotepad")
            .with_inner_size(settings.window_size)
            .with_min_inner_size([600.0, 380.0])
            .with_fullsize_content_view(true)
            .with_titlebar_shown(false)
            .with_title_shown(false)
            .with_icon(Arc::new(icon)),
        ..Default::default()
    };

    eframe::run_native(
        "McNotepad",
        native_options,
        Box::new(move |cc| Ok(Box::new(McNotepadApp::new(cc, cli_files, force_new_window)))),
    )
}

/// Generates a crisp 64x64 Windows 11 Notepad-inspired macOS window icon (no external asset needed).
fn build_app_icon() -> egui::IconData {
    let size = 64usize;
    let mut rgba = vec![0u8; size * size * 4];

    for y in 0..size {
        for x in 0..size {
            let idx = (y * size + x) * 4;
            let fx = x as f32;
            let fy = y as f32;

            // Rounded notepad sheet silhouette
            let in_body = fx >= 10.0 && fx <= 54.0 && fy >= 8.0 && fy <= 58.0;
            if !in_body {
                continue;
            }

            // Rounded corners
            let corner_r = 7.0f32;
            let dx = if fx < 10.0 + corner_r {
                10.0 + corner_r - fx
            } else if fx > 54.0 - corner_r {
                fx - (54.0 - corner_r)
            } else {
                0.0
            };
            let dy = if fy < 8.0 + corner_r {
                8.0 + corner_r - fy
            } else if fy > 58.0 - corner_r {
                fy - (58.0 - corner_r)
            } else {
                0.0
            };
            if dx * dx + dy * dy > corner_r * corner_r {
                continue;
            }

            // Top spiral/header band in deep Fluent blue
            if fy < 19.0 {
                let is_ring = ((x + 2) % 10 == 0 || (x + 1) % 10 == 0) && fy >= 8.0 && fy <= 14.0;
                if is_ring {
                    rgba[idx..idx + 4].copy_from_slice(&[225, 244, 255, 255]);
                } else {
                    rgba[idx..idx + 4].copy_from_slice(&[0, 114, 206, 255]);
                }
            } else {
                // Cyan-blue gradient paper with clean horizontal note lines
                let t = (fy - 19.0) / 39.0;
                let r = (40.0 + t * 25.0) as u8;
                let g = (170.0 + t * 30.0) as u8;
                let b = (232.0 + t * 18.0) as u8;

                let is_line = fx >= 17.0
                    && fx <= 47.0
                    && ((y >= 26 && y <= 28)
                        || (y >= 34 && y <= 36)
                        || (y >= 42 && y <= 44)
                        || (y >= 50 && y <= 52 && fx <= 38.0));

                if is_line {
                    rgba[idx..idx + 4].copy_from_slice(&[248, 252, 255, 255]);
                } else {
                    rgba[idx..idx + 4].copy_from_slice(&[r, g, b, 255]);
                }
            }
        }
    }

    egui::IconData {
        rgba,
        width: size as u32,
        height: size as u32,
    }
}
