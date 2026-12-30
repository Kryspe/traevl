#!/bin/sh
# Tests the real window on a hidden desktop with its own settings, keyring and D-Bus. One suite after another on at
# most 8 threads, so the computer stays usable. Takes about ten minutes, or name the suites you want.
# Needs: xorg-server-xvfb niri gamescope imagemagick tesseract-data-eng python-xlib gnome-keyring wl-clipboard. BROWSER=path tests another build.
cd "$(dirname "$0")"
export HOLD="${HOLD:-$(mktemp -d)}"
mkdir -p "$HOLD" || exit 1
suites="${*:-browse data settings ai keys tabs extend stress review places filters agent jobs work careful held daily week twice undo safe attack narrow reach comfort leave again bring passwords windows recognise frames glide unseen fetch sound spaces}"
for t in $suites; do
    timeout 240 python3 "$t.py" > "$HOLD/$t.out" 2>&1 || echo "FAIL  $t stopped early" >> "$HOLD/$t.out"
    grep -HE '^FAIL|^[0-9]+/[0-9]+$' "$HOLD/$t.out" | sed "s|$HOLD/||"
done
echo "pictures and logs: $HOLD"
for t in $suites; do ! grep -q '^FAIL' "$HOLD/$t.out" || exit 1; done
