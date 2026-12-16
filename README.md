# PlasmaDisplayMenu

A small all-round display menu for the system tray of **KDE Plasma 6**: brightness, color temperature and grayscale in one place, for example to make the screen less glaring in the evening.

![The menu](screenshot.png)

- **Brightness** of every screen, and the keyboard backlight if there is one
- **Night Light**: on/off, color temperature, and when it starts or ends
- **Grayscale**: on/off and intensity. With the link button it fades in and out together with Night Light.
- **Quick actions**: dark mode, how to use external screens, screen off, display settings

The icon next to each slider opens the matching page in System Settings. The right-click menu has links to all related pages.

On the tray icon, **scrolling** changes the brightness and **middle click** toggles grayscale. `Meta+Shift+G` does the same from the keyboard (change it in System Settings > Keyboard > Shortcuts > "Toggle Grayscale"). There is also a command line tool, `grayscale-toggle [on|off|status|intensity [5-100]]`.

The texts are in English, with a German translation.

## Requirements

KDE Plasma 6 on Wayland. Tested with Plasma 6.8.4 on CachyOS (Arch). The commands used ship with a normal Plasma installation; `install.sh` checks for them.

## Installation

```bash
git clone https://github.com/BlackCube4/PlasmaDisplayMenu.git
cd PlasmaDisplayMenu
./install.sh
```

Everything goes into your home directory, no root needed. At the end the script restarts `plasmashell` so the tray icon shows up (the panel flickers once, windows stay open). Running it again updates an existing installation, also from the former PlasmaGrayscaleToggle.

Options:

- `--no-nightlight`: do not install the service that couples grayscale to Night Light
- `--no-restart`: do not restart `plasmashell`; the icon appears after the next login

To avoid two similar icons, hide "Brightness and Color" in the system tray settings.

`./uninstall.sh` removes everything. The grayscale effect keeps its current state.

| File | Purpose |
|---|---|
| `~/.local/share/plasma/plasmoids/io.github.blackcube4.displaymenu/` | the menu |
| `~/.local/bin/grayscale-toggle` | switches the effect, sets the intensity |
| `~/.local/bin/grayscale-follow-nightlight` | Night Light coupling |
| `~/.config/systemd/user/grayscale-follow-nightlight.service` | starts the coupling with the Plasma session |
| `~/.local/share/applications/grayscale-toggle.desktop` | global shortcut |

## Technical notes

- **Brightness, keyboard backlight and dark mode** use the QML module of Plasma's own "Brightness and Color" applet (`org.kde.plasma.private.brightnesscontrolplugin`). It is private API, so `BrightnessSection.qml` and `DarkModeTile.qml` are loaded separately: if a Plasma update changes the module, only these parts disappear. The applet itself is compiled into powerdevil and cannot be extended.
- **Dark mode** applies the global theme set in `kdeglobals` (`[KDE] DefaultLightLookAndFeel` and `DefaultDarkLookAndFeel`), including its icons and cursor.
- **Night Light** writes the settings of System Settings (`kwinrc`, `[NightColor] NightTemperature` and `Active`) with `--notify`, so KWin applies them at once. During the day the temperature only affects the next evening.
- **Grayscale** is KWin's effect `colorblindnesscorrection` in mode 3. `grayscale-toggle` writes the same keys as System Settings and loads, unloads or reconfigures the effect over D-Bus, so both always show the same state.
- **The coupling** listens to `PropertiesChanged` on `/org/kde/KWin/NightLight`. The intensity follows `targetTemperature`: 0 at the day temperature, the chosen intensity at the night temperature. Pausing Night Light turns grayscale off at once. Switching grayscale by hand sticks until the next evening or morning, changing the intensity during a fade ends the fade. During a fade the chosen intensity is kept in `~/.local/state/grayscale-toggle-fade`, so a logout does not lose it.
- **Screen off and layout** call the actions behind the global shortcuts of powerdevil and kscreen through `org.kde.kglobalaccel`.

## License

[GPL-2.0-or-later](LICENSE)
