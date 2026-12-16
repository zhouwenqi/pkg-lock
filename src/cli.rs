use std::env;

pub struct Options {
    pub keep: bool,
    pub show_cmd: bool,
}

pub fn parse() -> Options {
    let mut options = Options {
        keep: false,
        show_cmd: false,
    };

    for arg in env::args().skip(1) {
        match arg.as_str() {
            "--keep" => options.keep = true,
            "--show-cmd" => options.show_cmd = true,
            "--help" | "-h" => {
                println!("pkg-lock - Dependency environment rebuild");
                println!();
                println!("Usage:");
                println!("  pkg-lock [OPTIONS]");
                println!();
                println!("Options:");
                println!("  --keep       Keep the final node_modules");
                println!("  --show-cmd   Show CMD command echo");
                println!("  -h, --help   Show this help");
                std::process::exit(0);
            }
            _ => {
                crate::ui::warning(&format!("Unknown argument: {}", arg));
            }
        }
    }

    options
}
