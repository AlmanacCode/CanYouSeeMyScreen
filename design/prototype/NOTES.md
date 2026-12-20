# Can You See My Screen? · Round 7

[Play setup](index.html) in Chrome. Hold Space for fn + control. Return stands in for the space key while locking. You can also hold the highlighted keys with the pointer and drag. The prototype simulates recording, speech, permissions, clipboard, agents and files. Preferences last for the page session.

## Setup order

Welcome starts the tour. The counter covers ten steps. Welcome and You’re set have no number. The tabs outside the Mac switch demo surfaces and are independent of setup.

1. Allow the microphone.
2. Enable screen recording in System Settings.
3. Enable the keyboard shortcut.
4. Choose transcription. Wispr is selected in the installed-app example. Apple Speech is the offline alternative.
5. Connect agents. Use the first explicitly selected agent, otherwise the first checked agent, otherwise an example.
6. Try it. Hold fn and control, say “Can you see my screen?”, then [let go](stills/r7/1100-try-stop.png). [Replay or scrub](stills/r7/1100-try-replay.png), then Next.
7. Draw while you record. [Hold](stills/r7/1100-draw-ask.png), [see the guide](stills/r7/1100-draw-held.png), [trace it](stills/r7/1100-draw-tracing.png), [let go](stills/r7/1100-draw-stop.png), then [review the stroke](stills/r7/1100-draw-replay.png) and click Next.
8. [Try it with the chosen agent](stills/r7/1100-bridge.png). [Hold](stills/r7/1100-juniper-hold.png), [circle Subscribe](stills/r7/1100-juniper-circle.png), [say “Make this button bigger”](stills/r7/1100-juniper-circled.png), then [let go to stop and copy](stills/r7/1100-juniper-stop.png). [Copied](stills/r7/1100-copied.png) shows the Juniper thumbnail in the notch for 3.2 seconds or until paste. The composer remains available. [Paste](stills/r7/1100-pasted.png) the transcript and path with ⌘V or a click. [Continue](stills/r7/1100-done.png) once the agent enlarges the button.
9. Record hands-free. [Hold the shortcut](stills/r7/1100-hands-hold.png), [tap space](stills/r7/1100-hands-held.png), [release the keys](stills/r7/1100-hands-locked.png), [press the shortcut again to stop](stills/r7/1100-hands-stop.png), then [Next](stills/r7/1100-hands-stopped.png).
10. Choose Open at login or Not now.

[You’re set](stills/r7/1100-ready.png) ends at sunrise. Done moves setup into the notch. Use a single snapshot for the 320 ms transition and skip it with reduced motion. The panel opens Recordings and [Settings](stills/r7/1100-settings.png). Without a notch, use the [menu bar template](stills/r7/1100-menubar.png) and [tint it red during capture](stills/r7/1100-menubar-recording.png). There is no simulated Dock or Finder window.

## Drawing in Swift

- On modifier changes, check the current flags for both fn and control, in either order. Honor a remapped shortcut. Start once on the transition to both down. Ignore repeats. Release of either key ends a held capture. A locked capture instead waits for the next shortcut press. Verify fn and external keyboards on hardware.
- Before capture, show the same keyboard as Try it. On hold, replace it with the dotted curve. Pointer movement draws without a click. Store time relative to capture start and coordinates relative to the drawing area. Break the stroke on exit. The guide is a visual suggestion in either direction.
- With at least three in-bounds samples, prompt release when the horizontal span reaches 56% of the pad, or after three seconds with at least 12% span. No distance-to-curve test. Keep recording until release, even after the cue changes. An early release resets the exercise. Never advance on a timer alone.
- Replay the clip with the actual ink in the same player as Try it. This HTML reconstructs timed strokes and supports seeking. Reduced motion starts the drawing replay paused at the end. Swift should play the captured frames. Verify that ink is in the video and recording controls are excluded. Do not wait for ink to disappear.
- The demo uses timed word highlighting as a speech stand-in. Validate real audio, transcript, file path, clipboard and agent behavior separately.

**Resolve the Welcome privacy promise before release.** [Wispr processes audio in the cloud](https://docs.wisprflow.ai/articles/3467817258-security-and-compliance-faq). The existing local-only promise cannot cover every choice.

## Review files

[All stills](stills/r7/) include the [narrow lesson](stills/r7/728-draw-ask.png), [narrow replay](stills/r7/728-draw-replay.png) and [alternate agent](stills/r7/728-copied.png). Run `python3 build/test7.py` here with Playwright and Chrome. It uses normal motion at 1100 px and reduced motion at 728 px.

Use [First Light](../logo/app-icon.svg) at 64 px and up, [the small variant](../logo/app-icon-small.svg) at 16 and 32 px and [the template](../logo/menubar.svg) for the status item. [Size sheet](../logo/logo-sheet.png) and [artwork note](../logo/LICENSE-NOTE.md).

## Assets

- Host Grotesk Latin variable is the only bundled font. [SIL OFL 1.1](https://github.com/google/fonts/blob/main/ofl/hostgrotesk/OFL.txt) is included in the HTML.
- Codex, Claude Code, Gemini CLI, GitHub Copilot, OpenCode, Amp, Windsurf and Apple SVG path data matched [Lobe Icons](https://github.com/lobehub/lobe-icons) assets. Its [MIT notice](https://github.com/lobehub/lobe-icons/blob/master/LICENSE) is in the HTML. Brand rights remain separate.
- The supplied Cursor and Wispr Flow app PNGs have no verified open redistribution license. Check [Cursor’s brand guide](https://cursor.com/en-US/brand) and [Wispr’s media kit](https://wisprflow.ai/media-kit) before distribution or use installed app icons at runtime.
- The original First Light coast, sample recordings, interface glyphs, keyboard, Juniper illustration and standalone app icon are project artwork. No separate third-party license was identified. No project-wide license was assigned in this pass.
