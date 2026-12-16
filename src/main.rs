mod cli;
mod fs_ops;
mod process;
mod ui;
mod workflow;

use std::process::ExitCode;

fn main() -> ExitCode {
    let options = cli::parse();

    workflow::run(options)
}
