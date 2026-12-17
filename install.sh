#!/bin/bash
# Installs the display menu for KDE Plasma 6 into the current user's home directory.
# Usage: ./install.sh [--no-nightlight] [--no-restart]
#   --no-nightlight  do not couple grayscale to Night Light
#   --no-restart     do not restart plasmashell (the tray icon appears after the next login)
# Running it again updates an existing installation.
set -euo pipefail

APPLET_ID=io.github.blackcube4.displaymenu
OLD_APPLET_ID=io.github.blackcube4.grayscaletoggle # name up to version 1.0
SERVICE=grayscale-follow-nightlight.service
BIN_DIR="$HOME/.local/bin"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
PLASMOID_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

with_nightlight=1
restart_shell=1
for arg in "$@"; do
    case $arg in
        --no-nightlight) with_nightlight=0 ;;
        --no-restart)    restart_shell=0 ;;
        -h|--help)       sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)               echo "unknown option: $arg" >&2; exit 1 ;;
    esac
done

cd "$(dirname "$(readlink -f "$0")")"

missing=()
for cmd in qdbus6 kwriteconfig6 kreadconfig6 kpackagetool6 kbuildsycoca6 busctl dbus-monitor stdbuf; do
    command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if (( ${#missing[@]} )); then
    echo "missing commands: ${missing[*]}" >&2
    exit 1
fi

echo "installing scripts to $BIN_DIR"
install -Dm755 bin/grayscale-toggle "$BIN_DIR/grayscale-toggle"
install -Dm755 bin/grayscale-follow-nightlight "$BIN_DIR/grayscale-follow-nightlight"

# Global shortcut for grayscale, part of this project up to version 2.0
if [ -f "$APP_DIR/grayscale-toggle.desktop" ]; then
    echo "removing the former grayscale shortcut"
    rm -f "$APP_DIR/grayscale-toggle.desktop"
    qdbus6 org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.unregister \
        grayscale-toggle.desktop _launch >/dev/null 2>&1 || true
    kbuildsycoca6 >/dev/null 2>&1
fi

echo "installing tray applet $APPLET_ID"
if [ -d "$PLASMOID_DIR/$APPLET_ID" ]; then
    kpackagetool6 -t Plasma/Applet -u package >/dev/null
else
    kpackagetool6 -t Plasma/Applet -i package >/dev/null
fi

if (( with_nightlight )); then
    echo "enabling $SERVICE"
    install -Dm644 "data/$SERVICE" "$UNIT_DIR/$SERVICE"
    systemctl --user daemon-reload
    systemctl --user enable "$SERVICE" >/dev/null 2>&1
    systemctl --user restart "$SERVICE"
fi

if qdbus6 org.kde.plasmashell >/dev/null 2>&1; then
    echo "adding the applet to the system tray"
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
        const id = '$APPLET_ID';
        const add = v => { const a = String(v).split(',').filter(s => s && s !== '$OLD_APPLET_ID'); if (!a.includes(id)) a.push(id); return a; };
        for (const p of panels()) {
            for (const tray of p.widgets('org.kde.plasma.systemtray')) {
                tray.currentConfigGroup = ['General'];
                tray.writeConfig('extraItems', add(tray.readConfig('extraItems')));
                tray.writeConfig('knownItems', add(tray.readConfig('knownItems')));
            }
        }" >/dev/null
    kpackagetool6 -t Plasma/Applet -r "$OLD_APPLET_ID" >/dev/null 2>&1 || true
    if (( restart_shell )); then
        echo "restarting plasmashell"
        systemctl --user restart plasma-plasmashell.service
    fi
else
    echo "plasmashell is not running: add \"Display\" to the system tray by hand"
fi

echo "done. Middle-click the tray icon to toggle Night Light."
