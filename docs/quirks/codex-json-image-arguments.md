# Codex stream events omit image arguments

With codex-cli 0.179.0, `codex exec --json --ephemeral` reported
`item.started` and `item.completed` with a `view_image` tool name and no
file path. The solver could cite the visual answer even though the stdout
stream could not tell us which frame it used.

Run the solver without `--ephemeral`, read its session ID from
`thread.started`, and copy that session's JSONL. The session records
`event_msg` entries containing `ImageView.path` and the source arguments
for the enclosing tool call. The bench uses these to assemble the activity
report. The grader still runs ephemerally.
