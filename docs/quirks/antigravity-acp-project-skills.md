# Antigravity's headless ACP path exposes real permission requests

Tested with Antigravity CLI 1.5.32 and Gemini Neon High. A temporary repo's
`.agents/skills/see-my-screen/SKILL.md` appeared in its available commands.
With only the user's paste, Neon read the skill file, read two PNGs in an
external recording folder and asked to run its directory-listing command.

The experiment runs `agy acp --gemini-dir TEMP --add-dir RECORDING`. The
separate Gemini directory copies the current ACP authentication-method
selector. Antigravity uses the existing sign-in and writes new sessions,
trust, settings and logs under TEMP. ACP's default mode reports
`session/request_permission`. Select Allow once to simulate each click.
The `--disable-slash-commands` print flag also disables skill expansion.
[Antigravity skill locations](https://antigravity.google/docs/skills/) ·
[ACP permissions and modes](https://antigravity.google/docs/ide/extensions/acp/)
