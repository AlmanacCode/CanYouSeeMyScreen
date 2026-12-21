# Connecting local agents

All eight have a documented personal skill folder. **Windsurf means the current
Devin Desktop release.** Its [old skills URL](https://docs.windsurf.com/windsurf/cascade/skills)
redirects to Devin Local. Discovery on earlier Cascade releases is unverified.

Append `see-my-screen/SKILL.md` to each folder. Each row links to the vendor's
instructions. These are default locations for local sessions.

| Agent | Personal folder | How it finds the skill | Evidence |
| --- | --- | --- | --- |
| [Codex](https://developers.openai.com/codex/skills/) | `~/.agents/skills/` | Searches user skills and can invoke one implicitly. | Documented |
| [Claude Code](https://code.claude.com/docs/en/skills) | `~/.claude/skills/` | Loads personal skills across projects and matches the description. | Documented |
| [Cursor](https://cursor.com/docs/context/skills) | `~/.cursor/skills/` | Discovers local user skills and offers them in the slash menu. | Documented |
| [Gemini CLI](https://geminicli.com/docs/cli/using-agent-skills/) | `~/.gemini/skills/` | Searches the user tier. Workspace skills take precedence. | Documented |
| [GitHub Copilot CLI](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-command-reference) | `~/.copilot/skills/` | Searches personal skills after project skills. First match wins. | Documented |
| [OpenCode](https://opencode.ai/docs/skills/) | `~/.config/opencode/skills/` | Advertises relevant global skills and loads instructions on demand. | Documented |
| [Amp](https://ampcode.com/docs/customize/skills) | `~/.config/amp/skills/` | Searches this personal folder after its two shared user folders. | Documented |
| [Windsurf / Devin Local](https://docs.devin.ai/desktop/devin-local/customizations) | `~/.config/devin/skills/` | Discovers global skills across workspaces. | Documented |

## What the checkboxes mean

Each selection owns its own copies. This departs from the proposed symlinks
in [architecture](../decisions/architecture.md). A link back to Codex's folder
would install for Codex whenever someone selected Claude alone. It would also
break Claude on removing Codex. An agent can still discover another copy.
For example, Gemini, Cursor, Copilot, Amp and Devin also search `~/.agents/skills/`.
Unchecking one removes only its own unedited files. Setup cannot enforce isolation.

**Guessed presence.** A configuration folder suggests prior use. It can survive
uninstall or be created by setup itself. Check the parent of each skills folder
above, except Codex uses `~/.codex` and Windsurf also accepts the
[legacy configuration](https://docs.devin.ai/desktop/cascade) at `~/.codeium/windsurf`.
Custom locations, disabled skills and remote sessions are outside this check.

## File safety and evidence

The installed skill asks for one brief read and one batch of image reads.
It uses the full command path, a YAML block scalar
for the description (the trigger includes a colon and space), and a version
comment. Setup checks the entire file. The command copy carries a SHA-256
digest in a macOS extended attribute so a replacement or edit can be detected
before overwriting or deleting it. A filesystem that cannot store the attribute
will fail installation.

**Tested** with Swift Testing against the built AgentSetup module in temporary
homes. Four tests passed, covering repeat install, version upgrade, command
copy and permissions, partial failure, edited files and last disconnect.
No app or agent was launched. Actual discovery and invocation are documented
expectations only.

## Candidate A · Antigravity CLI and Gemini

[Google's CLI discovery guide](https://antigravity.google/docs/customization-discovery/?tab=cli)
lists both `~/.gemini/antigravity-cli/skills/` and `~/.gemini/skills/`.
Gemini connects both with one selection. Both clients use the same parent
configuration directory. The installer checks both copies and leaves edits
alone. An isolated-home test exercises those operations. Discovery does not
guarantee a particular T3 session loads or invokes the skill.
