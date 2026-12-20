# Opus probes: how Claude reads a recording

Evidence for [how-i-read.md](../../../docs/drafts/agent-reading/opus/how-i-read.md)
and [design.md](../../../docs/drafts/agent-reading/opus/design.md). Run every
command from this folder (`experiments/probes/opus`). It needs Python 3 with
Pillow and NumPy, FFmpeg, and the Xcode command-line tools (`swiftc`). Video,
audio and `runs/` are git-ignored; the Swift helpers `gen/speech` and
`cysms/ocr` are built on first use.

## What is kept

| Path | What it is |
|---|---|
| `textsize/` | the text-size probe: generator, answer keys, what I read back, scorer |
| `gen/make_recording.py` | makes a synthetic 46 s recording plus its hidden answer key |
| `cysms/` | the rough CLI prototype (`cysms.py`, `ocr.swift`, `bin/cysms`) |
| `readlog/r1base/` | the images I opened in my own ffmpeg-only baseline on r1, in order |
| `blind/keys/` | answer keys for the two blind recordings |
| `blind/prompt-B.md` | the brief the folder agents got (the video-only brief differs only in the `cysms` line) |
| `blind/seen/` | the README each folder agent was given |
| `blind/reports/` | each blind agent's final report |

## Text-size probe

Random codes drawn at 5–14 px on a 1920x1080 frame. The codes are random on
each run, so a rerun makes a new key.

```sh
cd textsize
mkdir -p big && python3 make.py . && python3 make.py big 3840 2160   # full.png, crops, key.json in each
mkdir -p h264 && ffmpeg -v error -y -loop 1 -i full.png -t 2 -r 30 \
  -c:v h264_videotoolbox -b:v 6M -pix_fmt yuv420p h264/v.mp4 \
  && ffmpeg -v error -y -ss 1 -i h264/v.mp4 -frames:v 1 h264/frame_from_h264.png && cp key.json h264/
# open each image in the agent, write what it reads as JSON in the key's shape, then:
python3 score.py key.json read_full.json
python3 score.py h264/key.json h264/read.json
python3 score.py big/key.json big/read.json
```

## Recordings

Same seed, same recording and key. `--vague` swaps in a voice that leans on
the screen ("this", "that number").

```sh
python3 gen/make_recording.py runs/r1 4711            # my own baseline
python3 gen/make_recording.py runs/r2 9133            # blind A and B (specific voice)
python3 gen/make_recording.py runs/r3 2207 --vague    # blind C and D (vague voice)
```

Each makes `runs/rN/recording/` (video and `raw/` data), `runs/rN/paste.txt`
and `runs/rN/_key.json`. Keep `_key.json` away from a blind reader. The keys
for r2 and r3 match `blind/keys/` exactly (checked on regeneration).

## Prototype CLI

```sh
cysms/bin/cysms prepare runs/r3/recording          # README.md, overview.png, data/, OCR index (about 8 s)
cysms/bin/cysms runs/r3/recording                  # print the timeline
cysms/bin/cysms look runs/r3/recording 17+21 1300,100,600,120
cysms/bin/cysms strip runs/r3/recording 20.2 20.8
cysms/bin/cysms find runs/r3/recording "Sync failed"
```

## Blind runs

For a video-only run, copy `runs/rN/recording/recording.mp4` alone into an
empty folder. For a folder run, copy the whole `runs/rN/recording/`, rename
`raw/` to `data/` (the app's name for it), run `prepare` on the copy, and
delete `look/`. Give a fresh agent `blind/prompt-B.md`, with the
user's words from `runs/rN/paste.txt` and the folder path. Score its answer
by hand against `blind/keys/rN.json`. Results are in how-i-read.md.

## Shared harness

The same prototype runs as a condition in the shared bench
(`experiments/conditions/opus`). From the repository root:

```sh
python3 experiments/harness/bench.py --agent claude:claude-opus-5-5 \
  --fixture pointed-button --condition experiments/conditions/opus \
  --timeout 300 --out "$(mktemp -d)"
```

On 2026-12-20 this scored **right** on `pointed-button` twice: 5 calls in 15.9 s, then 4 calls in 13.2 s after the 1920 px change.
