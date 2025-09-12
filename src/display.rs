use owo_colors::OwoColorize;
use std::collections::HashMap;

/// Prints a message when starting a session
pub fn start_session(session: &str) {
    println!("{}", format!("Started session '{}'.", session).green());
}

/// Prints a message when stopping a session
pub fn stop_session(name: &str, duration_secs: i64) {
    let formatted_duration = format_duration(duration_secs);
    println!(
        "{}",
        format!(
            "Stopped session '{}'. Duration: {}",
            name, formatted_duration
        )
        .red()
    );
}

/// Prints a message when there is no active session
pub fn no_active_session() {
    println!("{}", "No active session found.".yellow());
}

/// Prints total time for a specific session
pub fn query_session_total(name: &str, total_secs: i64) {
    let formatted_duration = format_duration(total_secs);
    println!(
        "{}",
        format!("Total time for session '{}': {}", name, formatted_duration).cyan()
    );
}

/// Prints a message when a session has no recorded time
pub fn query_session_none(name: &str) {
    println!(
        "{}",
        format!("No records found for session '{}'.", name).yellow()
    );
}

/// Prints the current running session
pub fn current_session(name: &str, duration_secs: i64) {
    let formatted_duration = format_duration(duration_secs);
    println!(
        "{}",
        format!(
            "Current session '{}'. Elapsed time: {}",
            name, formatted_duration
        )
        .magenta()
    );
}

/// Prints all session totals
pub fn print_totals(totals: &HashMap<String, i64>) {
    println!("{}", "Session totals:".bold().underline());
    if totals.is_empty() {
        println!("{}", "No session data available.".yellow());
        return;
    }
    for (name, total) in totals {
        let formatted_duration = format_duration(*total);
        println!("{}", format!("{}: {}", name, formatted_duration).blue());
    }
}

/// Prints a message when sessions are reset
pub fn print_reset_message() {
    println!("{}", "All session data has been reset.".red().bold());
}

/// Helper: converts seconds into hh:mm:ss format
fn format_duration(seconds: i64) -> String {
    let hours = seconds / 3600;
    let minutes = (seconds % 3600) / 60;
    let secs = seconds % 60;
    if hours > 0 {
        format!("{}h {:02}m {:02}s", hours, minutes, secs)
    } else if minutes > 0 {
        format!("{}m {:02}s", minutes, secs)
    } else {
        format!("{}s", secs)
    }
}
