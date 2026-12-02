import json
import subprocess
from pathlib import Path

raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
data = json.loads(raw)
candidates = []
for runtime, devices in data.get("devices", {}).items():
    if "ios" not in runtime.lower():
        continue
    for d in devices:
        name = d.get("name", "")
        if "iPhone" not in name:
            continue
        if d.get("isAvailable") is False:
            continue
        # Prefer 6.9-inch class (Pro Max / Plus) so stills are 1320x2868 or 1290x2796.
        score = 0
        n = name.lower()
        if "pro max" in n: score += 50
        if "plus" in n: score += 40
        for token, pts in (("16", 16), ("15", 15), ("17", 17), ("18", 18), ("14", 14)):
            if token in n:
                score += pts
                break
        if d.get("state") == "Booted":
            score += 5
        candidates.append((score, runtime, name, d["udid"], d.get("state") == "Booted"))
if not candidates:
    raise SystemExit("no available iPhone simulator")
candidates.sort(key=lambda c: (c[0], c[1], c[2]))
pick = candidates[-1]
Path("artifacts").mkdir(exist_ok=True)
Path("artifacts/simulator.txt").write_text(
    f"runtime={pick[1]} name={pick[2]} udid={pick[3]} booted={pick[4]} score={pick[0]}\n"
)
print(pick[3])
