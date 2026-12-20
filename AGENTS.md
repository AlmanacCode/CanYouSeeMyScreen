# Working in this repository

Read these before you start, in this order:

1. [`README.md`](README.md): what the product is.
2. [`docs/record/conclusions.md`](docs/record/conclusions.md): every decision
   in force. Build from it.
3. [`docs/record/standing-instructions.md`](docs/record/standing-instructions.md):
   how the owner wants the work done.
4. [`design/prototype/index.html`](design/prototype/index.html): the playable
   prototype the app must match. Open it in Chrome.

## Rules

- **Do not run git commands that change the repository** (add, commit, push,
  checkout, stash, reset, branch). The coordinator reviews and commits. Reading
  (`git status`, `git diff`, `git log`) is fine.
- **Stay in your own folder.** Your task names the paths you own. Several
  agents work here at once; do not edit or delete files outside your paths.
  If something outside them is wrong, say so in your report.
- **Write down what you learn.** Findings go in `docs/research/`, surprises
  that cost you time go in `docs/quirks/` (one page each: what happened, how to
  reproduce it, how to avoid it), and proposals go in `docs/drafts/`.
- **Say how you know.** Mark each claim as tested (with the command and its
  output), read in documentation (with the link), or guessed. A guess written
  as a fact is worse than no answer.
- **Keep personal details out.** No names, email addresses or home-folder
  paths in any file. Write paths as `~/`.
- **Plain words.** Short sentences, everyday words, no jokes. Explain a
  technical term the first time you use it.
- **Finish.** Your task has a finish line. Do not hand back early with a list
  of what could be done next; do it, test it, and report what you ran and what
  happened, including what failed.

## This Mac

- Apple silicon, macOS 27. Swift comes from the Command Line Tools; full Xcode
  is not installed, so use `swift build` and not `xcodebuild`.
- `ffmpeg`, `node`, and the `codex`, `claude` and `gemini` command-line agents
  are installed.
- The owner uses this Mac while you work. You may press real keys and record
  the real screen when a test needs it; keep such tests short.
