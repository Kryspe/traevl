#!/bin/sh
# The tabs have to be back after Android has ended the app. A test inside the app can't check that, because it would end too.
set -eu
app=io.github.kryspe.traevl
folder=$(mktemp -d)
echo '<title>Kept</title><h1>Still here</h1>' > "$folder/index.html"
python3 -m http.server 8123 --directory "$folder" > /dev/null 2>&1 &
server=$!
trap 'kill $server; rm -rf "$folder"' EXIT
words() { adb shell uiautomator dump /sdcard/w.xml > /dev/null 2>&1; adb shell cat /sdcard/w.xml 2> /dev/null || true; }
see() { n=0; until words | grep -q "$1"; do n=$((n + 1)); [ $n -lt 20 ] || { echo "not on the screen: $1"; exit 1; }; sleep 2; done; }
adb shell am start -W -a android.intent.action.VIEW -d http://10.0.2.2:8123/ "$app" > /dev/null
see 'Still here'
sleep 2
adb shell input keyevent HOME
sleep 2
adb shell am force-stop "$app"
adb shell monkey -p "$app" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
see 'Still here'
echo "memory, all processes of the app:"
adb shell dumpsys meminfo --package "$app" | grep -E '^ *TOTAL PSS|MEMINFO' || true
echo ok
