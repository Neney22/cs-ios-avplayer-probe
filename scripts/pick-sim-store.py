import json
import os
import subprocess
from pathlib import Path

raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
data = json.loads(raw)
want = (os.environ.get("DEVICE_CLASS") or "iphone").strip().lower()
if want not in {"iphone", "ipad"}:
    raise SystemExit(f"DEVICE_CLASS must be iphone or ipad, got {want}")
needle = "iPad" if want == "ipad" else "iPhone"
candidates = []
for runtime, devices in data.get("devices", {}).items():
    if "ios" not in runtime.lower() and "ipados" not in runtime.lower():
        continue
    for d in devices:
        name = d.get("name", "")
        if needle not in name:
            continue
        if d.get("isAvailable") is False:
            continue
        score = 0
        n = name.lower()
        if want == "ipad":
            # Prefer 13-inch / 12.9-inch iPad Pro for App Store 13-inch screenshots.
            if "13" in n and "pro" in n: score += 80
            if "12.9" in n or "12,9" in n: score += 70
            if "pro" in n: score += 20
            if "mini" in n: score -= 20
        else:
            if "pro max" in n: score += 50
            if "plus" in n: score += 40
        for token, pts in (("18", 18), ("17", 17), ("16", 16), ("15", 15), ("14", 14)):
            if token in n:
                score += pts
                break
        if d.get("state") == "Booted":
            score += 5
        candidates.append((score, runtime, name, d["udid"], d.get("state") == "Booted"))
if not candidates:
    raise SystemExit(f"no available {needle} simulator")
candidates.sort(key=lambda c: (c[0], c[1], c[2]))
pick = candidates[-1]
Path("artifacts").mkdir(exist_ok=True)
Path("artifacts/simulator.txt").write_text(
    f"runtime={pick[1]} name={pick[2]} udid={pick[3]} booted={pick[4]} score={pick[0]} class={want}\n"
)
print(pick[3])
