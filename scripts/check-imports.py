#!/usr/bin/env python3
"""Refuse an import of one of our modules that Package.swift does not declare.

SwiftPM lets a file import a module it only reaches through another one, even with
--explicit-target-dependency-import-check error. That makes the module map a suggestion.
"""
import json
import pathlib
import re
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parent.parent
package = json.loads(subprocess.check_output(["swift", "package", "dump-package"], cwd=root))
targets = {t["name"]: t for t in package["targets"]}
line = re.compile(
    r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|package|internal|private|fileprivate)\s+)?"
    r"import\s+(?:(?:struct|class|enum|protocol|func|let|var|typealias|actor)\s+)?(\w+)", re.M)

problems = []
for name, target in targets.items():
    allowed = {name} | {next(iter(d.values()))[0] for d in target["dependencies"]}
    folder = root / (target.get("path") or f"{'Tests' if target['type'] == 'test' else 'Sources'}/{name}")
    files = sorted(folder.rglob("*.swift"))
    if not files:
        sys.exit(f"No Swift files in {folder}. The check would prove nothing.")
    for file in files:
        for module in line.findall(file.read_text()):
            if module in targets and module not in allowed:
                problems.append(f"{file.relative_to(root)}: {name} imports {module} without declaring it")

print("\n".join(sorted(set(problems))) or "Imports match Package.swift.")
sys.exit(bool(problems))
