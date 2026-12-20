# V1 checks

V1 is done when every check below passes on the installed app. Each check can
fail. A check passes only with its evidence saved under `docs/verification/`
(a measurement file, a screenshot pair or a trial result). "It looked fine" is
not evidence.

Numbers marked *provisional* are tightened or loosened once, with the reason
written here, when the first real measurement arrives. They are not moved to
make a failing build pass.

## It records, every time

1. **55 recordings in a row, zero failures**, from the signed app bundle: 50
   of 2 to 5 seconds and 5 of 60 seconds. Each movie decodes and has sound.
2. **A real `fn` + `control` press** starts, locks with Space, and stops, on
   the built-in keyboard and on one external keyboard. Space types nothing.
3. **Any other key during the hold cancels** and leaves no folder.
4. **The first word is there.** A click played at the moment of the press is
   in the saved sound within 70 ms, 10 runs of 10. *Provisional; depends on
   the microphone warm-up decision.*
5. **The first frame shows the screen as it was at the press,** 10 of 10.
6. **Moving the pointer to another display** moves the recording and the pill,
   with no frame showing two pills.
7. **A full disk, a refused microphone, a permission switched off mid-run and
   a closed lid** each end with a clear message and no broken file.

## It is fast

8. **Keys down to pill visible:** median 35 ms or less, worst 60 ms, over 20
   real presses. *Provisional.*
9. **Release to path on the clipboard:** median 250 ms or less, 95th
   percentile 500 ms, for recordings up to 30 seconds, over 20 runs.
   *Provisional; depends on the transcription engine.*
10. **Idle cost:** under 0.5% of one core and no microphone or screen
    indicator when not recording, measured over 10 minutes.
11. **Recording never stalls the interface:** main-thread gaps stay under
    17 ms during a 60-second recording.
12. **`cysms` with no arguments prints in under 20 ms.**

## It looks like the prototype

13. **Every prototype state has a native twin.** For each state in
    `design/prototype/stills/`, a native screenshot at the same size sits
    beside it and has been reviewed by the coordinator. No state is missing.
14. **Colours match:** every sampled token is the same sRGB value as the
    prototype.
15. **Every motion, on a quiet Mac, misses zero frames** over 20 runs: tray
    open, tray close, recording start, lock, Copied, display move, flight into
    the notch, ink.
16. **Reduce Motion** replaces each motion with a cut or a fade and nothing
    else changes.
17. **No Dock icon** by default; the notch (or the menu bar on a Mac without
    one) opens everything.

## Setup and Settings work

18. **Setup from a clean state** (permissions reset) finishes with one click
    per permission, including the reopen after Screen Recording.
19. **Each lesson reacts to the real keys and the real pointer,** not to
    clicks on drawn keys.
20. **Every Settings control changes behaviour and survives a relaunch:**
    shortcut, drawing colour, transcription, agents, open at login, where
    recordings go.
21. **Open at login** works after a restart.

## Agents can read it

22. **On the eight test recordings, each of Claude Code (Opus, Sonnet) and
    Codex (Astra, Sol) gets at least 7 of 8 right,** three runs each, with the
    skill installed. *Provisional until the comparison reports.*
23. **No confident wrong answer** on those runs: a wrong reading of text or of
    which moment a sentence refers to counts as a failure of the whole check.
24. **Zero approval clicks.** No run needs the person to approve a command.
25. **The paste alone is enough:** given only the three pasted lines, with the
    skill installed, the agent opens the recording without being told how.
26. **Without the skill,** the agent still gets at least 6 of 8.
    *Provisional.*
27. **A real recording made with the app** (not a scripted one) of "make this
    button bigger" ends with the right button changed, on Claude Code and on
    Codex.

## The code is worth opening

28. **Swift 6 strict concurrency, zero warnings.**
29. **No colour, font size or component defined outside `Coast`.**
30. **Nothing depends on `spikes/`,** and the spikes that were absorbed are
    deleted.
31. **A second reviewer model finds no unanswered correctness finding.**
32. **Every bundled font and asset has its licence file in the app.**

## It installs

33. **A notarised DMG installs and runs on a Mac that has never seen it.**
34. **An update keeps every permission.**
