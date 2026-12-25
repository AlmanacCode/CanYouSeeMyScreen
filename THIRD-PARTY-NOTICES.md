# Third-Party Notices and Asset Licences

This file lists every font, icon, and artwork asset bundled in Can You See My Screen, where it came from, its licence, and where the app uses it. Full licence texts are shipped inside the app bundle at `Contents/Resources/Licenses/`.

## Assets with unverified redistribution or trademark rights

The following bundled icons require owner action (written permission or replacement) before public redistribution:

| Asset | What it is | Source | Issue | Where used |
| --- | --- | --- | --- | --- |
| `Sources/Coast/Assets/agents2.png` | Cursor app icon | Supplied PNG from prototype | No verified open redistribution licence; proprietary brand artwork. | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/voice0.png` | Wispr Flow app icon | Supplied PNG from prototype | No verified open redistribution licence; proprietary brand artwork. | Setup (Choose transcription) |
| `Sources/Coast/Assets/agents1.png` | Claude Code (Anthropic) logo | Rasterised from Lobe Icons SVG (MIT) | SVG file is MIT, but Anthropic trademark guidelines require prior written approval for logo use. | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents3.png` | Gemini CLI (Google) logo | Rasterised from Lobe Icons SVG (MIT) | SVG file is MIT, but Google brand guidelines require prior written approval for logo use. | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/voice1.png` | Apple logo | Rasterised from Lobe Icons SVG (MIT) | SVG file is MIT, but Apple trademark guidelines prohibit third-party apps from using the Apple logo. | Setup (Choose transcription, Apple Speech row) |
| `Sources/Coast/Assets/agents0.png` | Codex (OpenAI) logo | Rasterised from Lobe Icons SVG (MIT) | SVG file is MIT; OpenAI trademark permission for third-party bundling is not verified. | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents6.png` | Amp logo | Rasterised from Lobe Icons SVG (MIT) | SVG file is MIT; Sourcegraph/Amp trademark permission for third-party bundling is not verified. | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents7.png` | Windsurf logo | Rasterised from Lobe Icons SVG (MIT) | SVG file is MIT; Windsurf/Codeium trademark permission for third-party bundling is not verified. | Setup (Connect your agents, practice chat) and Settings (Agents) |

## Third-party assets

| Asset | What it is | Source | Licence | Bundled licence file | Where used |
| --- | --- | --- | --- | --- | --- |
| `Sources/Coast/Assets/Host.ttf` | Host Grotesk Latin variable font | Element Type / Google Fonts (`https://github.com/Element-Type/HostGrotesk`) | SIL Open Font License 1.1 (no Reserved Font Name) | `Contents/Resources/Licenses/HostGrotesk-OFL-1.1.txt` | Registered at launch in `Sources/Coast/Coast.swift` for all UI text |
| `Sources/Coast/Assets/agents0.png` | Codex icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); trademark rights belong to OpenAI (unverified) | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents1.png` | Claude Code icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); trademark rights belong to Anthropic (approval required) | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents2.png` | Cursor icon | Supplied app icon PNG (`design/prototype/index.html`) | Unverified — no open redistribution licence; trademark rights belong to Anysphere | — | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents3.png` | Gemini CLI icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); trademark rights belong to Google (approval required) | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents4.png` | GitHub Copilot icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); GitHub brand guidelines allow "works with" use subject to brand terms | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents5.png` | OpenCode icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); OpenCode brand guidelines allow "works with" use | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents6.png` | Amp icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); trademark rights belong to Sourcegraph (unverified) | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/agents7.png` | Windsurf icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); trademark rights belong to Windsurf/Codeium (unverified) | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Connect your agents, practice chat) and Settings (Agents) |
| `Sources/Coast/Assets/voice0.png` | Wispr Flow icon | Supplied app icon PNG (`design/prototype/index.html`) | Unverified — no open redistribution licence; trademark rights belong to Wispr AI | — | Setup (Choose transcription) |
| `Sources/Coast/Assets/voice1.png` | Apple icon | Lobe Icons (`https://github.com/lobehub/lobe-icons`) | MIT License (SVG data); Apple prohibits third-party use of the Apple logo | `Contents/Resources/Licenses/LobeIcons-MIT.txt` | Setup (Choose transcription, Apple Speech row) |

[Sparkle](https://sparkle-project.org) (MIT, with the bundled components its licence lists) is embedded at `Contents/Frameworks/Sparkle.framework` and installs updates. Licence: `Contents/Resources/Licenses/Sparkle-LICENSE.txt`.

System UI symbols (`lock.fill`, `arrow.right`, `arrow.up.right.square`, `play.fill`, `pause.fill`, etc.) are loaded at runtime from macOS SF Symbols via `NSImage(systemSymbolName:)` and are not redistributed inside the bundle.

## Original project artwork

All assets below are original artwork created for Can You See My Screen and are distributed under the project licence (`LICENSE`, bundled at `Contents/Resources/Licenses/LICENSE`).

| Asset | What it is | Source | Where used |
| --- | --- | --- | --- |
| `design/logo/app-icon-*.png`, `app-icon.svg`, `app-icon-small.svg` | First Light lighthouse app icon (compiled into `AppIcon.icns`) | Original project artwork (`design/logo/LICENSE-NOTE.md`) | App icon (`Contents/Resources/AppIcon.icns`) in Finder, Settings, and System Settings |
| `Sources/Coast/Assets/menubar.svg` (from `design/logo/menubar.svg`) | Menu-bar lighthouse template glyph | Original project artwork (`design/logo/LICENSE-NOTE.md`) | macOS menu-bar status item (`Sources/Coast/Coast.swift`) |
| `Sources/Coast/Assets/FirstLight.bin` | Compressed texture masks for the First Light coastal sky shader | Original project artwork (`design/logo/LICENSE-NOTE.md`) | Animated setup backdrop rendered by Metal (`Sources/Coast/FirstLight.swift`) |
| `Sources/Coast/Assets/tryHold0.png` | Bottom-left Mac keyboard illustration | Original project artwork (`design/prototype/NOTES.md`) | Setup keyboard lessons (`Sources/Coast/Keyboard.swift`) |
| `Sources/Coast/Assets/drawHeld0.png` | Dotted curve guide illustration | Original project artwork (`design/prototype/NOTES.md`) | Setup drawing lesson (`Sources/App/Setup/Lessons.swift`) |
| `Sources/Coast/Assets/juniperHold0.png`, `juniperSmall.png` | Juniper coffee practice website mockups | Original project artwork (`design/prototype/NOTES.md`) | Setup agent practice lesson (`Sources/Coast/SetupLayout.swift`) |
| Inline SVG paths in `Sources/Coast/AppCanvas.swift` (`Canvas.AppIcon`) | Monochrome sidebar and window glyphs | Original project artwork (`design/prototype/NOTES.md`) | Settings sidebar and storage/navigation icons |

## Front Desk setup

System Settings window discovery, row lookup and restart logic adapted from Front Desk.

SPDX-License-Identifier: MIT

Copyright (c) 2026 Front Desk contributors

MIT License

Copyright (c) 2026 AlmanacCode

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
