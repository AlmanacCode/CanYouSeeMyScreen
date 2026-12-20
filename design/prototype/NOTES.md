# Can You See My Screen? · Round 8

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
8. [Try it with your agent](stills/r8/1100-bridge.png). [Hold](stills/r8/1100-juniper-hold.png), [circle Subscribe](stills/r8/1100-juniper-held.png), [speak](stills/r8/1100-juniper-circled.png), then [let go](stills/r8/1100-juniper-stop.png). [Copied](stills/r8/1100-copied.png) opens the practice chat. Press command V to [paste](stills/r8/1100-pasted.png), then return to [send](stills/r8/1100-done.png). Click Next.
9. Record hands-free. [Hold the shortcut](stills/r7/1100-hands-hold.png), [tap space](stills/r7/1100-hands-held.png), [release the keys](stills/r7/1100-hands-locked.png), [press the shortcut again to stop](stills/r7/1100-hands-stop.png), then [Next](stills/r7/1100-hands-stopped.png).
10. Choose Open at login or Not now.

[You’re set](stills/r8/1100-ready.png) ends at sunrise. Done moves setup into the notch. Use a single snapshot for the 320 ms transition and skip it with reduced motion. The panel opens Recordings and [Settings](stills/r7/1100-settings.png). Without a notch, use the [menu bar template](stills/r7/1100-menubar.png) and [tint it red during capture](stills/r7/1100-menubar-recording.png). There is no simulated Dock or Finder window.

## Drawing in Swift

- On modifier changes, check the current flags for both fn and control, in either order. Honor a remapped shortcut. Start once on the transition to both down. Ignore repeats. Release of either key ends a held capture. A locked capture instead waits for the next shortcut press. Verify fn and external keyboards on hardware.
- Before capture, show the same keyboard as Try it. On hold, replace it with the dotted curve. Pointer movement draws without a click. Store time relative to capture start and coordinates relative to the drawing area. Break the stroke on exit. The guide is a visual suggestion in either direction.
- With at least three in-bounds samples, prompt release when the horizontal span reaches 56% of the pad, or after three seconds with at least 12% span. No distance-to-curve test. Keep recording until release, even after the cue changes. An early release resets the exercise. Never advance on a timer alone.
- Replay the clip with the actual ink in the same player as Try it. This HTML reconstructs timed strokes and supports seeking. Reduced motion starts the drawing replay paused at the end. Swift should play the captured frames. Verify that ink is in the video and recording controls are excluded. Do not wait for ink to disappear.
- The demo uses timed word highlighting as a speech stand-in. Validate real audio, transcript, file path, clipboard and agent behavior separately.

**Resolve the Welcome privacy promise before release.** [Wispr processes audio in the cloud](https://docs.wisprflow.ai/articles/3467817258-security-and-compliance-faq). The existing local-only promise cannot cover every choice.

## Round 8 in Swift

- [Instructions](stills/r8/instructions.png). Keep one label above Juniper. Replace its contents immediately, cancel any unfinished movement and settle from 9 points below in 190 ms with cubic Bézier (0.18, 0.8, 0.23, 1). No opacity transition. Start recording and reveal the dotted ellipse on key down. Accept either direction once 21 of 24 sectors are covered. Clear the trail, retire the guide and prompt speech. The demo highlights one word every 280 ms and prompts release at 1.4 seconds. Early release returns to Hold with no guide.
- [Practice chat](stills/r8/handoff.png). Use the first selected agent still checked. On release show Copied for up to 3.2 seconds. Keep the same website view, scale it to 74% from its top center and lift it by 0.86 em. Bring the chat up underneath over 350 ms with the same curve. Keep both aligned and reserve room for three text lines. The caret blinks every 1.1 seconds. Handle paste and return locally in the practice window. Buttons on the key drawings and composer dispatch the same actions. Paste dismisses Copied and waits indefinitely for return. Use this exact practice string.

```text
Make this button bigger.
Here's my screen recording:
~/Movies/CanYouSeeMyScreen/2026-12-20-0941/
```

- On return, replace the composer with the reply. Keep the site fixed. Grow Subscribe from 0.68 to 1.34 times the body font and move its center right by 1.15 final button ems over 440 ms with cubic Bézier (0.2, 0.82, 0.28, 1.12). Show Next at 480 ms. Never send this exercise to a real agent.
- [Sunrise](stills/r8/celebration.png). Start once when You’re set appears. Ease the existing lantern up over 360 ms and down by 1.05 seconds with smoothstep. Seven glints follow the reflection toward shore, starting at 360, 480, 580, 720, 890, 1020 and 1170 ms. Each follows a 680 ms squared sine pulse. Done works immediately and freezes the current frame for the notch flight. With reduced motion skip travel, growth, blinking, glints and the flight. Keep all input steps.

## Review files

[All round 8 stills](stills/r8/) include [Claude Code at 728 px](stills/r8/728-pasted.png) and [Codex at 1100 px](stills/r8/1100-pasted.png). Run `python3 build/test8.py` from this directory with Playwright and Chrome. It exercises keyboard input at 1100 px and click controls with reduced motion at 728 px. Run `python3 build/frames8.py` with Pillow for the three sheets. It samples animation times in a test copy. The sheets are staged frames, not a real-time video.

Use [First Light](../logo/app-icon.svg) at 64 px and up, [the small variant](../logo/app-icon-small.svg) at 16 and 32 px and [the template](../logo/menubar.svg) for the status item. [Size sheet](../logo/logo-sheet.png) and [artwork note](../logo/LICENSE-NOTE.md).

## Assets

- Host Grotesk Latin variable is the only bundled font. [SIL OFL 1.1](https://github.com/google/fonts/blob/main/ofl/hostgrotesk/OFL.txt) is included in the HTML.
- Codex, Claude Code, Gemini CLI, GitHub Copilot, OpenCode, Amp, Windsurf and Apple SVG path data matched [Lobe Icons](https://github.com/lobehub/lobe-icons) assets. Its [MIT notice](https://github.com/lobehub/lobe-icons/blob/master/LICENSE) is in the HTML. Brand rights remain separate.
- The supplied Cursor and Wispr Flow app PNGs have no verified open redistribution license. Check [Cursor’s brand guide](https://cursor.com/en-US/brand) and [Wispr’s media kit](https://wisprflow.ai/media-kit) before distribution or use installed app icons at runtime.
- The original First Light coast, sample recordings, interface glyphs, keyboard, Juniper illustration and standalone app icon are project artwork. No separate third-party license was identified. No project-wide license was assigned in this pass.
