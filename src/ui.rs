use std::io::{self, IsTerminal, Write};
use std::sync::{
    Arc,
    atomic::{AtomicBool, Ordering},
};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

fn color_enabled() -> bool {
    std::io::stdout().is_terminal() && std::env::var_os("NO_COLOR").is_none()
}

fn styled(text: &str, code: &str, enabled: bool) -> String {
    if !enabled {
        return text.to_string();
    }

    format!("\x1b[{}m{}\x1b[0m", code, text)
}

pub fn info(message: &str) {
    println!(
        "{} {}",
        styled("info", "38;2;55;155;240", color_enabled()),
        message
    );
}

pub fn success(message: &str) {
    println!(
        "{} {}",
        styled("success", "38;2;88;225;85", color_enabled()),
        message
    );
}

pub fn warning(message: &str) {
    eprintln!(
        "{} {}",
        styled("warning", "38;2;236;173;98", color_enabled()),
        message
    );
}

pub fn error(message: &str) {
    eprintln!(
        "{} {}",
        styled("error", "38;2;199;55;10", color_enabled()),
        message
    );
}

pub fn dim(message: &str) -> String {
    styled(message, "90", color_enabled())
}

pub fn step(message: &str) {
    println!("\n{} {}", styled("›", "1;36", color_enabled()), message);
}

pub struct Spinner {
    running: Arc<AtomicBool>,
    handle: Option<JoinHandle<()>>,
}

impl Spinner {
    pub fn new(message: String, enabled: bool) -> Self {
        let running = Arc::new(AtomicBool::new(false));

        if !enabled || !io::stderr().is_terminal() {
            return Self {
                running,
                handle: None,
            };
        }

        running.store(true, Ordering::Relaxed);

        let state = Arc::clone(&running);

        let handle = thread::spawn(move || {
            let frames = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];

            let start = Instant::now();
            let mut index = 0;

            while state.load(Ordering::Relaxed) {
                let elapsed = format!("{}s", start.elapsed().as_secs());

                eprint!(
                    "\r{} {} {}",
                    styled(
                        frames[index % frames.len()],
                        "38;2;223;149;247",
                        color_enabled()
                    ),
                    message,
                    styled(&elapsed, "90", color_enabled())
                );

                let _ = io::stderr().flush();

                index += 1;
                thread::sleep(Duration::from_millis(100));
            }

            eprint!("\r\x1b[2K");
            let _ = io::stderr().flush();
        });

        Self {
            running,
            handle: Some(handle),
        }
    }
}

impl Drop for Spinner {
    fn drop(&mut self) {
        self.running.store(false, Ordering::Relaxed);

        if let Some(handle) = self.handle.take() {
            let _ = handle.join();
        }
    }
}
