// Regenerate the two installer backgrounds on macOS with node scripts/render-installer.mjs.
import { execFileSync } from 'node:child_process'
import { existsSync, mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const here = resolve(import.meta.dirname, '../design/installer')
const chrome = process.argv[2] ?? [
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
].find(existsSync)
if (!chrome) throw new Error('Pass the path to a Chrome or Chromium binary.')

const profile = mkdtempSync(join(tmpdir(), 'dmg-background-'))
try {
  for (const [scale, name] of [[1, 'background.png'], [2, 'background@2x.png']]) {
    execFileSync(chrome, [
      '--headless', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files',
      `--user-data-dir=${profile}`, `--force-device-scale-factor=${scale}`, '--window-size=800,482',
      '--virtual-time-budget=2000', `--screenshot=${join(here, name)}`, pathToFileURL(join(here, 'background.html')).href,
    ], { stdio: 'ignore' })
  }
} finally {
  rmSync(profile, { recursive: true, force: true })
}
