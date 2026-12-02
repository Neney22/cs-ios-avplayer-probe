from pathlib import Path
import sys

paths = [
    Path("artifacts/sim-log.txt"),
    Path("artifacts/launch.txt"),
    Path("artifacts/openurl.txt"),
    Path("artifacts/axe.txt"),
]
text = ""
for p in paths:
    if p.exists():
        text += p.read_text(errors="replace") + "\n"

lines = text.splitlines()
cs = [ln for ln in lines if "cs-play" in ln.lower() or "CS-AUDIO" in ln or "readyToPlay" in ln]
print("=== relevant log lines ===")
for ln in cs:
    print(ln)

ok = False
for ln in lines:
    low = ln.lower()
    if "cs-play" in low and "readytoplay+playing" in low.replace(" ", ""):
        ok = True
    if "[cs-play]" in ln and "readyToPlay+playing" in ln:
        ok = True
    if "readyToPlay+playing" in ln and "cs-play" in low:
        ok = True

# Also accept the exact console.log format from player.ts
# [cs-play] <id> <title> readyToPlay+playing
if not ok:
    for ln in lines:
        if "[cs-play]" in ln and "readyToPlay+playing" in ln:
            ok = True

failed = any("Couldn't play this sound" in ln for ln in lines) and not ok
verdict = "PASS" if ok else "FAIL"
Path("artifacts/verdict.txt").write_text(
    verdict + "\n" + "\n".join(cs[-40:]) + "\n"
)
print("VERDICT=" + verdict)
if not ok:
    sys.exit("Crazy Sounds app did not log [cs-play] readyToPlay+playing")
