use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};

use wait_timeout::ChildExt;

use crate::fs_ops::clean;
use crate::ui::{Spinner, dim, error, step, success, warning};
pub const TIMEOUT: Duration = Duration::from_secs(600);

pub struct InstallResult {
    pub name: &'static str,
    pub success: bool,
    pub timed_out: bool,
    pub message: String,
    pub elapsed: Duration,
}

// 创建包管理器命令
fn create_command(name: &str, args: &[&str], show_cmd: bool) -> Command {
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;

        const CREATE_NO_WINDOW: u32 = 0x0800_0000;

        let mut cmd = Command::new("cmd.exe");

        cmd.arg("/D");

        if !show_cmd {
            cmd.arg("/Q");
            cmd.creation_flags(CREATE_NO_WINDOW);
        }

        cmd.arg("/C").arg(name).args(args);

        cmd
    }

    #[cfg(not(windows))]
    {
        let _ = show_cmd;

        let mut cmd = Command::new(name);
        cmd.args(args);
        cmd
    }
}

// 强制结束整个进程树
fn kill_tree(child: &mut Child) {
    #[cfg(windows)]
    {
        let result = Command::new("taskkill")
            .args(["/PID", &child.id().to_string(), "/T", "/F"])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status();

        if !matches!(result, Ok(status) if status.success()) {
            let _ = child.kill();
        }
    }

    #[cfg(not(windows))]
    {
        let _ = child.kill();
    }

    let _ = child.wait();
}

// 安装结果
fn result(
    name: &'static str,
    success: bool,
    timed_out: bool,
    message: String,
    elapsed: Duration,
) -> InstallResult {
    InstallResult {
        name,
        success,
        timed_out,
        message,
        elapsed,
    }
}

// 执行安装
pub fn install(name: &'static str, args: &[&str], show_cmd: bool) -> InstallResult {
    step(&format!("{} install", name));

    let start = Instant::now();

    let spawn = create_command(name, args, show_cmd)
        .env("CI", "true")
        .env("npm_config_yes", "true")
        .env("COREPACK_ENABLE_DOWNLOAD_PROMPT", "0")
        .stdin(Stdio::null())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit())
        .spawn();

    let mut child = match spawn {
        Ok(child) => child,

        Err(e) => {
            warning(&format!("{} unavailable, skipping: {}", name, e));

            return result(
                name,
                false,
                false,
                format!("Unable to start: {}", e),
                start.elapsed(),
            );
        }
    };

    let spinner = Spinner::new(format!("{} install", name), !show_cmd);

    let wait_result = child.wait_timeout(TIMEOUT);

    drop(spinner);

    match wait_result {
        Ok(Some(status)) if status.success() => {
            let elapsed = start.elapsed();

            success(&format!(
                "pnpm install completed {}",
                dim(&format!("{:.1}s", elapsed.as_secs_f64()))
            ));

            result(name, true, false, "Installation successful".into(), elapsed)
        }

        Ok(Some(status)) => {
            let elapsed = start.elapsed();
            let message = format!("Exit code: {:?}", status.code());

            warning(&format!("{} install failed, continuing...", name));

            result(name, false, false, message, elapsed)
        }

        Ok(None) => {
            error(&format!("{} timed out after 10 minutes", name));

            kill_tree(&mut child);
            clean(&["node_modules"]);

            result(
                name,
                false,
                true,
                "Timed out, process tree terminated".into(),
                start.elapsed(),
            )
        }

        Err(e) => {
            error(&format!("{} process wait failed: {}", name, e));

            kill_tree(&mut child);

            result(
                name,
                false,
                false,
                format!("Process wait failed: {}", e),
                start.elapsed(),
            )
        }
    }
}
