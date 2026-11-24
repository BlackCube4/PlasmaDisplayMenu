# PlasmaGrayscaleToggle

A quick switch for the grayscale screen filter in **KDE Plasma 6**, for example to make the screen less glaring in the evening.

Plasma already has a grayscale filter (System Settings > Accessibility > Color Blindness Correction > Grayscale), but it is buried in the settings. This project adds:

- **A system tray icon**, used like the built-in applets:
  - **left click** opens a popup with an on/off switch and an intensity slider
  - **middle click** toggles grayscale
  - **scrolling** on the icon changes the intensity (5 % per mouse wheel notch, 1 % steps on a touchpad)
  - **right click** shows links to the color correction, Night Light and shortcut settings
- **A global shortcut**, `Meta+Shift+G` (change it in System Settings > Keyboard > Shortcuts > "Toggle Grayscale")
- **Night Light coupling (optional):** grayscale turns on when Night Light becomes active in the evening and off when it ends in the morning or when you pause it in the "Brightness and Color" applet. Switching grayscale by hand in between sticks until the next Night Light change.
- **A command line tool**, `grayscale-toggle [on|off|status|intensity [5-100]]`

![Popup of the tray icon](screenshot.png)

The texts are in English, with a German translation.

## Requirements

KDE Plasma 6 on Wayland. Tested with Plasma 6.8.2 on CachyOS (Arch). The commands used (`qdbus6`, `kwriteconfig6`, `kreadconfig6`, `kpackagetool6`, `kbuildsycoca6`, `busctl`, `dbus-monitor`, `stdbuf`) ship with a normal Plasma installation; `install.sh` checks for them.

## Installation

```bash
git clone https://github.com/BlackCube4/PlasmaGrayscaleToggle.git
cd PlasmaGrayscaleToggle
./install.sh
```

Everything goes into your home directory, no root needed. At the end the script restarts `plasmashell` so the tray icon shows up (the panel flickers once, windows stay open).

Options:

- `--no-nightlight`: skip the Night Light coupling
- `--no-restart`: do not restart `plasmashell`; the icon appears after the next login

Running `./install.sh` again updates an existing installation.

What it installs:

| File | Purpose |
|---|---|
| `~/.local/bin/grayscale-toggle` | switches the effect, sets the intensity |
| `~/.local/bin/grayscale-follow-nightlight` | Night Light coupling |
| `~/.local/share/applications/grayscale-toggle.desktop` | global shortcut |
| `~/.local/share/plasma/plasmoids/io.github.blackcube4.grayscaletoggle/` | tray applet |
| `~/.config/systemd/user/grayscale-follow-nightlight.service` | starts the coupling with the Plasma session |

The applet is also added to the `extraItems` of your system tray.

## Uninstallation

```bash
./uninstall.sh
```

The grayscale effect keeps its current state. If it is still on, switch it off in System Settings > Accessibility.

## How it works

- The grayscale filter is KWin's built-in effect `colorblindnesscorrection` in mode 3 (grayscale). `grayscale-toggle` writes the same keys in `kwinrc` as System Settings does (`[Plugins] colorblindnesscorrectionEnabled`, `[Effect-colorblindnesscorrection] Mode` and `Intensity`) and loads, unloads or reconfigures the effect through KWin's D-Bus interface `org.kde.kwin.Effects`. System Settings and the tray icon therefore always show the same state, and the state survives a restart.
- The tray applet reads the state over D-Bus. For the intensity it calls `kwriteconfig6` directly and then reconfigures the effect. Writes are throttled, not debounced, so scrolling takes effect at once.
- `grayscale-follow-nightlight` listens to `PropertiesChanged` on `/org/kde/KWin/NightLight`. Night Light counts as active when `enabled` and `running` are true and `inhibited` and `daylight` are false.
- The "Brightness and Color" applet itself is compiled into powerdevil, so it cannot be extended without rebuilding powerdevil. That is why this is a separate icon next to it.

## License

[GPL-2.0-or-later](LICENSE)
