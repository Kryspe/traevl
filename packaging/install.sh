#!/bin/sh
# Installs Trævl for this user only, without root. `install.sh remove` takes it away again (settings stay).
set -eu
cd "$(dirname "$0")/.."
bin="$HOME/.local/bin" data="${XDG_DATA_HOME:-$HOME/.local/share}"
if [ "${1:-}" = remove ]; then
    rm -f "$bin/traevl" "$data/applications/traevl.desktop" "$data/icons/hicolor/scalable/apps/traevl.svg"
    exit
fi
cargo build --release --locked
install -Dm755 target/release/traevl "$bin/traevl"
install -Dm644 packaging/traevl.svg "$data/icons/hicolor/scalable/apps/traevl.svg"
# desktops start programs without ~/.local/bin in PATH
install -d "$data/applications"
sed "s|^Exec=traevl|Exec=$bin/traevl|" packaging/traevl.desktop > "$data/applications/traevl.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
echo "Installed. Start it from the menu or with $bin/traevl"
