# Codex exec owns the config isolation flag

With codex-cli 0.179.0, `codex --ignore-user-config exec` fails with
`unexpected argument '--ignore-user-config' found`. Move it after `exec`.
Passing `-` as the prompt reads the prompt from stdin and avoids accidental
extra input from a parent process. The bench closes stdin after sending it.
