use std::fs::{self, File, OpenOptions};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

use crate::errors::{ErrorCode, InstallError};

pub fn home_dir() -> Result<PathBuf, InstallError> {
    std::env::var("HOME")
        .map(PathBuf::from)
        .map_err(|_| InstallError::new(
            ErrorCode::HomeNotFound,
            "Could not determine the home directory",
            "Make sure $HOME is set in your environment.",
        ))
}

/// Anything starting with a shebang gets +x. Some scripts went into git as 0644 and
/// a plain permission copy carries that straight through to the install.
fn make_executable_if_script(path: &Path) {
    use std::os::unix::fs::PermissionsExt;

    let mut head = [0u8; 2];
    match File::open(path).and_then(|mut f| f.read_exact(&mut head)) {
        Ok(()) if &head == b"#!" => {}
        _ => return,
    }

    if let Ok(meta) = fs::metadata(path) {
        let mut perms = meta.permissions();
        perms.set_mode(perms.mode() | 0o111);
        let _ = fs::set_permissions(path, perms);
    }
}

fn manifest_path() -> Option<PathBuf> {
    let home = std::env::var("HOME").ok()?;
    Some(PathBuf::from(home).join(".cache/surface-dots-installer/manifest.log"))
}

/// Append one action line to the install manifest. 
pub fn log_action(action: &str, detail: &str) {
    if let Some(path) = manifest_path() {
        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if let Ok(mut f) = OpenOptions::new().create(true).append(true).open(&path) {
            let _ = writeln!(f, "{action}\t{detail}");
        }
    }
}

/// Copy one file. Text files get /home/snes rewritten to $HOME; binaries copy raw.
/// Original permissions are preserved.
pub fn copy_file(src: &Path, dest: &Path, error_code: ErrorCode) -> Result<(), InstallError> {
    if let Some(parent) = dest.parent() {
        fs::create_dir_all(parent).map_err(|e| InstallError::new(
            error_code,
            format!("Could not create directory {}: {}", parent.display(), e),
            "Check write permissions.",
        ))?;
    }

    let home = home_dir()?;
    let home_str = home.to_string_lossy();

    let src_metadata = fs::metadata(src).map_err(|e| InstallError::new(
        error_code,
        format!("Failed to read metadata for {}: {}", src.display(), e),
        "Check that the file exists in the repo.",
    ))?;

    match fs::read_to_string(src) {
        Ok(content) => {
            let patched = content.replace("/home/snes", &home_str);
            fs::write(dest, patched).map_err(|e| InstallError::new(
                error_code,
                format!("Failed to write patched file {} -> {}: {}", src.display(), dest.display(), e),
                "Check that you have write access to the destination.",
            ))?;
        }
        Err(_) => {
            fs::copy(src, dest).map_err(|e| InstallError::new(
                error_code,
                format!("Failed to copy binary file {} -> {}: {}", src.display(), dest.display(), e),
                "Check that the file exists in the repo and that you have write access.",
            ))?;
        }
    }

    fs::set_permissions(dest, src_metadata.permissions()).map_err(|e| InstallError::new(
        error_code,
        format!("Failed to apply permissions to {}: {}", dest.display(), e),
        "Check your filesystem permissions.",
    ))?;

    make_executable_if_script(dest);

    log_action("COPY", &dest.to_string_lossy());
    Ok(())
}

/// Copy everything inside src into dest, recursively. Skips any entry ending in .old.
pub fn copy_dir_contents(src: &Path, dest: &Path, error_code: ErrorCode) -> Result<(), InstallError> {
    fs::create_dir_all(dest).map_err(|e| InstallError::new(
        error_code,
        format!("Could not create destination directory {}: {}", dest.display(), e),
        "Check write permissions on the destination.",
    ))?;

    let entries = fs::read_dir(src).map_err(|e| InstallError::new(
        error_code,
        format!("Could not read source directory {}: {}", src.display(), e),
        "Check that the repository structure is intact.",
    ))?;

    for entry in entries {
        let entry = entry.map_err(|e| InstallError::new(error_code, e.to_string(), ""))?;
        let path = entry.path();
        let Some(name_os) = path.file_name() else { continue };
        let name = name_os.to_string_lossy();

        if name.ends_with(".old") {
            continue;
        }

        let dest_path = dest.join(name_os);

        if path.is_dir() {
            copy_dir_contents(&path, &dest_path, error_code)?;
        } else {
            copy_file(&path, &dest_path, error_code)?;
        }
    }
    Ok(())
}

/// Copy a user's folder as it is, minus the backups at its top level.
fn copy_verbatim(src: &Path, dest: &Path, top: bool) -> std::io::Result<()> {
    fs::create_dir_all(dest)?;
    for entry in fs::read_dir(src)? {
        let entry = entry?;
        let name = entry.file_name();
        if top && name.to_string_lossy().ends_with(".old") {
            continue;
        }
        let (from, to) = (entry.path(), dest.join(&name));
        let kind = entry.file_type()?;
        if kind.is_symlink() {
            std::os::unix::fs::symlink(fs::read_link(&from)?, &to)?;
        } else if kind.is_dir() {
            copy_verbatim(&from, &to, false)?;
        } else if kind.is_file() {
            fs::copy(&from, &to)?;
        }
    }
    Ok(())
}

fn first_backup(dir: &Path, name: &str) -> PathBuf {
    dir.join(format!("{name}.old"))
}

fn recent_backup(dir: &Path, name: &str) -> PathBuf {
    dir.join(format!("{name}.recent.old"))
}

