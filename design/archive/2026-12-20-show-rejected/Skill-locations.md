# Where coding agents look for skills

Default paths from the [Vercel Skills registry](https://github.com/vercel-labs/skills/blob/main/docs/agents.md), checked December 20, 2026. These are installer targets. Actual discovery by individual agents still needs testing.

Use the [path resolvers](https://github.com/vercel-labs/skills/blob/main/src/agents/definitions.ts) for custom Claude, Hermes, OpenClaw and XDG homes. Check the Kiro configuration note in the registry. A shared directory can affect more than one agent. Keep project-only targets out of first-run setup.

| Agent | Installer ID | User default | Project default |
|---|---|---|---|
| AdaL | `adal` | `~/.adal/skills/` | `.adal/skills/` |
| AiderDesk | `aider-desk` | `~/.aider-desk/skills/` | `.aider-desk/skills/` |
| Amp | `amp` | `~/.agents/skills/` | `.agents/skills/` |
| Antigravity CLI | `antigravity-cli` | `~/.agents/skills/` | `.agents/skills/` |
| Antigravity | `antigravity` | `~/.gemini/config/skills/` | `.agents/skills/` |
| AstrBot | `astrbot` | `~/.astrbot/data/skills/` | `data/skills/` |
| Augment | `augment` | `~/.agents/skills/` | `.agents/skills/` |
| Autohand Code CLI | `autohand-code` | `~/.agents/skills/` | `.agents/skills/` |
| Claude Code | `claude-code` | `~/.claude/skills/` | `.claude/skills/` |
| Cline | `cline` | `~/.agents/skills/` | `.agents/skills/` |
| Code Studio | `codestudio` | `~/.agents/skills/` | `.agents/skills/` |
| CodeArts Agent | `codearts-agent` | `~/.codeartsdoer/skills/` | `.codeartsdoer/skills/` |
| CodeBuddy | `codebuddy` | `~/.codebuddy/skills/` | `.codebuddy/skills/` |
| Codemaker | `codemaker` | `~/.codemaker/skills/` | `.codemaker/skills/` |
| Codex | `codex` | `~/.agents/skills/` | `.agents/skills/` |
| Command Code | `command-code` | `~/.agents/skills/` | `.agents/skills/` |
| Continue | `continue` | `~/.continue/skills/` | `.continue/skills/` |
| Cortex Code | `cortex` | `~/.snowflake/cortex/skills/` | `.agents/skills/` |
| Crush | `crush` | `~/.agents/skills/` | `.agents/skills/` |
| Cursor | `cursor` | `~/.agents/skills/` | `.agents/skills/` |
| Deep Agents | `deepagents` | `~/.agents/skills/` | `.agents/skills/` |
| Devin for Terminal | `devin` | `~/.agents/skills/` | `.agents/skills/` |
| Dexto | `dexto` | `~/.agents/skills/` | `.agents/skills/` |
| Droid | `droid` | `~/.agents/skills/` | `.agents/skills/` |
| Eve | `eve` | N/A (project-only) | `agent/skills/` |
| Firebender | `firebender` | `~/.agents/skills/` | `.agents/skills/` |
| ForgeCode | `forgecode` | `~/.agents/skills/` | `.forge/skills/` |
| fx | `fx` | `~/.agents/skills/` | `.agents/skills/` |
| Gemini CLI | `gemini-cli` | `~/.agents/skills/` | `.agents/skills/` |
| GitHub Copilot | `github-copilot` | `~/.agents/skills/` | `.agents/skills/` |
| Goose | `goose` | `~/.agents/skills/` | `.agents/skills/` |
| Grok Build | `grok` | `~/.agents/skills/` | `.agents/skills/` |
| Hermes Agent | `hermes-agent` | `~/.hermes/skills/` | `.agents/skills/` |
| IBM Bob | `bob` | `~/.bob/skills/` | `.bob/skills/` |
| inference.sh | `inference-sh` | `~/.inferencesh/skills/` | `.inferencesh/skills/` |
| Jazz | `jazz` | `~/.agents/skills/` | `.jazz/skills/` |
| Junie | `junie` | `~/.agents/skills/` | `.agents/skills/` |
| Kilo Code | `kilo` | `~/.agents/skills/` | `.agents/skills/` |
| Kimchi | `kimchi` | `~/.agents/skills/` | `.agents/skills/` |
| Kimi Code CLI | `kimi-code-cli` | `~/.agents/skills/` | `.agents/skills/` |
| Kiro CLI | `kiro-cli` | `~/.agents/skills/` | `.agents/skills/` |
| Kode | `kode` | `~/.kode/skills/` | `.kode/skills/` |
| Lingma | `lingma` | `~/.lingma/skills/` | `.lingma/skills/` |
| Loaf | `loaf` | `~/.agents/skills/` | `.agents/skills/` |
| MCPJam | `mcpjam` | `~/.agents/skills/` | `.agents/skills/` |
| MiniMax Code | `minimax-code` | `~/.agents/skills/` | `.agents/skills/` |
| Mistral Vibe | `mistral-vibe` | `~/.agents/skills/` | `.agents/skills/` |
| Moxby | `moxby` | `~/.moxby/skills/` | `.moxby/skills/` |
| Mux | `mux` | `~/.agents/skills/` | `.agents/skills/` |
| Neovate | `neovate` | `~/.neovate/skills/` | `.neovate/skills/` |
| Ona | `ona` | `~/.ona/skills/` | `.agents/skills/` |
| OpenClaw | `openclaw` | `~/.openclaw/skills/` | `.agents/skills/` |
| OpenCode | `opencode` | `~/.agents/skills/` | `.agents/skills/` |
| OpenHands | `openhands` | `~/.agents/skills/` | `.agents/skills/` |
| Pi | `pi` | `~/.agents/skills/` | `.agents/skills/` |
| Pochi | `pochi` | `~/.agents/skills/` | `.agents/skills/` |
| Posit Assistant | `posit-assistant` | `~/.agents/skills/` | `.agents/skills/` |
| PromptScript | `promptscript` | N/A (project-only) | `.agents/skills/` |
| Qoder CN | `qoder-cn` | `~/.agents/skills/` | `.agents/skills/` |
| Qoder | `qoder` | `~/.agents/skills/` | `.agents/skills/` |
| Qwen Code | `qwen-code` | `~/.agents/skills/` | `.agents/skills/` |
| Reasonix | `reasonix` | `~/.agents/skills/` | `.agents/skills/` |
| Replit | `replit` | N/A (project-only) | `.agents/skills/` |
| Roo Code | `roo` | `~/.agents/skills/` | `.agents/skills/` |
| Rovo Dev | `rovodev` | `~/.agents/skills/` | `.agents/skills/` |
| Sarvam Code | `sarvam-code` | `~/.agents/skills/` | `.agents/skills/` |
| Tabnine CLI | `tabnine-cli` | `~/.agents/skills/` | `.agents/skills/` |
| Terramind | `terramind` | `~/.terramind/skills/` | `.terramind/skills/` |
| Tinycloud | `tinycloud` | `~/.tinycloud/skills/` | `.tinycloud/skills/` |
| Trae CN | `trae-cn` | `~/.trae-cn/skills/` | `.trae/skills/` |
| Trae | `trae` | `~/.trae/skills/` | `.trae/skills/` |
| Universal | `universal` | `~/.config/agents/skills/` | `.agents/skills/` |
| Warp | `warp` | `~/.agents/skills/` | `.agents/skills/` |
| Windsurf | `windsurf` | `~/.agents/skills/` | `.agents/skills/` |
| ZCode | `zcode` | `~/.agents/skills/` | `.agents/skills/` |
| Zed | `zed` | `~/.agents/skills/` | `.agents/skills/` |
| Zencoder | `zencoder` | `~/.agents/skills/` | `.agents/skills/` |
| Zenflow | `zenflow` | `~/.agents/skills/` | `.agents/skills/` |
