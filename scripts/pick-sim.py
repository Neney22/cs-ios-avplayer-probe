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
        candidates.append((runtime, name, d["udid"], d.get("state") == "Booted"))
if not candidates:
    raise SystemExit("no available iPhone simulator")
booted = [c for c in candidates if c[3]]
pick = booted[0] if booted else sorted(candidates, key=lambda c: (c[0], c[1]))[-1]
Path("artifacts").mkdir(exist_ok=True)
Path("artifacts/simulator.txt").write_text(
    f"runtime={pick[0]} name={pick[1]} udid={pick[2]} booted={pick[3]}\n"
)
print(pick[2])
