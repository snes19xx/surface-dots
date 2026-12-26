use std::fs::{self, File};
use std::path::PathBuf;
use std::process::{Command, Stdio};

use flate2::read::GzDecoder;
use tar::Archive;

use crate::errors::{ErrorCode, InstallError};
use crate::fs_ops::{backup_and_install_dir, backup_existing, backup_file, copy_dir_contents, copy_file, home_dir, log_action, restore_backup};
use crate::hypr::{self, Display, MonitorInput};
use crate::preflight::{self, PreflightReport};
use crate::{paths, sddm};

#[tauri::command(async)]
pub fn get_repo_root() -> Result<String, InstallError> {
    paths::find_repo_root()
        .map(|p| p.to_string_lossy().into_owned())
        .ok_or_else(|| InstallError::new(
            ErrorCode::RepoNotFound,
            "Could not locate the surface-dots repository",
            "Run the installer from inside the surface-dots repository. If you moved the binary, \
             place it back inside the repo tree and try again.",
        ))
}

#[tauri::command(async)]
pub fn preflight(repo_root: String) -> PreflightReport {
    preflight::run(&repo_root)
}

#[tauri::command(async)]
pub fn detect_displays() -> Vec<Display> {
    hypr::detect_displays()
}

/// Open one of the project's own pages in the browser.
#[tauri::command(async)]
pub fn open_page(page: String) {
    let url = match page.as_str() {
        "issues" => "https://github.com/snes19xx/surface-dots/issues",
        "readme" => "https://github.com/snes19xx/surface-dots#readme",
        _ => "https://github.com/snes19xx/surface-dots",
    };
    let _ = Command::new("xdg-open")
        .arg(url)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

#[tauri::command(async)]
pub fn configure_monitors(
    repo_root: String,
    primary: MonitorInput,
    secondary: Option<MonitorInput>,
) -> Result<(), InstallError> {
    hypr::configure_monitors(&repo_root, primary, secondary)
}

#[tauri::command(async)]
pub fn copy_hypr_item(repo_root: String, item: String) -> Result<(), InstallError> {
    let result = hypr::copy_hypr_item(&repo_root, &item);
    if result.is_err() {
        let _ = hypr::rollback_hypr();
    }
    result
}

#[tauri::command(async)]
pub fn install_lock(repo_root: String) -> Result<(), InstallError> {
    let result = hypr::install_lock(&repo_root);
    if result.is_err() {
        let _ = hypr::rollback_hypr();
    }
    result
}

#[tauri::command(async)]
pub fn copy_config_item(repo_root: String, item: String) -> Result<(), InstallError> {
    let home = home_dir()?;
    let repo_config = PathBuf::from(&repo_root).join(".config");
    let dest_config = home.join(".config");

    match item.as_str() {
        "kitty" => install_kitty(&repo_config, &home),

        "gtk" => install_gtk(&repo_config, &home),

        "kvantum" => install_kvantum(&repo_config, &dest_config),

        "rofi" => backup_and_install_dir(
            &repo_config.join("rofi"),
            &dest_config.join("rofi"),
            "rofi",
            ErrorCode::RofiFailed,
        ),

        "utils" => install_utils(&repo_config, &dest_config, &home),

        _ => Err(InstallError::new(
            ErrorCode::Unknown,
            format!("Unknown install item: {item}"),
            "This is a bug. Please open an issue and mention error code 2.",
        )),
    }
}

const KITTY_FONT_CONF: &str = "fontconfig/conf.d/60-newcm-mono.conf";

/// Kitty, the font setting its theme needs, and a starting theme.
fn install_kitty(repo_config: &std::path::Path, home: &std::path::Path) -> Result<(), InstallError> {
    let dest_config = home.join(".config");
    let kitty = dest_config.join("kitty");
    backup_and_install_dir(&repo_config.join("kitty"), &kitty, "kitty", ErrorCode::KittyFailed)?;

    let font_conf = dest_config.join(KITTY_FONT_CONF);
    backup_file(&font_conf)?;
    copy_file(&repo_config.join(KITTY_FONT_CONF), &font_conf, ErrorCode::KittyFailed)?;
    // cache predates the rule
    let _ = Command::new("fc-cache")
        .args(["-f", "/usr/share/fonts/new-computer-modern"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();

    // theme-mode.sh manages it later
    let link = home.join(".local/state/theme/kitty_theme.conf");
    if link.exists() {
        return Ok(());
    }
    let make_link = || -> std::io::Result<()> {
        fs::create_dir_all(home.join(".local/state/theme"))?;
        if link.is_symlink() {
            fs::remove_file(&link)?;
        }
        std::os::unix::fs::symlink(kitty.join("themes/notebook_dark.conf"), &link)
    };
    make_link().map_err(|e| InstallError::new(
        ErrorCode::KittyFailed,
        format!("Could not set the kitty theme: {e}"),
        "Check write permissions on ~/.local/state.",
    ))?;
    log_action("LINK", &link.to_string_lossy());
    Ok(())
}

fn unpack(tarball: File, target: &std::path::Path) -> std::io::Result<()> {
    let mut archive = Archive::new(GzDecoder::new(tarball));
    for entry in archive.entries()? {
        let mut entry = entry?;
        let path: PathBuf = target.join(entry.path()?).components().collect();
        if entry.unpack_in(target)? && !entry.header().entry_type().is_dir() {
            log_action("COPY", &path.to_string_lossy());
        }
    }
    Ok(())
}

fn install_gtk(repo_config: &std::path::Path, home: &std::path::Path) -> Result<(), InstallError> {
    let gtk_repo = repo_config.join("gtk-theme");
    let themes_dir = home.join(".themes");

    fs::create_dir_all(&themes_dir).map_err(|e| InstallError::new(
        ErrorCode::GtkFailed,
        format!("Could not create {}: {}", themes_dir.display(), e),
        "Check write permissions on your home directory.",
    ))?;

    for theme in &["green-dark", "green-light"] {
        let tarball = gtk_repo.join(format!("{theme}.tar.gz"));
        if !tarball.exists() {
            return Err(InstallError::new(
                ErrorCode::GtkFailed,
                format!("Tarball missing: {}", tarball.display()),
                "Check that the repository contains the gtk-theme tarballs.",
            ));
        }

        let target = themes_dir.join(theme);
        if target.exists() {
            let _ = fs::remove_dir_all(&target);
        }
        fs::create_dir_all(&target).map_err(|e| InstallError::new(
            ErrorCode::GtkFailed,
            format!("Could not create {}: {}", target.display(), e),
            "Check write permissions on ~/.themes.",
        ))?;

        let file = File::open(&tarball).map_err(|e| InstallError::new(
            ErrorCode::GtkFailed,
            format!("Failed to open {}: {}", tarball.display(), e),
            "Ensure the file exists and is readable.",
        ))?;

        unpack(file, &target)
            .map_err(|e| InstallError::new(
                ErrorCode::GtkFailed,
                format!("Failed to extract {theme}: {e}"),
                "Ensure the tarball is not corrupted.",
            ))?;
    }
    Ok(())
}

/// Kvantum only ever looks in ~/.config/Kvantum, capital K. Earlier versions of this
/// installer wrote the lowercase one, so move that out of the way if it's still around.
fn install_kvantum(repo_config: &std::path::Path, dest_config: &std::path::Path) -> Result<(), InstallError> {
    let dest = dest_config.join("Kvantum");

    let legacy = dest_config.join("kvantum");
    if legacy.is_dir() && !legacy.starts_with(&dest) && legacy != dest {
        let parked = dest_config.join("kvantum.pre-surface-dots");
        let _ = fs::remove_dir_all(&parked);
        let _ = fs::rename(&legacy, &parked);
    }

    backup_and_install_dir(
        &repo_config.join("kvantum"),
        &dest,
        "kvantum",
        ErrorCode::KvantumFailed,
    )
}

fn install_utils(repo_config: &std::path::Path, dest_config: &std::path::Path, home: &std::path::Path) -> Result<(), InstallError> {
    let dirs = ["ags", "color-schemes", "fastfetch", "qt6ct", "waybar", "zathura", "spicetify", "mako"];
    for dir in &dirs {
        let src = repo_config.join(dir);
        if !src.exists() {
            continue;
        }
        backup_and_install_dir(&src, &dest_config.join(dir), dir, ErrorCode::UtilsFailed)?;
    }

    let starship_src = repo_config.join("starship.toml");
    if starship_src.exists() {
        let dest = dest_config.join("starship.toml");
        backup_file(&dest)?;
        copy_file(&starship_src, &dest, ErrorCode::UtilsFailed)?;
    }

    install_cursors(repo_config, home)?;
    Ok(())
}

/// Saturnian cursors into ~/.local/share/icons.
fn install_cursors(repo_config: &std::path::Path, home: &std::path::Path) -> Result<(), InstallError> {
    let Some(repo_root) = repo_config.parent() else { return Ok(()) };
    let icons = home.join(".local/share/icons");

    for theme in &["Saturnian-Night", "Saturnian-Day"] {
        let src = repo_root.join("cursor").join(theme);
        if !src.is_dir() {
            continue;
        }
        let dest = icons.join(theme);
        let _ = fs::remove_dir_all(&dest);
        copy_dir_contents(&src, &dest, ErrorCode::UtilsFailed)?;
    }
    Ok(())
}

/// Set barStyle and leave the user's other shell settings alone.
fn with_bar_style(saved: &str, bar_style: &str) -> String {
    let mut settings = serde_json::from_str::<serde_json::Value>(saved)
        .ok()
        .filter(|v| v.is_object())
        .unwrap_or_else(|| serde_json::json!({}));
    settings["barStyle"] = bar_style.into();
    format!("{settings}\n")
}

#[tauri::command(async)]
pub fn copy_quickshell(repo_root: String, selection: String) -> Result<(), InstallError> {
    let home = home_dir()?;
    let src_qs = PathBuf::from(&repo_root).join(".config/quickshell");
    let dest_qs = home.join(".config/quickshell");

    if !src_qs.exists() {
        return Err(InstallError::new(
            ErrorCode::QuickshellFailed,
            "quickshell source directory not found in repo",
            "Check that .config/quickshell/ exists in the repository.",
        ));
    }

    // Both bars are in one config, so the choice only picks which one starts.
    let bar_style = match selection.as_str() {
        "top" | "task" => selection.as_str(),
        _ => return Err(InstallError::new(
            ErrorCode::QuickshellFailed,
            format!("Unknown quickshell selection: {selection}"),
            "This is a bug. Please open an issue and mention error code 53.",
        )),
    };

    // the copy can overwrite it
    let settings = dest_qs.join("lib/usersettings.json");
    let saved = fs::read_to_string(&settings).unwrap_or_default();

    backup_existing(&dest_qs, "quickshell")?;

    // Older installs kept the shell under top-bar/ and task-bar/. The copy below
    // merges, so clear those out or they sit there stale.
    for legacy in &["top-bar", "task-bar"] {
        let _ = fs::remove_dir_all(dest_qs.join(legacy));
    }

    if let Err(e) = copy_dir_contents(&src_qs, &dest_qs, ErrorCode::QuickshellFailed) {
        let _ = restore_backup(&dest_qs, "quickshell");
        return Err(e);
    }

    // The .cache dir holds per-user runtime state and is not shipped; create it
    // empty so anything writing there before the weather script runs succeeds.
    let _ = fs::create_dir_all(dest_qs.join(".cache"));

    if let Err(e) = fs::write(&settings, with_bar_style(&saved, bar_style)) {
        let _ = restore_backup(&dest_qs, "quickshell");
        return Err(InstallError::new(
            ErrorCode::QuickshellFailed,
            format!("Could not write {}: {}", settings.display(), e),
            "Check write permissions on ~/.config/quickshell.",
        ));
    }

    let _ = Command::new("qs").spawn();

    Ok(())
}

#[tauri::command(async)]
pub fn install_sddm(repo_root: String, choice: String, faceunlock: bool) -> Result<(), InstallError> {
    sddm::install(&repo_root, &choice, faceunlock)
}

/// Sets the default wallpaper and sends a greeting once everything is copied.
/// All of it is optional, so a missing binary just makes for a quieter finish.
#[tauri::command(async)]
pub fn finish_setup() {
    let Ok(home) = home_dir() else { return };

    let wallpaper = home.join(".config/hypr/wallpapers/default-dark.jpg");
    if wallpaper.is_file() {
        // awww img needs the daemon running
        let daemon_up = Command::new("awww")
            .arg("query")
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .map(|s| s.success())
            .unwrap_or(false);

        if !daemon_up {
            let _ = Command::new("awww-daemon")
                .args(["--format", "xrgb"])
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn();
            std::thread::sleep(std::time::Duration::from_millis(1500));
        }

        let _ = Command::new("awww")
            .arg("img")
            .arg(&wallpaper)
            .args([
                "--transition-type", "wipe",
                "--transition-pos", "center",
                "--transition-step", "90",
                "--transition-duration", "1.2",
            ])
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
    }

    let _ = Command::new("notify-send")
        .args(["-a", "surface-dots", "Welcome to surface-dots"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bar_style_keeps_other_settings() {
        let out: serde_json::Value =
            serde_json::from_str(&with_bar_style(r#"{"barStyle":"top","weatherKey":"abc"}"#, "task")).unwrap();
        assert_eq!(out["barStyle"], "task");
        assert_eq!(out["weatherKey"], "abc");
        assert_eq!(with_bar_style("", "top"), "{\"barStyle\":\"top\"}\n");
    }

    /// Needs a throwaway $HOME and the fake pkexec from sandbox.sh on PATH.
    #[test]
    #[ignore]
    fn full_install() {
        let home = home_dir().unwrap();
        assert!(home.starts_with("/tmp"), "refusing to install into {}", home.display());
        let repo = std::env::var("SD_REPO_ROOT").unwrap();
        let display = || MonitorInput {
            output: "eDP-1".into(),
            resolution: "2880x1920".into(),
            scale: "1.5".into(),
            refresh: Some("120".into()),
        };

        configure_monitors(repo.clone(), display(), None).unwrap();
        for item in ["shaders", "scripts"] {
            copy_hypr_item(repo.clone(), item.into()).unwrap();
        }
        install_lock(repo.clone()).unwrap();
        for item in ["kitty", "gtk", "kvantum", "rofi", "utils"] {
            copy_config_item(repo.clone(), item.into()).unwrap();
        }
        let link = home.join(".local/state/theme/kitty_theme.conf");
        assert!(fs::read_to_string(&link).unwrap().contains("Notebook dark"));
        assert!(home.join(".config").join(KITTY_FONT_CONF).is_file());

        copy_quickshell(repo.clone(), "top".into()).unwrap();
        install_sddm(repo, "stellarium".into(), false).unwrap();
        finish_setup();

        let log = fs::read_to_string(home.join(".cache/surface-dots-installer/manifest.log")).unwrap();
        for part in [".themes/green-dark/index.theme", "sddm/themes/stellarium/Main.qml", "sddm.conf.d/theme.conf"] {
            assert!(log.contains(part), "{part} not logged");
        }
    }
}
