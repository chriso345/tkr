use chrono::Utc;
use csv::{ReaderBuilder, WriterBuilder};
use directories::ProjectDirs;
use std::{
    collections::HashMap,
    fs::{self, OpenOptions},
};

#[derive(Debug)]
pub struct Session {
    pub name: String,
    pub start: i64,
    pub end: Option<i64>,
}

fn sessions_file() -> std::path::PathBuf {
    let proj = ProjectDirs::from("com", "chriso345", "tkr")
        .expect("Could not determine project directory");
    let data_dir = proj.data_dir();
    fs::create_dir_all(data_dir).expect("Could not create data directory");
    data_dir.join("sessions.csv")
}

/// Append a new session (with blank end/duration if unfinished)
pub fn add_session(session: &Session) {
    let file = OpenOptions::new()
        .create(true)
        .append(true)
        .open(sessions_file())
        .expect("Could not open sessions.csv");

    let mut wtr = WriterBuilder::new().has_headers(false).from_writer(file);
    wtr.write_record(&[
        &session.name,
        &session.start.to_string(),
        &session.end.map(|e| e.to_string()).unwrap_or_default(),
        &session
            .end
            .map(|e| (e - session.start).to_string())
            .unwrap_or_default(),
    ])
    .unwrap();
    wtr.flush().unwrap();
}

/// Stop the first unfinished session (blank end) by rewriting file
pub fn stop_session() -> Option<Session> {
    let file_path = sessions_file();

    let mut rdr = ReaderBuilder::new()
        .has_headers(false)
        .from_path(&file_path)
        .ok()?;

    let mut rows: Vec<Vec<String>> = rdr
        .records()
        .filter_map(|r| r.ok())
        .map(|rec| rec.iter().map(|s| s.to_string()).collect())
        .collect();

    // find first unfinished (empty end field)
    if let Some(row) = rows
        .iter_mut()
        .find(|r| r.get(2).map(|s| s.is_empty()).unwrap_or(false))
    {
        let name = row[0].clone();
        let start: i64 = row[1].parse().ok()?;
        let end = Utc::now().timestamp();
        let duration = (end - start).to_string();

        row[2] = end.to_string();
        row[3] = duration;

        // rewrite entire CSV
        let file = OpenOptions::new()
            .write(true)
            .truncate(true)
            .open(&file_path)
            .expect("Could not open sessions.csv for rewriting");

        let mut wtr = WriterBuilder::new().has_headers(false).from_writer(file);
        for r in &rows {
            wtr.write_record(r).unwrap();
        }
        wtr.flush().unwrap();

        return Some(Session {
            name,
            start,
            end: Some(end),
        });
    }
    None
}

/// Query the first unfinished session (blank end)
pub fn query_current_session() -> Option<Session> {
    let file_path = sessions_file();

    let mut rdr = ReaderBuilder::new()
        .has_headers(false)
        .from_path(&file_path)
        .ok()?;

    let rows: Vec<Vec<String>> = rdr
        .records()
        .filter_map(|r| r.ok())
        .map(|rec| rec.iter().map(|s| s.to_string()).collect())
        .collect();

    // find first unfinished (empty end field)
    if let Some(row) = rows
        .iter()
        .find(|r| r.get(2).map(|s| s.is_empty()).unwrap_or(false))
    {
        let name = row[0].clone();
        let start: i64 = row[1].parse().ok()?;
        return Some(Session {
            name,
            start,
            end: None,
        });
    }
    None
}

/// Total durations for all completed sessions
pub fn session_totals() -> HashMap<String, i64> {
    let file_path = sessions_file();

    let mut rdr = match ReaderBuilder::new()
        .has_headers(false)
        .from_path(&file_path)
    {
        Ok(r) => r,
        Err(_) => return HashMap::new(),
    };

    let mut totals: HashMap<String, i64> = HashMap::new();

    for result in rdr.records() {
        let record = result.expect("Could not read record");
        if record.len() < 4 {
            continue; // skip malformed rows
        }
        let name = &record[0];
        let duration: i64 = record[3].parse().unwrap_or(0);
        if duration > 0 {
            *totals.entry(name.to_owned()).or_insert(0) += duration;
        }
    }

    totals
}

/// Delete all session records
pub fn reset_sessions() {
    let file_path = sessions_file();
    if file_path.exists() {
        fs::remove_file(file_path).expect("Could not delete sessions.csv");
    }
}
