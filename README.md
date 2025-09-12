# tkr

> \[!WARNING]
> `tkr` is in early development. Breaking changes may occur as features are added and improved.

`tkr` is a lightweight, fast, and easy-to-use command-line timer and session tracker. It lets you start, stop, and track time spent on tasks with minimal setup.

---

## Features

* Start and stop timed sessions for tasks
* Track multiple sessions in a single CSV log
* Automatically saves unfinished sessions and updates them when stopped
* Display total time per task or all tasks

---

## Installation

`tkr` can be installed by cloning the repository and building:

```bash
git clone https://github.com/chriso345/tkr.git
cd tkr
cargo build --release

# Copy the binary to a directory in your PATH
cp target/release/tkr $CARGO_HOME/bin/tkr

# Or run directly with cargo
cargo run --release -- <command>
```

---

## Commands

| Command           | Description                                                                                            |
| ----------------- | ------------------------------------------------------------------------------------------------------ |
| `start <SESSION>` | Starts a new session. Stops any currently running session automatically.                               |
| `stop`            | Stops the currently running session and logs its duration.                                             |
| `total`           | Displays total time for all finished sessions, including any currently running session.                |
| `query [SESSION]` | Shows the time for a specific session or the currently running session if no session name is provided. |
| `reset`           | Resets all recorded session data (requires confirmation).                                              |

---

## Data Storage

`tkr` stores all session data in a single CSV file:

```
name,start,end,duration
```

* **Unfinished sessions** have empty `end` and `duration` fields until stopped.
* The CSV is stored in the OS-appropriate data directory:

  * Linux/macOS: `~/.local/share/tkr/sessions.csv`
  * Windows: `%APPDATA%\tkr\sessions.csv`

This ensures a consistent, cross-platform location without cluttering your working directories.

---

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
