<p align="center"><img src="mark.png" width="104" alt=""></p>

<h1 align="center">Can You See My Screen?</h1>

<p align="center"><strong>Show your coding agent the part that’s hard to put into words.</strong></p>

The sort menu jumps when you click it. By the time you take a screenshot, it’s back where it belongs.

Hold a shortcut, click the menu and say what went wrong. Release, then paste into your agent’s chat. It gets your words and a path to the recording, so it can step through the exact moment the menu moved.

[![A menu jumps. The user pastes their explanation and recording path. An agent compares six frames to find the jump.](demo.gif)](demo.mp4)

**Design preview** · [Watch the demo](demo.mp4) · [See setup with Wispr Flow installed](setup.mp4)

These are animated examples of the proposed Mac app. The native app and command-line tool aren’t available to install yet.

## What lands in chat

```text
When I open the sort menu, it jumps down and back up.

Here’s my screen recording → /Users/me/Movies/CYSMS/7K3Q/clip.mp4
```

That’s the whole message. The recording stays on your Mac until you share it. A local agent needs access to that path. If your agent runs on another machine, attach the clip or an image instead.

## A second look, frame by frame

Some agents can watch video. Others can only open images. The same recording should work for both.

The plan is to bundle a small Swift command called `cysms` with the app. During setup, you can install a skill that teaches your agents how to use it.

```sh
# Start with a single image summarizing the recording.
cysms grid clip.mp4

# Compare six moments across the second when the menu jumps.
cysms grid clip.mp4 --from 2.3 --to 3.3 --count 6

# Read the menu at the original resolution.
cysms frame clip.mp4 --at 2.9
```

The overview should cover the entire clip. A click, a switch between apps or a quick sketch can help pick useful frames. You never have to draw to get a good recording.

## Designed for the Mac

- **Move between screens.** Start on the display under your pointer. Switch desktops or move to another monitor and keep talking. The recording indicator follows you.
- **Keep your hands free.** Press Space to lock recording. Drag the indicator aside if it covers something you want to show.
- **Find a clip by sight.** Browse previews by day. See how much space they take up and clear the largest first. Automatic deletion starts off. Deleting a clip breaks old links to it.

### Do I need Wispr Flow?

No. The default plan is to transcribe on your Mac with [Apple Speech](https://developer.apple.com/videos/play/wwdc2025/277/) on supported devices and languages. You may need to download a language model once. You can also record without a transcript.

If you use Wispr Flow, keep using it for dictation. Its [Command Mode](https://docs.wisprflow.ai/articles/4816967992-How-to-use-Command-Mode) uses **fn + Control** by default, so setup should offer another recording shortcut. The preview demonstrates shortcut selection. It doesn’t send audio to Flow or import Flow transcripts.

### What does fully local mean?

The goal is for capture, transcription, storage and frame extraction to run entirely on your Mac. No account or upload required. Once you give a clip to an agent, that agent’s own data settings apply.

## What we want to prove

We’re designing the app and CLI in Swift, using ScreenCaptureKit for capture and AVFoundation for media. We want the agent to read the transcript without decoding video and pull one frame without launching the app.

Before claiming it’s fast, we’ll publish the hardware, test clips and measurements. How much of your first word did we catch? How soon could you paste? Did a display switch drop frames or interrupt audio? How long did a fresh CLI process take to return a useful image?

The test that matters most is simple. Can the agent find the jump you saw without asking you to record it again?
