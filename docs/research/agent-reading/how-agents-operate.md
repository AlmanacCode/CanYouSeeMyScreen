# What a path buys an agent

**Tested on this Mac.** [Pilot rows](pilot.md) give commands' observed answers, tool sequences, total tokens and wall times. From experiments/probes run `python3 probe.py` then `python3 trial.py files tool story pairs frames`. The former uses the default Codex model. For the Astra repeat append `-m gpt-6.3-astra` to the Codex command in probe.py. Use synthetic data only. An agent may send media to its provider. The runs used fresh working directories, existing user settings and concurrent processes. Pilot questions were pasted verbatim followed by the folder line and an absolute temporary directory. The skill was installed in the project in half the trials. This tests discovery, unlike injecting its text into the prompt. The working directory contained the recording. Access outside a project remains untested.

## Tested · reading small type

Smallest exact row with every larger row correct, in source font pixels. Each row was six random symbols in SF Mono. One attempt per cell. Different strings across sizes of canvas. PNG, black on white. These are observations, not safe minimums for compressed UI text.

|CLI / model|1920×1080|960×540 from full|360×360 native crop|
|---|---:|---:|---:|
|Codex 0.179.0 / GPT-6.3 Astra|8|10 (5 displayed)|8|
|Same / configured GPT-6.2 Sol|8|14 (7 displayed)|8|
|Claude Code 2.1.352 / Sonnet 5.5|8|12 (6 displayed)|6|
|Gemini CLI 0.72.0|auth blocked|auth blocked|auth blocked|

Tested. Codex used view_image. Claude used Read. Each handled a path and three PNGs in one question. Astra's one-view calls took 11.5, 11.6 and 9.9 s, totaling 48,729, 46,899 and 46,403 input tokens respectively. Claude took 7.5, 9.9 and 5.8 s. Its second request added 2,772, 781 and 251 cache-write tokens respectively (jq on message.usage). These include tool overhead. The full case also had 2,498 uncached input tokens. Do not subtract unrelated sessions to infer image prices. Per-tool billing, hard refusal thresholds, maximum counts and complete format support remain unknown in these hosts.

Documented. [Claude API vision](https://platform.claude.com/docs/en/build-with-claude/vision) lists JPEG, PNG, GIF and WebP. At standard/high resolution the long edge limits are 1,568/2,576. A 200² image uses 64 tokens, 1000² uses 1,296, 1080p uses 1,560/2,691 and 4K uses 1,560/4,784. API budgets are separate from any CLI resizing.

## Tested · what watching means

Three seconds of 1080p30. Saving → RETRY 42 for frames 37–39 → Saved. Job K2F8 at 12 px. Audio says “Violet train”. This was an independent blind question for each CLI. The author knew the answer for the direct tool check.

* Astra got all three in 27.5 s. The trace shows Video Understanding metadata, two video_view requests and FFmpeg, including a 3× crop. Here in T3 I also opened that synthetic MP4 with the connector. At 180 px high, 1 fps returned Saving, Saving, Saved and audible speech. 15 fps from 1.2 to 1.4 showed RETRY 42 at 1.267. The tiny code was unreadable at that scale. Local metadata access produced an uploaded file reference. Never assume this route stays local.
* Sol got the code and flash, reported inaudible audio and tried local transcription. 123.9 s, 798,830 cumulative input tokens, including 770,183 cached. Model name alone predicts neither media access nor latency.
* Claude tried ffprobe, listing and Read. Approval blocked the shell work and Read did not deliver MP4 pixels. No answer. In later trials Claude could run preapproved cysms. That distinction matters.
* Gemini exited 41 before inference. Google login mode prompted for browser consent. No account changes. [Gemini CLI docs](https://geminicli.com/docs/tools/file-system/) list read_file for images, audio, text and PDF. MP4 by path remains unverified.

## Tested · discovery

Both working CLIs inspected the folder without a skill. Claude typically listed it, checked timeline.txt and read PNGs. Codex sometimes invoked an existing video skill even when a sheet was present. With the supplied skill, both tried cysms directly with example arguments. No cysms --help first in the pilot. Codex's shell picked a Python missing Pillow and it switched to FFmpeg. Claude without a skill did not discover the executable on PATH in either tool-only case. A CLI that prints an image path still costs a second tool call to see pixels.

## Documented · other hosts

[Registry table](https://github.com/vercel-labs/skills/blob/main/docs/agents.md) checked during the study. For every named host below except T3, plus Gemini CLI and Codex, the registry groups project .agents/skills and user ~/.agents/skills. Claude Code uses .claude/skills and ~/.claude/skills. T3 is absent. These are installer targets, not proof of runtime activation. A shared user directory can expose one installation to other agents.

* [Codex](https://developers.openai.com/blog/eval-skills) supports explicit and implicit invocation. [Claude](https://code.claude.com/docs/en/features-overview) loads descriptions first. [Gemini](https://geminicli.com/docs/tools/activate-skill/) offers activate_skill.
* [Cursor](https://cursor.com/blog/agent-best-practices) supports image paths, paste and drag. Skills supply dynamic context.
* [Copilot CLI](https://docs.github.com/en/enterprise-cloud%40latest/copilot/how-tos/copilot-cli/use-copilot-cli/overview) attaches images with a compatible model. [Skill permissions](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-skills) matter for commands.
* [OpenCode](https://opencode.ai/docs/tools/) has read, glob and shell. [Skills](https://opencode.ai/docs/skills/) load on demand. Image bytes through read were not established by this check.
* [Amp](https://ampcode.com/docs/models-and-subagents) delegates image, audio and video analysis to supporting models. [Skills](https://ampcode.com/news/agent-skills) exist. This alone rules out designing around a single video-capable brand.
* [Cline](https://docs.cline.bot/core-workflows/working-with-files) accepts image attachments with multimodal models. [Description matching](https://docs.cline.bot/customization/skills) invokes skills.
* [Windsurf Cascade](https://docs.windsurf.com/pt-BR/windsurf/cascade/cascade) documents tool calls. [Models](https://docs.windsurf.com/pt-BR/windsurf/models) include SWE, Claude and GPT families. Bare image path behavior remains unknown.
* [Droid](https://docs.factory.com/droid-cli/cli-reference.md) accepts pasted images. [Skills](https://docs.factory.com/harness/skills.md) support discovery and invocation.
* [T3 composer](https://github.com/pingdotgg/t3code/blob/main/docs/user/composer.md) accepts attachments. [Provider configuration](https://github.com/pingdotgg/t3code/blob/main/docs/user/README.md) varies. Tested here with Codex. Install for the underlying agent.

Unknown for unrun hosts unless stated above: folder behavior, audio/video by path, skill trigger reliability, per-model limits, costs and times. Attachment support cannot prove an agent will open a pasted directory.
