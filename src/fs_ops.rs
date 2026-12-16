use std::fs;
use std::io;
use std::path::Path;

use crate::ui::{success, warning};

pub fn remove(path: &str) -> Result<bool, String> {
    let path = Path::new(path);

    let metadata = match fs::symlink_metadata(path) {
        Ok(metadata) => metadata,
        Err(e) if e.kind() == io::ErrorKind::NotFound => {
            return Ok(false);
        }
        Err(e) => return Err(e.to_string()),
    };

    let result = if metadata.file_type().is_symlink() || metadata.is_file() {
        fs::remove_file(path)
    } else if metadata.is_dir() {
        fs::remove_dir_all(path)
    } else {
        return Ok(false);
    };

    result.map(|_| true).map_err(|e| e.to_string())
}

pub fn clean(files: &[&str]) {
    for file in files {
        match remove(file) {
            Ok(true) => success(&format!("Removed {}", file)),
            Ok(false) => {}
            Err(e) => warning(&format!("Unable to remove {}: {}", file, e)),
        }
    }
}
