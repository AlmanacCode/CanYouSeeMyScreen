"""Finder layout for the two-step installer. Coordinates are in points."""
import os

app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
background = os.path.abspath("design/installer/background.png")
window_rect = ((130, 130), (800, 482))
icon_size = 128
text_size = 14
icon_locations = {os.path.basename(app): (212, 148), "Applications": (592, 148)}
filesystem = "APFS"
format = "ULFO"
