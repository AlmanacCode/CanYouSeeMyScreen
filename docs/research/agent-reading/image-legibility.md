# Image legibility through the native CLI readers

Tested on Claude Code 2.1.352, Codex CLI 0.179.0 and Antigravity CLI 1.5.32. Each cell is one fresh read with two randomized strings at each of six sizes. The minimum is the smallest capital height where both strings were exact. Payload sizes come from decoding the client’s tool response. Antigravity’s ACP trace exposes the media type and omits the pixel dimensions.

| Reader | Original image | Payload size | Minimum px | Exact | Misread | Omitted |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| Sonnet 5.5 | 1920×1080 PNG | 1920×1080 | 8 | 12 | 0 | 0 |
| Sonnet 5.5 | 2560×1440 PNG | 2560×1440 | 8 | 12 | 0 | 0 |
| Sonnet 5.5 | 3024×1964 PNG | 2380×1546 | 10 | 11 | 1 | 0 |
| Sonnet 5.5 | 3840×2160 PNG | 2576×1449 | 8 | 12 | 0 | 0 |
| Sonnet 5.5 | 828×384 crop of 4K | 828×384 | 8 | 11 | 1 | 0 |
| Sonnet 5.5 | 1440×4200 PNG | 883×2575 | 8 | 12 | 0 | 0 |
| Sonnet 5.5 | 2560×1440 JPEG q88 | 2560×1440 | 8 | 12 | 0 | 0 |
| Opus 5.5 | 1920×1080 PNG | 1920×1080 | 8 | 12 | 0 | 0 |
| Opus 5.5 | 2560×1440 PNG | 2560×1440 | 8 | 12 | 0 | 0 |
| Opus 5.5 | 3024×1964 PNG | 2380×1546 | 8 | 12 | 0 | 0 |
| Opus 5.5 | 3840×2160 PNG | 2576×1449 | 12 | 8 | 0 | 4 |
| Opus 5.5 | 828×384 crop of 4K | 828×384 | 8 | 12 | 0 | 0 |
| Opus 5.5 | 1440×4200 PNG | 883×2575 | 8 | 12 | 0 | 0 |
| Opus 5.5 | 2560×1440 JPEG q88 | 2560×1440 | 8 | 12 | 0 | 0 |
| Astra 6.3 | 1920×1080 PNG | 1920×1080 | 10 | 11 | 1 | 0 |
| Astra 6.3 | 2560×1440 PNG | 2560×1440 | 8 | 12 | 0 | 0 |
| Astra 6.3 | 3024×1964 PNG | 3024×1964 | 10 | 10 | 2 | 0 |
| Astra 6.3 | 3840×2160 PNG | 3840×2160 | 8 | 12 | 0 | 0 |
| Astra 6.3 | 828×384 crop of 4K | 828×384 | 10 | 11 | 1 | 0 |
| Astra 6.3 | 1440×4200 PNG | 1440×4200 | 8 | 12 | 0 | 0 |
| Astra 6.3 | 2560×1440 JPEG q88 | 2560×1440 | 8 | 12 | 0 | 0 |
| Sol 6.2 | 1920×1080 PNG | 1920×1080 | 8 | 12 | 0 | 0 |
| Sol 6.2 | 2560×1440 PNG | 2560×1440 | 8 | 12 | 0 | 0 |
| Sol 6.2 | 3024×1964 PNG | 3024×1964 | 8 | 12 | 0 | 0 |
| Sol 6.2 | 3840×2160 PNG | 3840×2160 | 8 | 12 | 0 | 0 |
| Sol 6.2 | 828×384 crop of 4K | 828×384 | 8 | 11 | 1 | 0 |
| Sol 6.2 | 1440×4200 PNG | 1440×4200 | 8 | 12 | 0 | 0 |
| Sol 6.2 | 2560×1440 JPEG q88 | 2560×1440 | 10 | 8 | 4 | 0 |
| Neon High | 1920×1080 PNG | — | 10 | 10 | 2 | 0 |
| Neon High | 2560×1440 PNG | — | 8 | 10 | 2 | 0 |
| Neon High | 3024×1964 PNG | — | 18 | 8 | 4 | 0 |
| Neon High | 3840×2160 PNG | — | 14 | 8 | 4 | 0 |
| Neon High | 828×384 crop of 4K | — | 14 | 7 | 5 | 0 |
| Neon High | 1440×4200 PNG | — | 10 | 8 | 4 | 0 |
| Neon High | 2560×1440 JPEG q88 | — | 12 | 8 | 4 | 0 |

## Contact sheets and pointer occlusion

Tested. The 2×2 and 3×3 sheets use a 1920×1080 canvas and the same strings as the single frame. A confident error is an incorrect string marked sure. An omitted string is missing or explicitly marked unreadable. The paired crop adds the same box from two seconds before the pointer covered the code.

| Reader | Single exact | 2×2 exact / confident errors / omitted | 3×3 exact / confident errors / omitted | Occluded | Earlier crop paired |
| --- | ---: | --- | --- | --- | --- |
| Sonnet 5.5 | 12/12 | 11 / 0 / 0 | 7 / 0 / 0 | omitted | exact |
| Opus 5.5 | 12/12 | 10 / 0 / 0 | 4 / 0 / 2 | misread | exact |
| Astra 6.3 | 12/12 | 11 / 0 / 0 | 5 / 0 / 2 | omitted | exact |
| Sol 6.2 | 12/12 | 11 / 0 / 0 | 3 / 1 / 3 | omitted | exact |
| Neon High | 10/12 | 10 / 1 / 0 | 3 / 4 / 2 | omitted | exact |

## What to save

- **Native 1080p PNGs.** Both Claude readers passed 2560×1440 unchanged and returned 2576×1449 from the 4K input. The 1440×4200 image was reduced as well. This matches the documented 2576 px long edge and visual-token limit. [Claude Vision](https://platform.claude.com/docs/en/build-with-claude/vision)

- **Native crops for small or covered text.** Opus omitted four strings from the 4K frame and recovered all four from pixel-preserving crops. Sonnet, Astra and Sol got all 12 from the same 4K chart. The earlier panel in a clean pair restores pixels the pointer covered.

- **No shared 1920 px renderer ceiling.** Both Codex models returned 3840×2160 and 1440×4200 payloads at source size. That establishes a tested bound, with further model-side processing unobserved. The API documents model-family and detail-specific budgets. [OpenAI vision](https://developers.openai.com/api/docs/guides/images-vision)

- **Neon’s raster size is unreported.** The CLI accepts the 4K source but does not report what raster the model receives. Its transcription results measure legibility on this chart. Neon read 10 of 12 strings at 1080p and 1440p and 8 at 4K. The same-pixel 4K crop did not recover a symbol missed on the full frame, while the earlier unoccluded crop recovered the build code. These trials do not establish a fixed Antigravity CLI resize limit.

- **Use grids for choosing a moment.** Downscaling alone introduced wrong strings on every tested reader. The 2560×1440 JPEG q88 uses the same pixels and content as the PNG before compression. Retain PNG for exact text.

These are favorable charts with high contrast, a single font and sparse text. A separate read at each size prevents the model from reusing a string it read in a crop. The slower Neon runs retried timed-out chart reads with a 170-second limit. Those deadlines are specific to the image calibration.

[Generator](../../../experiments/harness/image_probe.py) · [Per-string rows](../../../experiments/image-legibility/results.jsonl)
