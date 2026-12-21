#!/usr/bin/env python3
"""Post-process a recording copy for variant eff-idea4-intent-brief."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_eff_variants import build_one
if __name__ == "__main__":
    build_one("eff-idea4-intent-brief", Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4] if len(sys.argv) > 4 else "")
