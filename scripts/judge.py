from pathlib import Path

text = ""
for p in [Path("artifacts/sim-log.txt"), Path("artifacts/launch.txt")]:
    if p.exists():
        text += p.read_text(errors="replace") + "\n"
lines = [ln for ln in text.splitlines() if "case=local-file.m4a" in ln and "readyToPlay=" in ln]
print("local-file lines:")
ok = False
for ln in lines:
    print(ln)
    if "readyToPlay=true" in ln and "playing=true" in ln:
        ok = True
Path("artifacts/verdict.txt").write_text("PASS\n" if ok else "FAIL\n" + "\n".join(lines) + "\n")
if not ok:
    raise SystemExit("iOS AVPlayer local .m4a did not reach readyToPlay+playing")
print("VERDICT=PASS")
