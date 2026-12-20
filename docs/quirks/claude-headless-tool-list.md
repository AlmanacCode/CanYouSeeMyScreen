# Claude Code reads a trailing prompt as a tool name

With Claude Code 2.1.352, putting a prompt after the variadic `--tools` list
failed with `was read as a value of --tools, not as a prompt`. Pass the prompt
directly after `-p`. Add `--verbose` with `--output-format stream-json` to
receive tool events through stdout. The separate OAuth login probe succeeded
with the regular print mode. The built-in `--bare` help says it skips OAuth.
