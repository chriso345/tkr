use crate::display;
use crate::save::{
    Session, add_session, query_current_session, reset_sessions, session_totals, stop_session,
};

use chrono::Utc;
use owo_colors::OwoColorize;
use std::collections::HashMap;
use std::io::{self, Write};

pub(crate) fn stop() {
    if let Some(s) = stop_session() {
        let duration = s.end.unwrap() - s.start;
        display::stop_session(&s.name, duration);
    } else {
        display::no_active_session();
    }
}

pub(crate) fn start(session: String) {
    stop(); // Stop any existing session
    let s = Session {
        name: session.clone(),
        start: Utc::now().timestamp(),
        end: None,
    };
    add_session(&s);
    display::start_session(&session);
}

pub(crate) fn query(session: Option<String>) {
    if let Some(s) = session {
        let totals = session_totals();
        if let Some(total) = totals.get(&s) {
            display::query_session_total(&s, *total);
        } else {
            display::query_session_none(&s);
        }
    } else {
        let s = query_current_session();
        if let Some(sess) = s {
            let duration = Utc::now().timestamp() - sess.start;
            display::current_session(&sess.name, duration);
        } else {
            display::no_active_session();
        }
    }
}

pub(crate) fn total() {
    let mut totals: HashMap<String, i64> = session_totals();

    // Include current running session
    if let Some(sess) = query_current_session() {
        let duration = Utc::now().timestamp() - sess.start;
        totals
            .entry(sess.name)
            .and_modify(|t| *t += duration)
            .or_insert(duration);
    }

    display::print_totals(&totals);
}

pub(crate) fn reset() {
    // Prompt user
    print!(
        "{}",
        "Are you sure you want to reset all sessions? [y/N]: ".yellow()
    );
    io::stdout().flush().unwrap();

    let mut input = String::new();
    io::stdin().read_line(&mut input).unwrap();
    let input = input.trim().to_lowercase();

    if input == "y" || input == "yes" {
        // Perform reset
        reset_sessions();
        display::print_reset_message();
    } else {
        println!("{}", "Reset cancelled.".yellow());
    }
}
