# Can You See My Screen? · Prototype review

[Play setup](../../index.html) in Chrome. Use Space for fn + control and Return for the hands-free lock. Click or drag the illustrated controls to try it with a pointer. All recordings, credentials, permissions, agent work and file actions are simulated. Settings last for this page session.

## Setup

- [Welcome](hello.png) keeps the night coast and privacy pill. The [app icon](app-icon.svg) is separate from every screen. [Size checks](logo-sheet.png) cover 16 to 512 px.
- [Microphone](mic1.png), [screen](screen.png) and [keyboard](keys3.png) each ask for one action. [Refusal](m_mic.png) leads to the switch in Settings.
- [Transcription](transc.png) defaults to Wispr in this installed-app example and offers Apple Speech. **Resolve the privacy copy before release.** [Wispr processes audio in the cloud](https://docs.wisprflow.ai/articles/3467817258-security-and-compliance-faq), so the requested welcome promise cannot apply to every choice.
- [Agents](agents.png) supplies the next exercise with the first explicitly selected agent. With untouched defaults it uses the first checked agent. With none checked it uses an example.
- [Try it](try.png) shows the lower-left keyboard corner. [Hold](held.png) to see the prompt, then release to [replay or scrub](yes.png).
- [Draw](draw.png) on the grid before circling [Juniper’s Subscribe button](use.png). The [trace](usetrace.png) fades before the release prompt. The [chosen agent](usecopied.png) opens, [receives the transcript and path](usepaste.png) and [enlarges the button](usedone.png).
- [Hands-free](lock0.png) moves one step at a time through lock, [release](locked.png) and [stop](lockdone.png). [Open at login](login.png) remains separate.
- [You’re set](set.png) stops at a muted sunrise. One 320 ms transform [moves the window into the notch](notch-frames.png). Reduced motion skips that transform.
- [The panel](tray.png) opens [Recordings](library.png) and [Settings](settings.png). On a [Mac without a notch](m_nonotch.png), a menu-bar button opens the [same panel](m_nonotchopen.png) without adding a permanent Dock item.
- Settings groups the shortcut and startup behavior under [General](settings.png). [Recording](recording.png), [Drawing](drawing.png), [Agents](connections.png) and [Storage](storage.png) have their own sections. Drawing has eight colors and a scratch area.
- More states cover [reopening](m_reopen.png), [empty recordings](m_empty.png), [revoked permission](m_lost.png) and [changing the shortcut](m_rebind.png).

## Implementation notes

Use a single snapshot layer for the window flight so the coast never redraws at decreasing resolutions. The destination depends on the active display’s cutout and safe area. Test external displays and Spaces. Validate fn detection and modifier releases on hardware. Keep the drawing layer time-based and verify its inclusion in screen capture without capturing the control overlay. Native permissions, speech engines, agents and actual clipboard contents were not exercised.

## Assets

- Host Grotesk Latin variable is the only bundled font. [SIL OFL 1.1](https://github.com/google/fonts/blob/main/ofl/hostgrotesk/OFL.txt) is included in the HTML.
- Codex, Claude Code, Gemini CLI, GitHub Copilot, OpenCode, Amp, Windsurf and Apple SVG path data matched [Lobe Icons](https://github.com/lobehub/lobe-icons) assets. Its [MIT notice](https://github.com/lobehub/lobe-icons/blob/master/LICENSE) is in the HTML. Brand rights remain separate.
- The supplied Cursor and Wispr Flow app PNGs have no verified open redistribution license. Check [Cursor’s brand guide](https://cursor.com/en-US/brand) and [Wispr’s media kit](https://wisprflow.ai/media-kit) before distribution or use installed app icons at runtime.
- The original First Light coast, sample recordings, interface glyphs, keyboard, Juniper illustration and standalone app icon are project artwork. No separate third-party license was identified. No project-wide license was assigned in this pass.
