use std::path::Path;

use crate::paths;

#[derive(Debug, serde::Serialize)]
pub struct PreflightReport {
    pub blocking: Vec<String>,
    pub missing: Vec<Missing>,
}

#[derive(Debug, serde::Serialize)]
pub struct Missing {
    pub name: &'static str,
    pub effect: &'static str,
    pub is_command: bool,
}

/// Every repo path a full install reads. Missing entries block the install so the
/// user learns up front instead of three steps in.
const REQUIRED_PATHS: &[&str] = &[
    ".config/hypr/hyprland.lua",
    ".config/hypr/shader.lua",
    ".config/hypr/shaders",
    ".config/hypr/scripts",
    ".config/hypr/screenshots",
    ".config/hypr/hyprlock/stellarium/hyprlock.conf",
    ".config/hypr/hypridle.conf",
    ".config/kitty/themes/notebook_dark.conf",
    ".config/fontconfig/conf.d/60-newcm-mono.conf",
    ".config/gtk-theme/green-dark.tar.gz",
    ".config/gtk-theme/green-light.tar.gz",
    ".config/kvantum",
    ".config/hypr/wallpapers",
    "cursor",
    ".config/rofi",
    ".config/quickshell",
    "sddm/themes",
];

/// Programs the desktop calls, and what stops working without each.
const OPTIONAL_BINS: &[(&str, &str)] = &[
    ("hyprctl", "The desktop itself"),
    ("qs", "The bar, hub, notifications and lock screen"),
    ("hypridle", "Locking when idle"),
    ("awww", "Wallpapers"),
    ("kitty", "The terminal"),
    ("rofi", "The app launcher in top bar mode"),
    ("thunar", "The file manager on Super + E"),
    ("nmcli", "Wi-Fi controls"),
    ("bluetoothctl", "Bluetooth controls"),
    ("pamixer", "Volume keys"),
    ("playerctl", "Media controls"),
    ("brightnessctl", "Brightness controls"),
    ("upower", "Battery health"),
    ("grimblast", "Screenshots"),
    ("swappy", "Editing screenshots"),
    ("cliphist", "Clipboard history"),
    ("wl-copy", "Copying to the clipboard"),
    ("matugen", "Colours picked from your wallpaper"),
    ("hyprpicker", "The colour picker on Super + P"),
    ("waybar", "The bar in CRT mode"),
    ("jq", "Weather and colour scripts"),
    ("curl", "Weather"),
    ("gsettings", "Switching GTK themes"),
    ("checkupdates", "The update counter"),
    ("pkexec", "Installing the login screen"),
];

pub fn run(repo_root: &str) -> PreflightReport {
    let root = Path::new(repo_root);
    let mut blocking = Vec::new();
    let mut missing = Vec::new();

    for rel in REQUIRED_PATHS {
        if !root.join(rel).exists() {
            blocking.push(rel.to_string());
        }
    }

    for &(name, effect) in OPTIONAL_BINS {
        if !paths::has_bin(name) {
            missing.push(Missing { name, effect, is_command: true });
        }
    }

    let fonts = paths::installed_fonts();
    if !fonts.contains("newcomputermodernmono10") {
        missing.push(Missing {
            name: "New Computer Modern",
            effect: "The terminal font",
            is_command: false,
        });
    }

    if !fonts.contains("nerd") && !fonts.contains("symbols") {
        missing.push(Missing {
            name: "Nerd Font",
            effect: "Icons in the bar, which will show as question marks",
            is_command: false,
        });
    }

    if !paths::polkit_agent_running() {
        missing.push(Missing {
            name: "Polkit agent",
            effect: "Installing the login screen, which needs your password",
            is_command: false,
        });
    }

    PreflightReport { blocking, missing }
}
