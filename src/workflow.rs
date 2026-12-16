use std::env;
use std::process::ExitCode;
use std::time::Duration;

use crate::cli::Options;
use crate::fs_ops::clean;
use crate::process::{InstallResult, install};
use crate::ui::{dim, error, info, success, warning};

pub fn run(options: Options) -> ExitCode {
    let current_dir = match env::current_dir() {
        Ok(dir) => dir,
        Err(e) => {
            error(&format!("Unable to get current directory: {}", e));
            return ExitCode::FAILURE;
        }
    };

    println!();

    info("pkg-lock");

    println!(
        "{}",
        dim(&format!("Version: {}", env!("CARGO_PKG_VERSION")))
    );

    println!("{}", dim(&format!("Project: {}", current_dir.display())));

    println!("{}", dim("Timeout: 10 minutes"));

    println!("{}", dim(&format!("Keep node_modules: {}", options.keep)));

    if !current_dir.join("package.json").is_file() {
        warning("package.json not found, continuing anyway.");
    }

    let mut results: Vec<InstallResult> = Vec::new();

    // 1. npm
    clean(&["node_modules", "package-lock.json"]);

    results.push(install(
        "npm",
        &["install", "--force", "--no-audit", "--no-fund"],
        options.show_cmd,
    ));

    // 2. pnpm
    clean(&["node_modules", "pnpm-lock.yaml", "pnpm-lock.json"]);

    results.push(install("pnpm", &["install", "--force"], options.show_cmd));

    // 3. bun
    clean(&["node_modules", "bun.lock", "bun.lockb"]);

    results.push(install("bun", &["install", "--force"], options.show_cmd));

    // 4. yarn
    clean(&["node_modules", "yarn.lock", ".yarnrc.yml"]);

    results.push(install("yarn", &["install"], options.show_cmd));

    // 最后清理
    let yarn_success = results.last().map(|r| r.success).unwrap_or(false);

    if options.keep && yarn_success {
        success("Keeping final node_modules.");
    } else {
        clean(&["node_modules"]);
        info("Final node_modules cleanup completed.");
    }

    // 执行汇总
    println!();
    info("Execution summary");

    let success_count = results.iter().filter(|r| r.success).count();

    let failed_count = results.len() - success_count;

    for item in &results {
        let elapsed = format!("{:.1}s", item.elapsed.as_secs_f64());

        let detail = format!("{} ({})", item.name, elapsed);

        if item.success {
            success(&format!("{} - {}", detail, item.message));
        } else if item.timed_out {
            error(&format!("{} - {}", detail, item.message));
        } else {
            warning(&format!("{} - {}", detail, item.message));
        }
    }

    println!();

    success(&format!(
        "Successful: {} / {}",
        success_count,
        results.len()
    ));

    if failed_count > 0 {
        warning(&format!("Failed: {} / {}", failed_count, results.len()));
    }

    let total: Duration = results.iter().map(|r| r.elapsed).sum();

    println!(
        "{}",
        dim(&format!("Total time: {:.1}s", total.as_secs_f64()))
    );

    println!();

    if failed_count > 0 {
        warning("Completed with errors.");
        ExitCode::FAILURE
    } else {
        success("All package managers completed successfully.");
        ExitCode::SUCCESS
    }
}
