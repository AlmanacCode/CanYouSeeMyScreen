# Can You See My Screen?

A Mac app for showing an agent what is on your screen.

Hold **fn + control**. Your screen and your voice are recorded while you hold.
Let go, and the transcript and the path of the recording are on your clipboard,
ready to paste into Codex, Claude Code or any other agent. While you hold, you
can draw on the screen to point at things. Press space while holding to keep
recording hands-free.

The app lives in the notch. It has no Dock icon. A command-line tool and an
agent skill let the agent read the recording.

**Status:** private, pre-release. Nothing here is built yet; the design is done
first, as a playable prototype.

## Where things are

| Path | What it holds |
| --- | --- |
| [`design/prototype/index.html`](design/prototype/index.html) | The playable prototype. This is the design the app must match. Open it in Chrome. |
| [`design/archive/`](design/archive/) | Earlier designs that were rejected, kept for reference. |
| [`docs/`](docs/README.md) | The record of what was decided and why, working drafts, research and platform quirks. |

Swift sources, the command-line tool and the skill are added as they are built.
