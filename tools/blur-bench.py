#!/usr/bin/env python3
"""Counts stuck blurs: how often a frosted dropdown's blur stays on screen after it closed (see CLAUDE.md,
"The stuck blur"). Builds a scratch copy (tools/scratch-copy.py) with tools/blur-bench/Tester.qml:

  - a sharp black-and-white checkerboard on niri's Top layer, under where the dropdowns hang
  - the battery / Wi-Fi dropdown opened and closed at double-click speed (80-300 ms), CYCLES times
  - the checkerboard redrawing (inverting) once just after the close and once later, like a window
    losing and getting back the keyboard (what makes it stick; a backdrop that never redraws, or one
    that redraws every frame, doesn't)
  - a screencopy before each opening and after each closing (Quickshell's ScreencopyView: niri's
    screenshot action would overwrite the clipboard)

A stuck blur turns the checkerboard grey: its sharpness (luminance std dev) after closing drops below
0.8 of what it was before. Prints "stale N of CYCLES". The copy draws on the real screen (a second bar
and the checkerboard in the top right) for ~3.5 s per cycle; the captures are deleted afterwards (they
show the whole screen).

  python3 tools/blur-bench.py [CYCLES]        (default 60)
"""
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageStat

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    cycles = int(sys.argv[1]) if len(sys.argv) > 1 else 60
    work = tempfile.mkdtemp(prefix="blur-bench-")
    try:
        shots = os.path.join(work, "shots") + "/"
        os.makedirs(shots)
        tester = os.path.join(work, "Tester.qml")
        t = open(os.path.join(ROOT, "tools", "blur-bench", "Tester.qml")).read()
        t = t.replace('property string out: ""', f'property string out: "{shots}"')
        t = t.replace("property int cycles: 60", f"property int cycles: {cycles}")
        open(tester, "w").write(t)
        copy = os.path.join(work, "copy")
        subprocess.run([sys.executable, os.path.join(ROOT, "tools", "scratch-copy.py"), copy, "--tester", tester],
                       check=True, stdout=subprocess.DEVNULL)
        log = subprocess.run(["timeout", "-s", "TERM", str(10 + cycles * 4), "qs", "-p", copy],
                             capture_output=True, text=True).stdout
        if "TEST done" not in log:
            print("blur-bench: the run didn't finish; counting the cycles it did")
        # inside the checkerboard, under where the cards hang: logical x 1150-1500, y 60-300 at scale 1.25
        box = (int(1150 * 1.25), int(60 * 1.25), int(1500 * 1.25), int(300 * 1.25))
        stale = done = 0
        for c in range(cycles):
            try:
                a = ImageStat.Stat(Image.open(f"{shots}c{c}-before.png").convert("L").crop(box)).stddev[0]
                b = ImageStat.Stat(Image.open(f"{shots}c{c}-after.png").convert("L").crop(box)).stddev[0]
            except FileNotFoundError:
                break
            done += 1
            stale += b < a * 0.8
        print(f"stale {stale} of {done}")
    finally:
        shutil.rmtree(work, ignore_errors=True)
        state = os.path.expanduser("~/.local/state/quickshell/by-shell")
        for d in os.listdir(state) if os.path.isdir(state) else []:
            try:
                os.rmdir(os.path.join(state, d))
            except OSError:
                pass


if __name__ == "__main__":
    main()
