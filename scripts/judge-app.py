from pathlib import Path
import os
import sys

mode = os.environ.get("MODE", "play").strip().lower() or "play"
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
if mode == "upload":
    relevant = [ln for ln in lines if "cs-upload" in ln.lower() or "upload ok" in ln.lower() or "Couldn't publish" in ln]
    print("=== relevant log lines ===")
    for ln in relevant:
        print(ln)
    # Do not treat the log-stream filter header (which contains the text "upload ok") as success.
    ok = any("ok id=" in ln and "Filtering the log data" not in ln for ln in lines)
    failed = any("Couldn't publish" in ln for ln in lines) and not ok
    verdict = "PASS" if ok else "FAIL"
    Path("artifacts/verdict.txt").write_text(verdict + "\n" + "\n".join(relevant[-40:]) + "\n")
    print("VERDICT=" + verdict)
    if not ok:
        sys.exit("Crazy Sounds app did not log [cs-upload] ok; inspect simulator screenshots for on-screen status")
    sys.exit(0)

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

if not ok:
    for ln in lines:
        if "[cs-play]" in ln and "readyToPlay+playing" in ln:
            ok = True

verdict = "PASS" if ok else "FAIL"
Path("artifacts/verdict.txt").write_text(
    verdict + "\n" + "\n".join(cs[-40:]) + "\n"
)
print("VERDICT=" + verdict)
if not ok:
    sys.exit("Crazy Sounds app did not log [cs-play] readyToPlay+playing")
