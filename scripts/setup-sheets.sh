#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
swift build
mkdir -p design/native/setup
uv run --no-project --with playwright --with pillow python design/native/reference.py
uv run --no-project --with pillow --with numpy python design/native/sheets.py --motion
