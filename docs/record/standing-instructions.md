# Standing instructions: how the owner wants this built

These are the rules the owner gave for how the work is done, as opposed to what
the product does (that is in [conclusions.md](conclusions.md)). Each rule
points to his message in [timeline.md](timeline.md). They apply to every agent
working on this repository until he changes them.

## The mandate

- **Build it to V1, autonomously.** "Keep improving the system till you feel
  that, okay, we have reached a good V1, not a V0, a V1. Till that time keep
  iterating." (T46)
- **The target is the prototype.** "This final mock is perfect. I want to get as
  close as possible to this." Getting there takes "a lot of iteration, a lot of
  testing, and a lot of actually clicking around, seeing the settings and all of
  those things". (T46)
- **Permission.** "You are allowed to deploy whatever and you are allowed to
  push whatever." The repository is greenfield with no users: "you can do
  whatever you want". (T46)
- **The repository stays private** until he decides to open-source it. (T46)
- **Success means** "everything works here", the code is the best quality, and
  it is "extremely extremely fast". (T46)

## Quality bar

- **Exceed polished products, not just open-source ones.** "Open-source
  products usually are shitty… Our goal is to far exceed even the polished
  products. I want to exceed Wispr Flow." This applies to efficiency, looks and
  aesthetics. (T21)
- **"Impress me."** Generic, safe design is a failure: "It feels generic. It
  feels bullshit." (T22) The user should feel "Oh my god, this is amazing."
  (T19)
- **Design for an "Apple-like dumb user"**, like Wispr Flow. That includes the
  developer tools. (T17)

## Design rules

- **Utility first, beauty second.** "You have been swept up by your own art
  instead of thinking about utility." (T25)
- **"Just tell me what to do."** Instructions are literal: "Press this and
  this, then read this, say this." Write for people who do not know their
  keyboard. (T25, T32)
- **Wording is clear, clean and human.** No jokes, no tacky call puns, no clever
  titles. "Clear, somewhat fun, but not this much." (T21, T25)
- **One action per screen. No success screens.** No two clicks where one will
  do. (T25, T34)
- **Show; don't flex.** Teach what the person needs (how to start, how to
  stop), not the clever details ("we don't need to flex the fact that the line
  fades"). (T46)
- **Practice must be practical.** Lessons use tasks people will really do,
  inside the app's own window, never on top of their own wallpaper. (T23, T25)
- **Do not overengineer.** Example: the library is "just a beautiful way to see
  the things". (T15, T18)
- **Consistency.** One font family. Square-cornered buttons everywhere. One key
  drawing everywhere. Shared components. (T30, T42, T46)
- **Motion** must be fast and smooth, and "perfect". (T29, T46) The
  coordinator's working rules for motion are one continuous path, no
  cross-dissolves and no two states overlapping. They come from the owner's
  earlier work, not from this conversation; keep them.
- **Changing what he approved.** When he says something is great, change it only
  if it clearly gets better. When he names a fix, fix exactly that. "No need to
  change it except for stuff that I'm telling you." (T42)

## Engineering rules

- **Swift**, following Swift best practice. Use whatever makes it extremely
  fast. Study what macOS offers underneath. (T21, T46)
- **Extremely fast everywhere**: the copy on release, CLI start-up, processing
  and download size. (T13, T17, T46)
- **Product-like organisation**, with shared components reused "across the
  board". (T46)
- **Fully local.** Recordings stay on the Mac. Say so plainly. (T19, T20)
- **Open to more engines and agents.** Transcription and agent installs sit
  behind clean seams, "so that it's clear for other stuff to be added". (T21)
- **Prove the agent side with agents.** The CLI and the skill are an
  experiment: try rival designs with different models on real recordings, and
  keep what they use best. Models differ; some (Astra) may read the video
  natively and choose to. (T46)
- **Study how agents really work before fixing the CLI.** What tools each kind
  of agent has, what it can and cannot do, and what makes it fastest. Then make
  "a really elegant CLI" and save whatever that needs. (T51)
- **Measure what matters to agents**: tokens, which models accept which media,
  and pass-by-reference versus pass-by-value. (T5)

## Using models and agents

- **"Swarm the fuck out of it."** Run many agents in parallel. (T46)
- **Astra (GPT-6.3 Astra)** at **medium** reasoning, for code and animations.
  - "Astra is great at code. The only thing is that it needs to be pushed."
  - Tell it that it is capable of much more, and give it a concrete task
    ("Hey, do this").
  - Expect it not to finish fully: coordinate and push it again.
  - For animations, give it one precise task ("make this animation perfect")
    and it will do it extremely well.

  (T46)
- **Neon (Gemini Neon)** for finding inefficiencies and improving code
  structure. (T46)
- **Fable (Claude Fable)** led the design. The owner moved design to it when
  Astra's designs failed (T23, T24). Later he sent specific redesigns back to
  Astra (T30, T34). Choose by results.
- **Wording.** He once said Astra or Neon "would do much better wording" than
  Fable's call-themed copy. (T25)

## Keeping records

- **Keep a notes folder in the repository and maintain it**: everything that
  happens, the quirks found, and drafts with a structure. (T46) That is the
  `docs/` folder: `record/`, `decisions/`, `drafts/`, `research/` and `quirks/`.
- **Later statements replace earlier ones.** When he changes his mind, update
  the conclusions; do not keep two versions. (docs/README.md; T46 asked for "the
  final conclusions".)

## Working with him

- **When he is "just talking", do not change things yet.** "You don't need to
  change the HTML now. I'm just talking right now." (T30)
- **Show the thing, not a summary.** "Just show me the HTML." (T45)
- **Do not speak for him.** An answer was once posted under his name in a
  sub-agent thread, and he objected ("I did not do that"). Mark clearly what is
  the coordinator's call and what is his. (T45)
- **Bring him only real decisions.** "The screens that do not exist yet, you
  will need to design those… I don't think that I need to be involved." Mock
  them so he can see them. (T31)
- **Keep going.** When he asks for the plan mid-run, give it without stopping
  the work: "keep going". (T47–T49)
- **Permissions and his keyboard.** macOS will not let an agent grant
  microphone, screen recording or input-monitoring access; he has to click
  those on the first real build. Test the system-wide shortcut with the real
  **fn + control** on his Mac, without asking or warning first, even though
  Wispr Flow uses those keys there: "Just do it." (T50)
- **Privacy in this repository.** Keep his name, email address and home-folder
  paths out of every file. Write paths as `~/`. (docs/README.md)
