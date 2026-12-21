# A separate Claude home can lose access to OAuth

With Claude Code 2.1.352, the SDK recognized the skill installed under a
temporary project's `.claude/skills` but returned `Not logged in · Please
run /login` when both HOME and CLAUDE_CONFIG_DIR pointed into a new
directory for the trial. Use the existing sign-in with project-only setting
sources and `--no-session-persistence`. Install the candidate skill only in
the temporary project. A control trial showed it in the available skill list.
Skill availability and invocation are counted separately.
