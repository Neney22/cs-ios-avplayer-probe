#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p artifacts
xcodebuild -version | tee artifacts/xcode-version.txt
DEST_DIR="$ROOT/artifacts/DerivedData"

UDID="$(python3 scripts/pick-sim.py)"
echo "Using simulator $UDID"
cat artifacts/simulator.txt || true

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b

xcodebuild \
  -project CSAudioProbe.xcodeproj \
  -scheme CSAudioProbe \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath "$DEST_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build | tee artifacts/xcodebuild.log

APP="$(find "$DEST_DIR" -name 'CSAudioProbe.app' -type d | head -n 1)"
if [[ -z "$APP" ]]; then
  echo "CSAudioProbe.app not found" >&2
  exit 1
fi
echo "APP=$APP" | tee artifacts/app-path.txt

xcrun simctl install "$UDID" "$APP"

: > artifacts/sim-log.txt
xcrun simctl spawn "$UDID" log stream --style compact --level default --predicate 'eventMessage CONTAINS "CS-AUDIO"' > artifacts/sim-log.txt 2>&1 &
LOGPID=$!
cleanup() { kill "$LOGPID" 2>/dev/null || true; }
trap cleanup EXIT

xcrun simctl launch --console-pty "$UDID" com.homeshopie.csaudioprobe > artifacts/launch.txt 2>&1 &
LAUNCHPID=$!

for i in $(seq 1 90); do
  if grep -q "CS-AUDIO-DONE" artifacts/sim-log.txt artifacts/launch.txt 2>/dev/null; then
    echo "Saw CS-AUDIO-DONE at ${i}s"
    sleep 2
    break
  fi
  sleep 1
done

xcrun simctl io "$UDID" screenshot artifacts/simulator.png || true

kill "$LAUNCHPID" 2>/dev/null || true
sleep 2
cleanup
trap - EXIT

{
  echo "===== simulator ====="
  cat artifacts/simulator.txt
  echo "===== sim-log ====="
  cat artifacts/sim-log.txt
  echo "===== launch ====="
  cat artifacts/launch.txt
} | tee artifacts/summary.txt

python3 scripts/judge.py
