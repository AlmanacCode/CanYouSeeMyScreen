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

## Product matrix

The second runner uses the installed Claude Code through the Claude Agent SDK
0.2.200 and the installed Codex CLI's app-server protocol. Install the Python
dependencies into a local or temporary environment. No provider configuration
is installed by the runner.

```sh
uv venv /tmp/cysms-study-env
uv pip install --python /tmp/cysms-study-env/bin/python 'claude-agent-sdk==0.2.200' pillow numpy
export PATH="/tmp/cysms-study-env/bin:$PATH"
run=/tmp/cysms-matrix-runs
python experiments/harness/matrix.py --run "$run" --prepare \
  --condition bare --condition stills --condition astra-frames \
  --condition astra-files --condition astra-tool --condition neon --condition opus
python experiments/harness/matrix.py --run "$run" --jobs 4 \
  --condition bare --condition stills --condition astra-frames \
  --condition astra-files --condition astra-tool --condition neon --condition opus
python experiments/harness/matrix.py --run "$run" --existing --grade --jobs 4 \
  --publish experiments/results
```

Condition preparation is cached outside the workspace. Remove a specific
cache entry or use a new condition name after changing its layout. Rows are
saved as each trial completes and reused when the same cell is requested
again. Repeat with `--repeat 2 --repeat 3` for two fresh calls per cell.
The `--retry-errors` option archives prior provider or adapter errors before
trying them again. `--late 20` withholds the movie for 20 seconds after
staging, while leaving the rest of the recording folder available.

Both agents run in temporary copies of the same minimal code repository.
Each sees only the user's pasted transcript and path. Skill variants install
a native project skill. The SDK and app-server respond once to each routine
local permission request, logging it as an approval. Timings include the
local response overhead and exclude human hesitation. Read availability and
policy differ by client. The matrix counts the approvals it observes.
Image tests can run independently or in a fourth slot alongside three
matrix workers:

```sh
python experiments/harness/image_probe.py --out /tmp/cysms-legibility-runs --jobs 1
```

The full reader set also includes Antigravity CLI 1.5.32 on
`gemini-4-neon-high`. The runner uses `agy acp` to record default-mode
approval prompts. It stages the candidate skill in `.agents/skills/`, adds
the isolated recording directory with `--add-dir` and keeps state in a
disposable Gemini directory. Use `--agent agy:gemini-4-neon-high --resume`
to add only those cells. The legacy Gemini CLI adapter remains available
as `--agent gemini:default` once that CLI has authentication.

```sh
python experiments/harness/movie_probe.py --out /tmp/cysms-agy-movie
```
