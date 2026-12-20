# Conclusions: what stands today

These are the decisions in force at the end of the design conversation on
2026-12-20. Build from this page. Each line points to the owner's message in
[timeline.md](timeline.md) (T1–T49) that settles it. When he changed his mind,
only the final position is given here, with the earlier entries listed so you
can see the path.

Three labels are used:

- **Decided:** the owner said it, or approved it when it was shown to him.
- **Proposed:** an agent decided or suggested it and the owner did not object,
  but he never clearly agreed either. Build it. If it turns out wrong, it is
  cheap to change.
- **Open:** not settled. See "Open questions" at the end.

The playable prototype is at `design/prototype/index.html`. In T46 the owner
called it "perfect" and said the app should get "as close as possible to
this". Where this page and the prototype disagree, this page wins; each such
difference is listed under "Where the prototype does not match yet".

---

## 1. What the product is

**Decided.** "Can You See My Screen?" is a native Mac app.
- Hold a shortcut: the screen and your voice are recorded while you hold.
- You can draw on the screen while holding.
- Tap space while holding to lock the recording hands-free.
- Let go (or stop the locked recording): the transcript and a pointer to the
  recording are on the clipboard at once, ready to paste into any coding agent.
- A command-line tool and an agent skill let agents look into the recording.
  (T1, T12, T13, T16, T17)

**Decided.** The video is the core and drawing is a hint. Drawings point at
what matters, but the recording itself carries the request. The CLI and the
whole design are built around the video, not around drawings. (T8, T19)

**Decided.** It must work for the human and for the agent equally: "The UX is
not just for the human but also for the agent." (T5)

**Decided.** The quality bar is above polished paid products. "I want to
exceed Wispr Flow. We are actually reinventing this genre." It must be the best
on efficiency, looks and aesthetics. (T21)

## 2. Name, repository, licence

- **Decided.** The name is **Can You See My Screen?**, with the question mark.
  He knows it is long and accepts that. (T19, T20)
- **Decided.** The CLI is called `cysms` and the skill `see-my-screen`. He said
  "the skill and names seem fine" (heard as "scale"). (T31)
- **Decided.** The repository is on GitHub under AlmanacCode, **private for
  now**, and will be open-sourced later. (T17, T30, T46)
- **Open.** The project's own licence has not been chosen.

## 3. The shortcut and the recording

- **Decided.** The default shortcut is **fn + control**, held. It starts
  immediately, with no countdown and no picker. (T12, T31)
- **Decided.** The shortcut can be changed in Settings ("Change the shortcut",
  approved). (T31, T34)
- **Decided.** Hold = record. Draw while holding. **Space while holding locks**
  hands-free recording. Pressing the shortcut again stops a locked recording.
  (T12, T29, T46)
- **Decided.** Recording **follows the display under the pointer**. With
  several monitors or Spaces it moves with the pointer, and the indicator moves
  to that display. It must be "extremely extremely smooth". Recording all
  displays at once is not supported now; it may become a setting later.
  (T19, T31)
- **Decided.** Copying happens **immediately** on release. (T13)
- **Decided.** Resolution choices are 720p and 1080p, and frame rate is a
  setting. The prototype has 720p/1080p and 15/30/60 fps, with 1080p and
  30 fps as defaults. The defaults are the prototype's; he approved that
  screen as "perfect". (T16, T17, T27)
- **Proposed.** The notch pill, the panel and the drawing controls do not
  appear in the recorded video, but the drawings do. (Agent proposal at
  T13/T14; never contradicted.)
- **Proposed.** Clicks may be lightly emphasised in the video. He called this
  nice but "maybe even that is not required". (T2)
- **Open.** Whether system audio is recorded as well as the microphone.

## 4. Showing that it is recording: the notch

- **Decided.** The app lives in the **notch**. While recording, the notch shows
  a **red dot**, a **waveform** of your voice, and a **lock** when hands-free.
  He liked all three. (T12, T13)
- **Decided.** When the recording is copied, the notch shows "Copied"; he
  called the copied moment "amazing". (T29)
- **Decided.** **Click the notch** to open a small panel with recent
  recordings, Recordings (the library) and Settings. This is how settings are
  reached. (T27, T29)
- **Decided.** **No Dock icon by default**, like Raycast. "Show in Dock" is a
  setting, off by default. (T28, T29)
- **Decided.** Ask to **open at login**. It is its own last setup step, and also
  a setting. (T28, T29, T46)
- **Proposed.** On a **Mac without a notch** (or an external display), a
  menu-bar button opens the same panel, and the pill drops from the top of the
  screen while recording. He wondered about the Dock instead; Astra chose the
  menu bar. He has not ruled. (T34)
