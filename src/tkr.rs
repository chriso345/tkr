use crate::utils::{query, reset, start, stop, total};
use clap::{Parser, Subcommand};

#[derive(Debug, Parser)]
#[command(name = "tkr", version = "0.0.1")]
pub(crate) struct Tkr {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Debug, Subcommand)]
enum Commands {
    /// Start a new session (stops any existing session)
    Start {
        #[arg(value_name = "SESSION")]
        session: String,
    },
    /// Stop the current session
    Stop {},
    /// Show total time for all sessions
    Total {},
    /// Query the current session or total time for a specific session
    Query {
        #[arg(value_name = "SESSION")]
        session: Option<String>,
    },
    /// Reset all session data
    Reset {},
}

pub(crate) fn run() {
    let args = Tkr::parse();
    match args.command {
        Commands::Start { session } => start(session),
        Commands::Stop {} => stop(),
        Commands::Total {} => total(),
        Commands::Query { session } => query(session),
        Commands::Reset {} => reset(),
    }
}
