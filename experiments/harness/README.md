# Screen-reading trials

Run from the repository root with Python 3, FFmpeg and the installed CLIs.

```sh
batch=$(mktemp -d)
python3 experiments/harness/bench.py \
  --agent claude:claude-opus-5-5 --agent codex:gpt-6.2-sol --agent gemini \
  --fixture pointed-button --fixture misplaced-menu --fixture trace-line \
  --condition bare --condition stills --jobs 6 --timeout 100 --out "$batch"
```

Agent flags and model values are explicit in the run record. Use `--agent gemini`
to use its installed default. By default each run asks the overall question.
Use `--question q1` for a specific question, or `--unprompted` to send the
paste alone and still grade against the overall question. Repeat the same
command with `--resume` and the same output folder to skip saved rows. Omit
`--resume` to rerun saved errors. Use a fresh output folder after editing a
fixture, condition or adapter.

Pass a named example condition or a path to a condition you wrote. A condition
contains:

- `prepare.py`, invoked with absolute fixture and destination paths. It creates
  the destination folder with `transcript.txt` and the recording materials.
- `paste.txt`, a template with `{transcript}` and `{recording}`.
- Optional `bin/` with executable tools added to the agent's PATH.
- Optional `instructions.md` and `SKILL.md`, each loaded as instruction text.

The agent sees a fresh working directory and the staged recording. Grade keys
stay in the fixture source, outside the working directory. This is an
experiment boundary. The native CLIs still have their usual local environment
and provider authentication. Stage synthetic material only.

Each run folder has the user prompt, raw provider event stream, stderr, grader
stream and parsed row. Keep the run folders separate from materials an agent
can see. A batch writes `results.jsonl` and `summary.md`. The summary lists
tool-reported paths and commands. Files opened inside shell programs are only
visible when the command or its output identifies them. Token counts come
from the provider, with cached input included where reported separately.