/// Back dir up inside itself. `<name>.old` is written once and kept for good;
/// later installs refresh `<name>.recent.old`.
pub fn backup_existing(dir: &Path, name: &str) -> Result<(), InstallError> {
    if !dir.exists() {
        return Ok(());
    }

    let (first, recent) = (first_backup(dir, name), recent_backup(dir, name));
    let target = if first.exists() { &recent } else { &first };
    let partial = dir.join(format!("{name}.partial.old"));

    let swap_in = || -> std::io::Result<()> {
        if partial.exists() {
            fs::remove_dir_all(&partial)?;
        }
        copy_verbatim(dir, &partial, true)?;
        if recent.exists() {
            fs::remove_dir_all(&recent)?;
        }
        fs::rename(&partial, target)
    };

    swap_in().map_err(|e| {
        let _ = fs::remove_dir_all(&partial);
        InstallError::new(
            ErrorCode::BackupFailed,
            format!("Could not back up {}: {}", dir.display(), e),
            "Nothing was changed. Check the permissions and free space in that folder.",
        )
    })?;
    log_action("BACKUP", &target.to_string_lossy());
    Ok(())
}

/// Same rule for a single file: `<file>.old` once, then `<file>.recent.old`.
pub fn backup_file(path: &Path) -> Result<(), InstallError> {
    if !path.is_file() {
        return Ok(());
    }
    let first = PathBuf::from(format!("{}.old", path.display()));
    let target = if first.exists() {
        PathBuf::from(format!("{}.recent.old", path.display()))
    } else {
        first
    };
    fs::copy(path, &target).map_err(|e| InstallError::new(
        ErrorCode::BackupFailed,
        format!("Could not back up {}: {}", path.display(), e),
        "Nothing was changed. Check the permissions and free space in that folder.",
    ))?;
    log_action("BACKUP", &target.to_string_lossy());
    Ok(())
}

/// Back up dest, copy src into it, and put dest back if the copy fails.
pub fn backup_and_install_dir(src: &Path, dest: &Path, name: &str, error_code: ErrorCode) -> Result<(), InstallError> {
    backup_existing(dest, name)?;
    copy_dir_contents(src, dest, error_code).inspect_err(|_| {
        let _ = restore_backup(dest, name);
    })
}

/// Restore dir from its newest backup. Call only after backup_existing succeeded.
pub fn restore_backup(dir: &Path, name: &str) -> Result<(), InstallError> {
    let recent = recent_backup(dir, name);
    let backup = if recent.exists() { recent } else { first_backup(dir, name) };
    if !backup.exists() {
        return Ok(());
    }

    let put_back = || -> std::io::Result<()> {
        for entry in fs::read_dir(dir)? {
            let entry = entry?;
            if entry.file_name().to_string_lossy().ends_with(".old") {
                continue;
            }
            if entry.file_type()?.is_dir() {
                fs::remove_dir_all(entry.path())?;
            } else {
                fs::remove_file(entry.path())?;
            }
        }
        copy_verbatim(&backup, dir, false)
    };

    put_back().map_err(|e| InstallError::new(
        ErrorCode::RollbackFailed,
        format!("Could not restore {}: {}", dir.display(), e),
        format!("Your files are safe in {}. Copy them back by hand.", backup.display()),
    ))?;
    log_action("ROLLBACK", &dir.to_string_lossy());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(tag: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("sd-{tag}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn first_backup_survives_later_installs() {
        let dir = scratch("keep");
        let conf = dir.join("a.conf");
        for text in ["mine", "second", "third"] {
            fs::write(&conf, text).unwrap();
            backup_existing(&dir, "app").unwrap();
        }
        assert_eq!(fs::read_to_string(dir.join("app.old/a.conf")).unwrap(), "mine");
        assert_eq!(fs::read_to_string(dir.join("app.recent.old/a.conf")).unwrap(), "third");
        assert!(!dir.join("app.recent.old/app.old").exists());
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn restore_uses_the_newest_backup_and_keeps_nested_old_files() {
        let dir = scratch("restore");
        fs::create_dir_all(dir.join("sub")).unwrap();
        fs::write(dir.join("a.conf"), "one").unwrap();
        backup_existing(&dir, "app").unwrap();
        fs::write(dir.join("a.conf"), "two").unwrap();
        fs::write(dir.join("sub/b.old"), "nested").unwrap();
        backup_existing(&dir, "app").unwrap();

        fs::write(dir.join("a.conf"), "broken").unwrap();
        fs::write(dir.join("extra"), "x").unwrap();
        restore_backup(&dir, "app").unwrap();

        assert_eq!(fs::read_to_string(dir.join("a.conf")).unwrap(), "two");
        assert_eq!(fs::read_to_string(dir.join("sub/b.old")).unwrap(), "nested");
        assert!(!dir.join("extra").exists());
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn failed_backup_changes_nothing() {
        use std::os::unix::fs::PermissionsExt;
        let dir = scratch("fail");
        fs::write(dir.join("a.conf"), "mine").unwrap();
        fs::write(dir.join("locked"), "x").unwrap();
        fs::set_permissions(dir.join("locked"), fs::Permissions::from_mode(0o000)).unwrap();
        if fs::read(dir.join("locked")).is_ok() {
            return;
        }
        let src = scratch("fail-src");
        fs::write(src.join("a.conf"), "new").unwrap();
        assert!(backup_and_install_dir(&src, &dir, "app", ErrorCode::KittyFailed).is_err());
        assert_eq!(fs::read_to_string(dir.join("a.conf")).unwrap(), "mine");
        assert!(!dir.join("app.old").exists() && !dir.join("app.partial.old").exists());
        let _ = fs::remove_dir_all(&dir);
        let _ = fs::remove_dir_all(&src);
    }
}
