#!/bin/bash
# Removes everything install.sh put in place. The grayscale effect itself keeps its
# current state; switch it off in System Settings > Accessibility if needed.
# Usage: ./uninstall.sh [--no-restart]
set -uo pipefail

APPLET_ID=io.github.blackcube4.grayscaletoggle
SERVICE=grayscale-follow-nightlight.service
BIN_DIR="$HOME/.local/bin"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

restart_shell=1
[ "${1:-}" = "--no-restart" ] && restart_shell=0

if [ -f "$UNIT_DIR/$SERVICE" ]; then
    echo "removing $SERVICE"
    systemctl --user disable --now "$SERVICE" >/dev/null 2>&1
    rm -f "$UNIT_DIR/$SERVICE"
    systemctl --user daemon-reload
fi

if qdbus6 org.kde.plasmashell >/dev/null 2>&1; then
    echo "removing the applet from the system tray"
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
        const id = '$APPLET_ID';
        const drop = v => String(v).split(',').filter(s => s && s !== id);
        for (const p of panels()) {
            for (const tray of p.widgets('org.kde.plasma.systemtray')) {
                tray.currentConfigGroup = ['General'];
                tray.writeConfig('extraItems', drop(tray.readConfig('extraItems')));
                tray.writeConfig('knownItems', drop(tray.readConfig('knownItems')));
            }
        }" >/dev/null
fi

echo "removing applet, shortcut and scripts"
kpackagetool6 -t Plasma/Applet -r "$APPLET_ID" >/dev/null 2>&1
rm -f "$APP_DIR/grayscale-toggle.desktop"
kbuildsycoca6 >/dev/null 2>&1
rm -f "$BIN_DIR/grayscale-toggle" "$BIN_DIR/grayscale-follow-nightlight"

if (( restart_shell )) && qdbus6 org.kde.plasmashell >/dev/null 2>&1; then
    echo "restarting plasmashell"
    systemctl --user restart plasma-plasmashell.service
fi
echo "done"