- **Decided.** **Nudges:** brief, well-designed tips from the notch that teach
  use or ask for missing access. We still need rules for when they appear and
  a list of them. (T14)
- **Proposed.** The nudge rules, from Wispr Flow's founder's approach:
  - at most one teaching nudge per recording, about three seconds long;
  - never while drawing;
  - retired once the person has used the feature, and dropped after being
    ignored twice;
  - permission problems stay until fixed.

  (Agent proposal after T14.)
- **Open.** Whether the indicator can be dragged out of the notch. (T13 asked;
  agent proposed drag-to-edge; no answer.)

## 5. What lands on the clipboard

- **Decided.** One format for every agent and model. The app cannot know the
  model, so it does not try. It must paste well into T3 Code, other agent apps
  and a plain terminal. (T13)
- **Decided.** The paste is **your transcript, followed by a line saying a
  screen recording is attached, with its path in the text**. In his words:
  "the transcript is there and then the screen recording is there, like a
  screen path is attached in the text itself". It should read like "I attached
  a screen capture here" plus the path. (T16, T17)
- **Decided.** Drawing timestamps are **not** listed in the paste. The agent
  finds them with the CLI. (T17)
- **Decided.** A bare "Open this file" pointer is not enough on its own. (T15)
- **Decided.** In the real-task lesson, "Copied" shows "the same block we had
  before": the transcript line plus a screen-recording chip with its duration.
  (T46)
- **Decided.** The paste is only what the user would say: the transcript, then
  "Here's my screen recording" and the path. **No instructions to the agent in
  the paste**; those live in the skill. (T51)
- **Proposed.** The path in the paste points to the **recording's folder**, not
  to the video file. (Round 4, which he then reviewed without objection. The
  agent study in section 8 may change this.)
- **Open.** Whether to also put a file reference on the clipboard for apps
  that accept attachments.

## 6. What is saved on disk

- **Decided.** Each recording is a **folder** holding everything, "neatly laid
  out": the video, the audio, the transcript and whatever the agent needs
  (frames, grids). Deleting a recording deletes the whole folder. (T17, T29)
- **Decided.** Recordings are kept in `~/Movies/CanYouSeeMyScreen/`. (T51)
- **Decided.** What exactly is saved in each folder follows from the agent
  study in section 8, with storage in mind. The coordinator's first list
  (README.md, frames, crops, video, transcript, JSON) was not accepted as it
  stood. (T51)
- **Decided.** Everything is **local**. Recordings never leave the Mac unless
  the user sends them. (T19, T20)
- **Decided.** **Auto-delete** is a setting, **off by default** ("Never"). The
  choices run from 1 day to never; the prototype offers Never, 1 day, 7 days and
  30 days. (T17, T27)
- **Decided.** Storage use is easy to see, and recordings are easy to clear.
  (T17, T27)
- **Proposed.** Project names stay out of file paths. The agent proposed this
  (T18 context); he said not to build a project system at all.

## 7. Transcription

- **Decided.** Transcription sits behind one interface so engines can be added.
  It must work with or without Wispr Flow. (T21)
- **Decided.** **Apple's on-device transcription** is supported out of the box.
  (T21)
- **Decided.** **Wispr Flow** is used through the user's **installed app**, with
  no API key. Read the shortcut the user has set in Wispr, and start Wispr
  (perhaps hands-free) while recording. He believes this is
  "reverse-engineerable". It is unproven. (T5, T31)
  - Found so far: Wispr keeps its shortcuts in a plain local file,
    `~/Library/Application Support/Wispr Flow/config.json`. On the owner's Mac,
    fn is dictation, fn + space is a mode called `popo`, and **fn + control is
    taken by a mode called `lens`**.
  - Not proven: driving Wispr this way, or getting its text back.
- **Decided, and repeated on 2026-12-20.** The coordinator had put Apple
  on-device in as the default after a study said Wispr gives no text back. The
  owner: "how many times do I have to say WISPR is the default AND IT IS
  INSTALLED. Figure out a way. It should be probably easy." Wispr Flow is the
  default; making it work is the task.
