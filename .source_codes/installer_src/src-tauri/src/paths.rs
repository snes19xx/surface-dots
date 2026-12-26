use std::fs;
use std::path::PathBuf;

/// find the surface-dots repo root.Prioritizes SD_REPO_ROOT for dev/testing, then
/// falls back to walking up from the binary until a dir with both .config/ and
/// sddm/ is found. 
pub fn find_repo_root() -> Option<PathBuf> {
    if let Ok(override_root) = std::env::var("SD_REPO_ROOT") {
        let p = PathBuf::from(override_root);
        if p.join(".config").is_dir() && p.join("sddm").is_dir() {
            return Some(p);
        }
    }

    let start_path = if let Ok(appimage_var) = std::env::var("APPIMAGE") {
        PathBuf::from(appimage_var)
    } else {
        std::env::current_exe().ok()?
    };

    let mut current = start_path.parent()?.to_path_buf();

    for _ in 0..10 {
        if current.join(".config").is_dir() && current.join("sddm").is_dir() {
            return Some(current);
        }
        match current.parent() {
            Some(p) => current = p.to_path_buf(),
            None => break,
        }
    }
    None
}

/// True if an executable named `bin` is found on $PATH.
pub fn has_bin(bin: &str) -> bool {
    let Ok(path) = std::env::var("PATH") else { return false };
    std::env::split_paths(&path).any(|dir| dir.join(bin).is_file())
}

/// Matches agents by process name, which /proc cuts to 15 characters.
fn is_polkit_agent(comm: &str) -> bool {
    // always running
    let is_daemon = comm == "polkitd" || comm.starts_with("polkit-agent-he");
    let named = comm.contains("polkit") || comm.contains("policykit");
    (named && !is_daemon) || matches!(comm, "soteria" | "gnome-shell" | "cinnamon")
}

pub fn polkit_agent_running() -> bool {
    let Ok(entries) = fs::read_dir("/proc") else { return false };
    entries
        .flatten()
        .filter_map(|e| fs::read_to_string(e.path().join("comm")).ok())
        .any(|comm| is_polkit_agent(comm.trim()))
}

/// Names and paths of every installed font, in lower case.
pub fn installed_fonts() -> String {
    std::process::Command::new("fc-list")
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).to_lowercase())
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn polkitd_is_not_an_agent() {
        assert!(!is_polkit_agent("polkitd"));
        for agent in ["polkit-gnome-au", "polkit-kde-auth", "hyprpolkitagent", "lxqt-policykit-"] {
            assert!(is_polkit_agent(agent), "{agent}");
        }
    }

    #[test]
    fn discovers_repo_when_binary_sits_at_root() {
        // Simulate the shipped layout: binary at the surface-dots repo root,
        // next to .config/ and sddm/.
        let repo = std::env::temp_dir().join(format!("sd-root-{}", std::process::id()));
        std::fs::create_dir_all(repo.join(".config")).unwrap();
        std::fs::create_dir_all(repo.join("sddm")).unwrap();

        std::env::remove_var("SD_REPO_ROOT");
        std::env::set_var("APPIMAGE", repo.join("surface-dots-installer"));

        assert_eq!(find_repo_root().as_deref(), Some(repo.as_path()));

        std::env::remove_var("APPIMAGE");
        let _ = std::fs::remove_dir_all(&repo);
    }
}
