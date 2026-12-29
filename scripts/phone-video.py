#!/usr/bin/env python3
"""Makes a colorful H.264 test video like a phone's: the header only once, at the start.
phone-video.py OUT WIDTHxHEIGHT SECONDS KEYFRAME_EVERY_N_FRAMES"""
import re
import subprocess
import sys

out, size, seconds, every = sys.argv[1:]
d = subprocess.run(
    ["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", f"testsrc=size={size}:rate=20", "-t", seconds, "-pix_fmt", "yuv420p", "-c:v", "libx264",
     "-preset", "veryfast", "-tune", "zerolatency", "-crf", "34", "-g", every, "-x264-params", "scenecut=0:sliced-threads=0", "-f", "h264", "-"],
    check=True, capture_output=True).stdout
at = [m.start() for m in re.finditer(rb"\x00?\x00\x00\x01", d)] + [len(d)]
units = [d[a:b] for a, b in zip(at, at[1:])]
kind = lambda u: u[u.index(b"\0\0\1") + 3] & 31
seen, keep = set(), []
for u in units:
    k = kind(u)
    if k == 6 or (k in (7, 8) and k in seen):
        continue
    seen.add(k)
    keep.append(u)
open(out, "wb").write(b"".join(keep))