- **Decided.** Setup has a transcription step. It detects Wispr Flow and offers
  Wispr Flow or Apple. **When Wispr Flow is installed, it is the default.**
  (T27, T34; this replaces the agent's earlier "Apple is the default".)
- **Decided.** Superwhisper is **not** supported now, and the docs say so
  plainly. It may come later. (T21)
- **Proposed (privacy).** Wispr Flow processes audio in the cloud, so
  "Everything stays on this Mac" is not wholly true when Wispr is chosen. The
  coordinator decided that the Wispr option says so ("Sends audio to Wispr for
  transcription. Your screen stays on this Mac."). The owner has not seen or
  approved this. **Open:** see question 2.

## 8. Agents: the CLI and the skill

- **Decided.** A small **CLI** and a **skill** ship with the app. The skill
  teaches agents to use the CLI. (T10, T15, T16, T17)
- **Decided.** Both are installed **from the app during setup** ("Connect your
  agents"), not as a separate install. That step says it installs the CLI and a
  skill, and links to the skill. (T17, T20, T27)
- **Decided.** Several agents can be chosen at once. Offer every agent we know
  how to install for, shown with their **real, coloured logos**, not black and
  white. (T27, T29)
- **Decided.** Skill install locations reuse Vercel's skills registry
  (`vercel-labs/skills`), which knows where each agent keeps its skills. (T19)
- **Decided.** The CLI must be **extremely fast**: fast start-up, efficient
  processing and a small download. It is written in Swift. (T16, T17, T21)
- **Decided.** It serves **agents that can read images**. Agents that read only
  text are out of reach. Some agents also take audio or video natively; those
  may choose to read the video directly. (T7, T16, T46)
- **Decided.** What the CLI must make easy (T17, T19):
  - a sample of frames across a time range in **one image** (a grid);
  - one exact frame at a time;
  - a short range at higher density;
  - the audio and the transcript.
- **Decided.** The command set is to be found **by experiment across models**.
  Hand rival designs to different agents with real recordings and keep what
  they use best. Design for "what is most convenient for yourself, and for
  image-only models". (T19, T46)
- **Decided.** Before the CLI is fixed, **study how agents really operate**:
  which tools and abilities each kind has, what is hard for them, and which
  files and convenience tools let them reach conclusions fastest. Be
  opinionated and hand them the likely things ready-made, but leave room for
  what they need to fetch themselves. The whole video matters, not only the
  drawings. The work is in `docs/research/agent-reading/`. (T51)
- **Decided.** As far as the owner knows, only GPT-6.3 Astra in Codex can
  watch video; no other model can. (T51) Check this by test.
- **Open.** Whether the CLI is also installable with `brew install`. (T16
  asked; not answered.)

## 9. Setup (onboarding): the final order

**Decided.** Onboarding happens **in the app's own setup window**, so the
user's wallpaper never matters. Permissions come first, then the lessons
(T22, T23). Final order (T25, T27, T29, T34, T46):

| # | Screen | What it says and does |
|---|---|---|
| 0 | **Welcome** | "Can you see my screen?". Subtitle: "Walk your agent through what's on your screen." (his own line in T27, though he also said "we need to think of a much better subtitle"; he did not object to it in T29). Start. A lock and "Everything stays on this Mac." in its own pill. No "No account", no "Open source". |
| 1 | **Allow microphone** | One sentence, "Allow microphone", the system prompt, then straight on. |
| 2 | **Allow screen recording** | "This records your screen while you hold the shortcut and at no other time." and "Open System Settings". No picture of the switch. |
| 3 | **Allow the keyboard shortcut** | One sentence and "Open System Settings". **No keyboard picture here.** |
| 4 | **Choose transcription** | Only when Wispr Flow is installed. Wispr Flow (default) or Apple. |
| 5 | **Connect your agents** | Tick any number. Installs the CLI and the skill. Link to the skill. |
| 6 | **Try it** | The **keyboard is the main thing**: "Hold fn control", then "Say 'Can you see my screen?'", then "Let go". Then **your first recording** plays back, so it is obvious the screen was recorded too. |
| 7 | **Draw while you record** | "Hold this". Once held, a **dotted line** appears to trace roughly. After a few seconds, "Okay, stop", and the clip is shown. Show how to stop. Do not show off the fading line. |
| 8 | **Try it with your agent** | The real task: a practice coffee site ("Juniper") with a small green Subscribe button. At first only the site and "Hold this to start recording", with **no guide circle**. Once the keys are held, the guide appears with "Circle the Subscribe button", then the line to say ("Make this button bigger"), then let go. "Copied". Then a **small chat box** for the first agent chosen in step 5, with a blinking cursor: the person presses **command V**, then **Enter**, themselves, and the button grows. (T46, T51) |
| 9 | **Record hands-free** | Short form: hold fn control and tap space; let go and it keeps recording; press fn control again to stop. |
| 10 | **Open at login?** | Its own screen. |
| 11 | **You're set.** | The shortcut drawn as real keys. Done. Then the window flies **into the notch** in one fast, smooth, Genie-like motion. The notch then says where the app lives. |

Rules that hold across setup:

- **One action per screen.** One click per permission. **No success screens.**
  (T25)
- A step counter ("n of N"). (T25)
- Wording is "**just tell me what to do**": "Hold these keys. Read this. Let go."
  (T25)
- The keys are called **fn** and **control**, as printed on the keys, never
  "function". (T32, T34; T32's "always say function" was replaced by T34.)
- Keys are **drawn as keys**: the bottom-left corner of a Mac keyboard,
  showing where fn and control sit. (T32, T33, T34)
- Show how to stop, every time. (T46)
- If macOS needs the app reopened after the screen-recording switch, setup
  resumes at the next step. (T31; a "Reopen" screen exists.)
- **Screens that are still needed** (mocked in the prototype, approved where
  noted):
  - microphone refused;
  - reopen after screen recording;
  - no recordings yet;
  - Mac without a notch;
  - permission switched off later (approved, T34);
  - change the shortcut (approved, T34).

## 10. The library (Recordings)

- **Decided.** "Just a beautiful way to see the things", with no project
  system and no clever naming. "Don't overengineer it." Organised as
  beautifully as Google Photos. (T17, T18)
- **Decided.** Based on Astra's simpler library, in the **black Recordings
  design** he liked best. (T25, T41)
- **Decided.** Sort by **newest** or **largest**, with the size shown on each
  recording. (T27)
- **Decided.** Open a recording to play it or copy it again. Delete removes the
  folder. (T29; prototype)
- **Open.** Thumbnails "based on the drawings": he said the chosen frames were
  "perfect" but "need to be based on the drawings, maybe". It is not clear what
  he meant. (T27)

## 11. Settings

**Decided.** Utility first, beauty second. Simple, gorgeous and
self-explanatory. (T16, T25) The sectioned design from round 6 is approved
(T43, T46):

- **General:**
  - the shortcut (shown as keys, with Change);
  - Open at login (on in the prototype; he set no default);
  - Show in Dock, off.
- **Recording:**
  - microphone;
  - transcription (Wispr Flow or Apple);
  - resolution (720p or 1080p);
  - frame rate.
- **Drawing:**
  - line colour, from about eight colours at one muted saturation (red among
    them); the **default is twilight blue**;
  - a scratch area to try it.

  (T42)
- **Agents:** install for several agents, with real logos.
- **Storage:**
  - space used and the number of recordings;
  - Show in Finder;
  - Delete after (Never by default);
  - Delete all.

## 12. Visual design

- **Decided: surfaces.** The **black Recordings window** is the design language
  for the whole app: near-black surfaces, white text, muted grey controls.
  (T41)
- **Decided: backdrop.** Behind setup is the **"First Light" night coast with
  the lighthouse**, "exactly as it is" (T42).
  - The sky moves from night towards a **soft, less saturated sunrise** as
    setup goes on ("walk to the sunrise moment"), not to a bright day.
  - It must not be distracting behind the key lessons.
  - Earlier, T37 said "keep the dark theme throughout, no sunlight". T42
    replaced that.
- **Decided: accent colour.** **Twilight blue** is the accent, used lightly and
  kept modern. Twilight blue and browns are his favourite colours, but "don't
  over-index". No red in "Your first recording". (T38, T39, T42)
- **Decided: recording red.** The notch's recording dot is **red**. He liked it
  (T13), and "no red" in T42 was about the first-recording screen. The
  prototype uses `#FF4B33`.
- **Decided: buttons.** Every button has **square corners** ("every button as a
  square… no circular things"), consistently, everywhere. (T42)
- **Decided: keys.** Keys look like **real keys**, flat and not skeuomorphic,
  in the style of Fable's bottom-left keyboard corner. The space bar looks like
  a space bar and is labelled "space". Use the same key drawing everywhere a
  key appears. (T34, T36, T42)
- **Decided: font.** One family everywhere, taken from the Almanac app. That
  is **Host Grotesk** (SIL Open Font License); the name and licence were
  checked by the coordinator and Astra. JetBrains Mono may be used for paths and
  code. (T30)
- **Decided: logo.** For now, the logo is **the lighthouse from the night
  backdrop**, as cropped in the image the owner sent: a white tower, a lit
  lantern with a beam, the keeper's house with lit windows, stars. "This is a
  great logo… for now while we try to find the logo." (T46)
  - Earlier rejections: Astra's eye with a purple palette (T22); Fable's
    question mark (T25); a separately drawn lighthouse logo (T35, T36).
  - In T36 he said there is **no logo on the pages**; it is "just for the app
    icon". T46 did not reverse that, so it is used as the app icon and the
    menu-bar glyph only.
- **Decided: no purple, nothing generic.** (T22)
- **Decided: motion.** The window-into-notch animation is "Genie-like", fast and
  much smoother. (T27, T29, T34)
- **Decided: the practice agent.** The agent window in the real-task lesson is
  better designed, and Juniper is separate from it. (T27, T40, T44)

## 13. Privacy wording

- **Decided.** The welcome screen says **"Everything stays on this Mac."**, with
  a lock, in its own distinct pill. No "No account". (T20, T25, T27, T29)
- **Decided.** The local promise is made before any permission is asked. (T19)

## 14. README and launch

- **Decided.** An excellent README in clear, human language: why it exists and
  what problem it solves, with demo videos. It shows the engineering ("flex"),
  maybe compares with Wispr Flow ("it is the audio thing"), and makes it easy
  for agents to install. (T17, T21)
- **Decided.** The language everywhere must be much clearer and more human than
  the drafts. (T21, T25)
- **Proposed.** README claims about speed (latency, CPU, memory, battery, CLI
  start-up, tokens) are made only once they are measured. (Agent, after T21.)

## 15. Engineering

**Decided** (T16, T21, T46):
- Swift, following Swift best practice.
- "Extremely fast" everywhere: release-to-clipboard, the CLI, the processing.
- Product-like organisation. Shared components, reused across the app.
- Study what macOS offers underneath.
- Work towards a real **V1**, not a V0, and keep iterating until it is reached.

What V1 means: it works exactly like the prototype, clicked through for real.
That includes setup, every setting and every failure state, and the CLI and
skill tried with real recordings on several agents.

---

## Where the prototype does not match yet

The prototype was being edited (round 7) when this page was written. Check
these against it.

1. **Screen-recording sentence.** The prototype says "This lets you record your
   screen with the shortcut." The owner asked for "This records your screen
   while you hold the shortcut and at no other time." (T29)
2. **Wispr Flow clash screen.** The prototype has a "Wispr Flow already uses
   these keys" screen offering "Use control + option". This came from an agent;
   the owner never asked for it. He kept fn + control and wants Wispr started
   alongside (T31). See question 1.
3. **The bridge into the real task.** The prototype titles it "Try it with
   ⟨agent⟩". The owner's wording was "Okay, last thing", then "Let's try it in
   a real setting". He then noted that hands-free comes after it, so it is not
   the last thing. (T46)
4. **The draw lesson** should say "Okay, stop" after a few seconds of tracing
   and show the clip. Check that it does. (T46)

## Open questions for the owner

1. **fn + control and Wispr Flow.**
   - On his Mac, Wispr already uses fn + control (its `lens` mode). Pressing it
     may trigger both apps. He wants fn + control kept, with Wispr started
     alongside.
   - Is that still the plan if Wispr cannot be driven that way?
   - Should setup show a clash screen at all?
2. **Privacy promise with Wispr Flow.** Wispr sends audio to its servers.
   Wispr is the default when installed, and the welcome screen says
   "Everything stays on this Mac."
   - Is a note on the Wispr option enough?
   - Should the welcome line change, or should Apple be the default?
3. **What he objected to in T45** ("I did not do that"). The coordinator assumed
   it was the backdrop answer posted under his name. Confirm, and confirm the
   backdrop rule in section 12.
4. **Logo placement.** The lighthouse crop is the app icon and menu-bar glyph.
   Should it also appear on any screen (welcome, notch panel, settings)? T36
   said no; T46 called it "the logo".
5. **Twilight and brown.** How far should twilight blue and brown go beyond the
   accent and the drawing default, given the black surfaces?
6. **Mac without a notch:** a menu-bar button (current) or a Dock icon?
7. **The paste:** whether to add a file reference to the clipboard as well.
   (The words were settled in T51.)
8. **Library thumbnails "based on the drawings":** what did he mean?
9. **Moving the notch indicator** out of the notch: wanted or not?
10. **System audio:** record it or not?
11. **`brew install`** for the CLI, as well as installing from the app?
12. **The project's licence** for when it is open-sourced.
13. **Nudges:** are the proposed rules right, and which nudges come first?

## Added 2026-12-20, after the record was written

- **One colour for recording and drawing.** The owner: "Colour of recording should be the same as drawing." The recording dot, sound wave, held keys, rings, pill glow and the menu-bar icon while recording all take the chosen drawing colour (default Twilight blue `#7099D5`), everywhere, not only in lessons. There is no separate recording red. This replaces the earlier rule that annotation colour was independent of the live recording indicator. Prototype changed in round 8a (`#display{--rec:var(--draw)}`); round 8 before the change is `design/prototype/build/index.r8.html`.
