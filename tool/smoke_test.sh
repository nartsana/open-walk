#!/bin/bash
# Runs the release APK on an emulator: a walk with simulated GPS, screen off,
# the app swiped away, and auto-pause. Then an
# update from a local server.
# Usage: tool/smoke_test.sh open-walk.apk folder-with-new.apk-and-update.json
P=com.nartsana.open_walk
FAILED=0
ok()   { echo "SMOKE ok: $1"; }
bad()  { echo "SMOKE FAIL: $1"; FAILED=1; }
ui()   { for _ in 1 2 3; do adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 && break; sleep 2; done; adb exec-out cat /sdcard/ui.xml; }
texts(){ ui | grep -oE '(text|content-desc)="[^"]+"' | sed -E 's/^[a-z-]+="//;s/"$//' | tr '\n' '|'; }
tap()  { # by the beginning of a label
  local b; b=$(ui | tr '>' '\n' | grep -E "(text|content-desc)=\"$1" | tail -1 | grep -oE 'bounds="[^"]+"' | grep -oE '[0-9]+' | tr '\n' ' ')
  [ -z "$b" ] && { bad "no button $1"; echo "SMOKE screen: $(texts)"; return; }
  set -- $b; adb shell input tap $((($1+$3)/2)) $((($2+$4)/2)); sleep 2; }
tap_end() { # the end of a row, where its list of choices opens
  local b; b=$(ui | tr '>' '\n' | grep -E "content-desc=\"$1" | tail -1 | grep -oE 'bounds="[^"]+"' | grep -oE '[0-9]+' | tr '\n' ' ')
  [ -z "$b" ] && { bad "no row $1"; return; }
  set -- $b; adb shell input tap $(($3-200)) $((($2+$4)/2)); sleep 2; }
see()  { local t; t=$(texts); if echo "$t" | grep -qE "$1"; then ok "$2"; else bad "$2"; fi; echo "SMOKE screen: $t"; }
service() { adb shell dumpsys activity services $P | grep -E 'ServiceRecord|isForeground|foregroundServiceType|types='; }
running() { service | grep -q 'WalkService' && ok "$1" || bad "$1"; }
find_down() { # scrolls until a label is on the screen
  for _ in $(seq 25); do ui | grep -qE "(text|content-desc)=\"$1" && return; adb shell input swipe 500 1500 500 700 300; sleep 1; done; bad "cannot find $1"; }
N=0
move() { # seconds
  for _ in $(seq "$1"); do N=$((N+1)); adb emu geo fix 37.0 "$(awk "BEGIN{printf \"%.7f\", 55+$N*1.4/111195}")" 150 10 2.7 >/dev/null; sleep 1; done; }

adb install -r "$1" >/dev/null && ok installed
adb logcat -c
adb shell dumpsys sensorservice | grep -i step | head -3
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACTIVITY_RECOGNITION POST_NOTIFICATIONS; do adb shell pm grant $P android.permission.$p 2>/dev/null; done
adb shell settings put secure location_mode 3
adb shell cmd location set-location-enabled true 2>/dev/null
adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 8
see Start "app opened"
tap Start; see Continue "permissions explained"; tap Continue; sleep 3
running "service runs while recording"; service
move 40; see 'GPS is working' "GPS works"
tap Map; see 'straight line: ≈ 0' "route without a map"
tap 'Show the map'; see 'IP address' "map is explained"; tap 'Turn on'; sleep 8
see 'OpenStreetMap contributors' "map is on"
adb exec-out screencap -p > screen.png
tap Home
PID=$(adb shell pidof $P)
adb shell input keyevent KEYCODE_SLEEP; move 40; adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard; sleep 2
see '0\.(0[89]|1)' "distance grows with the screen off"
adb shell input keyevent KEYCODE_HOME; sleep 1
TASK=$(adb shell am stack list | grep $P | grep -oE 'taskId=[0-9]+' | head -1 | cut -d= -f2); echo "SMOKE task $TASK"
adb shell am stack remove "$TASK" >/dev/null 2>&1; sleep 3
running "service survives swiping the app away"
move 30
[ "$(adb shell pidof $P)" = "$PID" ] && ok "same process" || bad "process was restarted"
adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 4
see '0\.(1[2-9]|2)' "recording went on after swiping away"
echo "SMOKE standing still"; sleep 85
see 'Auto-pause' "auto-pause"
running "service runs during auto-pause"
tap Resume; tap Pause; see Resume "user pause"
service | grep -q WalkService && bad "service stopped on pause" || ok "service stopped on pause"
tap Finish; tap Finish; see Start "finished"
tap History; see steps "saved to history"
tap 0; see Pace "walk details"; adb shell input keyevent KEYCODE_BACK; sleep 1
tap Settings; adb shell input swipe 500 1200 500 500; sleep 1; tap 'Start automatically'; sleep 1; see 'no step sensor|permanent notification' "automatic start is explained"
sleep 10
find_down '(The phone has a voice|The phone knows|The phone has no voice)'
see 'The phone has a voice' "English voice is found"
tap 'What is this. Voice language'; see 'another language than the app' "help opens"; tap 'Got it'
adb exec-out screencap -p > screen.png
tap_end 'Voice language'; tap 'العربية'; sleep 6
echo "SMOKE arabic: $(texts | grep -oE 'The phone (has|knows)[^|]*')"
if texts | grep -q 'Download the voice'; then
  tap 'Download the voice'; sleep 5; echo "SMOKE voice page: $(texts | cut -c1-600)"
  adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 3
fi
find_down 'Save a backup'; tap 'Save a backup'; sleep 3; tap '(SAVE|Save)'; see 'File saved|Save a backup' "backup dialog works"
adb shell ls -l /sdcard/Download | grep open-walk && ok "backup file exists" || bad "backup file exists"
find_down 'Version 0'; see 'Version 0' "version is shown"
tap Stats; see 'in a row|No streak' "statistics"
(cd "$2" && python3 -m http.server 8000 >/dev/null 2>&1) & SERVER=$!
adb shell appops set $P REQUEST_INSTALL_PACKAGES allow
tap Settings; find_down 'Check for updates"'; tap 'Check for updates"'; sleep 3; find_down 'Update"'
see '9.9.9' "update is found"
tap 'Update"'; sleep 12; echo "SMOKE screen: $(texts)"
tap '(INSTALL|Install|UPDATE|Update)"'; sleep 15
adb shell dumpsys package $P | grep -q 'versionCode=1002' && ok "updated inside the app" || { bad "updated inside the app"; echo "SMOKE screen: $(texts)"; }
kill $SERVER
adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 6
tap History; see steps "walks survived the update"
adb logcat -d > logcat.txt
grep -E 'FATAL|OpenWalk|flutter :|E/flutter|ForegroundService.*Exception' logcat.txt | head -40
grep -qE 'FATAL EXCEPTION|E flutter' logcat.txt && bad "errors in the log" || ok "no errors in the log"
exit $FAILED
