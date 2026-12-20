# Show

**Point at something on your Mac and tell your agent what to change.**

[![Show’s first launch. A cursor draws an arrow from the sun and the words “Move the sun over here” appear with the clip.](welcome.png)](Show.html)

**Interactive prototype** · Download [Show.html](Show.html) and open it in a browser. It works offline. Everything runs on sample data, including permissions, recording, agent setup and deletion. The native app and CLI described below are proposed.

## Try it in a minute

1. Choose **First launch**. Draw an arrow from the sun and paste into the practice chat.
2. In **Library**, open a thumbnail. Scrub the recording and compare **What gets pasted** with **Agent view**.
3. Click the **storage total** to see what takes up space. Try automatic deletion, then **Reset** to restore the samples.

## What the finished app should feel like

Hold **fn + Control**. Say “Can we move this button over here?” and draw an arrow. Release to copy. Press **⌘V** in your agent’s chat.

```text
Can we move this button over here? Also, look at how weird the animation is when I click it.

Here’s my screen recording → /Users/you/Movies/Show/7K3Q/clip.mp4
```

Press **Space** while holding the shortcut to go hands-free. Use the shortcut again to finish. A red dot, waveform and lock show what’s happening. Drag the indicator aside when it covers your work.

The path points to a file on your Mac. A local agent needs permission to open it. For a remote chat, attach the recording or an image yourself. Pasting the path alone sends no media.

## One install for the Mac and your agent

The proposed Mac download includes `showclip`. Choose **Enable agent tools** during setup. Show makes the command available, checks that it runs and offers a short guide for Codex and Claude Code. You can revisit this in **Settings → Agent tools**. No extra package manager or server is required.

### If you’re an agent

Use the path the person pasted. Read their words first. When “this” points to a drawing, start with the marked frames. When the problem is motion, look at a short sequence or open the video.

```sh
clip="$HOME/Movies/Show/7K3Q/clip.mp4"
showclip info "$clip"
showclip frames "$clip" --drawings
showclip frames "$clip" --at 3.5s
showclip grid "$clip" --count 4
showclip audio "$clip"
showclip transcript "$clip"
```

These are proposed commands. Media commands should return local file paths. Open the returned images or audio with your own tools. If the file is inaccessible, ask for an attachment. A recording can contain private information. Use only the clip the person shared.

<details>
<summary>How a clip stays small and quick to inspect</summary>

A stable folder holds the original video with microphone audio when enabled, the available transcript and a compact timeline of drawing strokes. The MP4 plays on its own. Keep the folder together for the extra context.

Read metadata and text directly. Seek to requested frames, render the marks at those times and extract audio only on demand. The command should run independently of the app. Measure cold startup, download size, time to first image and time from releasing the shortcut to a usable paste before publishing performance claims.

</details>

## Your library

Browse by day. Each preview shows the time and duration. Choose **Select** for a batch, or open **Storage** to review the largest recordings first.

- **Recording** · 720p, 1080p or 1440p at 15, 30 or 60 fps. The mock starts at 1080p and 30 fps.
- **Automatic deletion** · Off until you choose 1, 7, 14, 30 or 90 days. Review the count and space before confirming. Deleting a recording also removes its transcript and drawings, so old paths stop working.

## Give feedback

Try the prototype with a task you explained to someone this week. Where did you have to stop and think? If you share a screenshot, use the sample clips or remove private information first.
