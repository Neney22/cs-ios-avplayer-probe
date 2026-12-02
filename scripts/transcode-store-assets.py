#!/usr/bin/env python3
"""Scale simulator captures to App Store screenshot and preview sizes. No audio."""
import subprocess
from pathlib import Path

art = Path("artifacts")
raw = art / "raw-preview.mov"
# App Store Connect accepted preview size for current iPhones
PREVIEW = "886x1920"
# 6.9-inch / Dynamic Island large, and required medium
SIZES = {
    "iphone-69": "1320x2868",
    "iphone-63": "1206x2622",
}

def run(cmd):
    print("+", " ".join(cmd))
    subprocess.check_call(cmd)

# Identify source
if raw.exists() and raw.stat().st_size > 1000:
    probe = subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration,format_name:stream=codec_name,width,height", "-of", "json", str(raw)], text=True)
    (art / "raw-preview.ffprobe.json").write_text(probe)
    print(probe)
    # 15-30s, 29.97 or 30 fps, yuv420p, no audio, light captions
    # Start a couple of seconds in if needed; keep up to 28s
    vf = (
        "scale=886:1920:force_original_aspect_ratio=increase,"
        "crop=886:1920,"
        "fps=30,"
        "drawtext=font=Helvetica-Bold:text='Play community sounds':enable='between(t,1,6)':x=(w-text_w)/2:y=h-140:fontsize=28:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=12,"
        "drawtext=font=Helvetica-Bold:text='Every sound has an @username':enable='between(t,6,13)':x=(w-text_w)/2:y=h-140:fontsize=26:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=12,"
        "drawtext=font=Helvetica-Bold:text='Upload or record your own':enable='between(t,13,20)':x=(w-text_w)/2:y=h-140:fontsize=28:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=12,"
        "drawtext=font=Helvetica-Bold:text='Your public profile':enable='between(t,20,28)':x=(w-text_w)/2:y=h-140:fontsize=28:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=12"
    )
    run([
        "ffmpeg", "-y", "-i", str(raw), "-t", "28", "-an",
        "-vf", vf,
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-profile:v", "high", "-level", "4.0",
        "-r", "30", "-movflags", "+faststart",
        str(art / "app-preview-886x1920.mp4"),
    ])
    run(["ffprobe", "-hide_banner", str(art / "app-preview-886x1920.mp4")])
    # Extract a few labeled frames from the finished preview for human review
    run(["ffmpeg", "-y", "-i", str(art / "app-preview-886x1920.mp4"), "-vf", "select='eq(n\\,30)+eq(n\\,180)+eq(n\\,390)+eq(n\\,630)'", "-vsync", "vfr", str(art / "preview-frame-%02d.png")])

for shot in ["shot-home", "shot-playing", "shot-upload", "shot-profile", "shot-end"]:
    src = art / f"{shot}.png"
    if not src.exists():
        continue
    for label, size in SIZES.items():
        dest = art / f"{shot}-{label}-{size}.png"
        run([
            "ffmpeg", "-y", "-i", str(src),
            "-vf", f"scale={size}:force_original_aspect_ratio=increase,crop={size.replace('x', ':')}",
            "-frames:v", "1",
            str(dest),
        ])
print("store assets transcoded")
