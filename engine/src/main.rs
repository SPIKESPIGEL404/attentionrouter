use attentionrouter::{Observation, Program, Router, Strategy};
use serde_json::json;
use std::env;
use std::error::Error;
use std::fs::File;
use std::io::{self, BufRead, BufReader, Write};

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = env::args().skip(1).collect();
    let (input, strategy) = match args.as_slice() {
        [mode, input] if mode == "fixed" => (input, Strategy::Fixed),
        [mode, input, path] if mode == "program" => {
            let program: Program = serde_json::from_reader(File::open(path)?)?;
            if program.signal.trim().is_empty() {
                return Err("missing signal name".into());
            }
            (input, Strategy::Sustained(program))
        }
        _ => {
            return Err(
                "usage: attentionrouter fixed OBS.jsonl | program OBS.jsonl PROGRAM.json".into(),
            );
        }
    };
    let mut router = Router::new(strategy);
    let mut output = io::BufWriter::new(io::stdout().lock());
    for (index, line) in BufReader::new(File::open(input)?).lines().enumerate() {
        let observation: Observation =
            serde_json::from_str(&line?).map_err(|e| format!("{input}:{}: {e}", index + 1))?;
        let action = router
            .update(&observation)
            .map_err(|e| format!("{input}:{}: {e}", index + 1))?;
        writeln!(
            output,
            "{}",
            json!({"t_ms": observation.t_ms, "action": action})
        )?;
    }
    output.flush()?;
    Ok(())
}
