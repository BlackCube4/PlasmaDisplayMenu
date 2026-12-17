import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.workspace.dbus as DBus
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property string effectName: "colorblindnesscorrection"
    readonly property string toggleCommand: "\"$HOME/.local/bin/grayscale-toggle\""
    readonly property string readIntensityCommand:
        "kreadconfig6 --file kwinrc --group Effect-colorblindnesscorrection --key Intensity --default 1"
    readonly property string readNightLightCommand:
        "kreadconfig6 --file kwinrc --group NightColor --key NightTemperature --default 4500; "
        + "kreadconfig6 --file kwinrc --group NightColor --key Active --default false; "
        + "systemctl --user is-enabled " + followService + " || true; "
        + "busctl --user --json=short get-property org.kde.KWin /org/kde/KWin/NightLight org.kde.KWin.NightLight"
        + " daylight inhibited previousTransitionDateTime previousTransitionDuration scheduledTransitionDateTime"
    readonly property string followService: "grayscale-follow-nightlight.service"
    readonly property bool german: Qt.locale().name.startsWith("de")

    property bool grayscaleOn: false
    property int intensity: 100     // percent, 5..100
    property int nightTemperature: 4500 // Kelvin, 1000..6500
    property bool nightLightEnabled: false
    property string nightLightStatus: ""
    property bool followInstalled: false
    property bool followNightLight: false

    // Intensity writes are throttled, not debounced: the first change is applied at once,
    // further changes while a write is running are merged into one follow-up write.
    property bool writing: false
    property bool writePending: false
    property int writeCounter: 0

    function tr(en, de) { return german ? de : en }

    function callKWinEffects(member, onReply) {
        const reply = DBus.SessionBus.asyncCall({
            service: "org.kde.KWin",
            path: "/Effects",
            iface: "org.kde.kwin.Effects",
            member: member,
            arguments: [new DBus.string(effectName)],
            signature: "(s)"
        });
        reply.finished.connect(() => {
            if (onReply && !reply.isError) {
                onReply(reply.value);
            }
            reply.destroy();
        });
    }

    // Calls an action that also has a global shortcut, e.g. to turn off the screen
    function invokeShortcut(component, action) {
        DBus.SessionBus.asyncCall({
            service: "org.kde.kglobalaccel",
            path: "/component/" + component,
            iface: "org.kde.kglobalaccel.Component",
            member: "invokeShortcut",
            arguments: [new DBus.string(action)],
            signature: "(s)"
        });
    }

    function adjustBrightness(ratio) {
        DBus.SessionBus.asyncCall({
            service: "org.kde.ScreenBrightness",
            path: "/org/kde/ScreenBrightness",
            iface: "org.kde.ScreenBrightness",
            member: "AdjustBrightnessRatio",
            arguments: [new DBus.double(ratio), new DBus.uint32(0)],
            signature: "(du)"
        });
    }

    function setFollowNightLight(on) {
        followNightLight = on;
        writeCounter++;
        executable.connectSource("systemctl --user " + (on ? "enable" : "disable") + " --now "
                                 + followService + " # follow " + writeCounter);
    }

    // Values as printed by readNightLightCommand
    function describeNightLight(values) {
        if (!nightLightEnabled || values.length < 5) {
            return "";
        }
        const [daylight, paused, previous, duration, next] = values;
        const time = seconds => new Date(seconds * 1000).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
        const transitionEnd = previous + duration / 1000;
        if (paused) {
            return tr("Paused", "Pausiert");
        }
        if (Date.now() / 1000 < transitionEnd) {
            return daylight ? tr("Getting cooler until ", "Wird kühler bis ") + time(transitionEnd)
                            : tr("Getting warmer until ", "Wird wärmer bis ") + time(transitionEnd);
        }
        return daylight ? tr("Starts at ", "Beginnt um ") + time(next)
                        : tr("Night until ", "Nacht bis ") + time(next);
    }

    function refresh() {
        callKWinEffects("isEffectLoaded", value => root.grayscaleOn = value === true);
    }

    function showOsd(icon, text) {
        DBus.SessionBus.asyncCall({
            service: "org.kde.plasmashell",
            path: "/org/kde/osdService",
            iface: "org.kde.osdService",
            member: "showText",
            arguments: [new DBus.string(icon), new DBus.string(text)],
            signature: "(ss)"
        });
    }

    function readIntensity() {
        if (!writing) {
            executable.connectSource(readIntensityCommand);
        }
    }

    function setGrayscale(on) {
        grayscaleOn = on; // instant feedback, corrected by refresh()
        executable.connectSource(toggleCommand + (on ? " on" : " off"));
    }

    // The night temperature of System Settings > Night Light. KWin applies a change at once
    // while Night Light is active, during the day it only affects the next evening.
    function changeNightTemperature(kelvin) {
        const value = Math.round(kelvin / 50) * 50;
        if (value !== nightTemperature) {
            nightTemperature = value;
            temperatureWrite.start();
        }
    }

    Timer {
        id: temperatureWrite
        interval: 100 // at most ten writes per second while dragging
        onTriggered: {
            root.writeCounter++;
            executable.connectSource("kwriteconfig6 --notify --file kwinrc --group NightColor --key NightTemperature "
                                     + root.nightTemperature + " # temperature " + root.writeCounter);
        }
    }

    // Short delay, so that releasing the mouse does not wake the screen up again
    Timer {
        id: screenOff
        interval: 500
        onTriggered: root.invokeShortcut("org_kde_powerdevil", "Turn Off Screen")
    }

    function readNightLight() {
        executable.connectSource(readNightLightCommand);
    }

    function setNightLight(on) {
        nightLightEnabled = on;
        writeCounter++;
        executable.connectSource("kwriteconfig6 --notify --file kwinrc --group NightColor --key Active "
                                 + on + " # temperature " + writeCounter);
    }

    // The OSD gives feedback during the day, when Night Light does not change the colors
    function toggleNightLight() {
        setNightLight(!nightLightEnabled);
        if (nightLightEnabled) {
            showOsd("redshift-status-on", tr("Night Light on", "Nachtlicht an"));
        } else {
            showOsd("redshift-status-off", tr("Night Light off", "Nachtlicht aus"));
        }
    }

    function changeIntensity(percent) {
        const value = Math.max(5, Math.min(100, Math.round(percent)));
        if (value === intensity) {
            return;
        }
        intensity = value;
        if (writing) {
            writePending = true;
        } else {
            writeIntensity();
        }
    }

    function writeIntensity() {
        writing = true;
        writePending = false;
        writeCounter++;
        // The trailing shell comment keeps every source name unique, so identical values still run
        executable.connectSource("kwriteconfig6 --file kwinrc --group Effect-" + effectName
                                 + " --key Intensity " + (intensity / 100).toFixed(2)
                                 + " # " + writeCounter);
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source);
            if (source === root.readIntensityCommand) {
                const value = Math.round(parseFloat(data.stdout) * 100);
                if (!isNaN(value) && !root.writing) {
                    root.intensity = value;
                }
            } else if (source === root.readNightLightCommand) {
                const lines = data.stdout.trim().split("\n");
                const kelvin = parseInt(lines[0]);
                if (!isNaN(kelvin) && !temperatureWrite.running) {
                    root.nightTemperature = kelvin;
                }
                root.nightLightEnabled = lines[1] === "true";
                root.followInstalled = ["enabled", "disabled"].includes(lines[2]);
                root.followNightLight = lines[2] === "enabled";
                const values = [];
                for (const line of lines.filter(line => line.startsWith("{"))) {
                    values.push(JSON.parse(line).data);
                }
                root.nightLightStatus = root.describeNightLight(values);
            } else if (source.includes("# temperature ")) {
                // KWin watches the file, only the status line may have changed
                root.readNightLight();
            } else if (source.includes("# follow ")) {
                root.readNightLight();
            } else if (source.startsWith("kwriteconfig6")) {
                if (root.grayscaleOn) {
                    root.callKWinEffects("reconfigureEffect");
                }
                root.writing = false;
                if (root.writePending) {
                    root.writeIntensity();
                }
            } else {
                root.refresh();
            }
        }
    }

    // Picks up changes made by grayscale-toggle, the Night Light coupling or System Settings
    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: {
        readIntensity();
        readNightLight();
    }
    onExpandedChanged: () => {
        if (root.expanded) {
            readIntensity();
            readNightLight();
        }
    }

    Plasmoid.icon: "video-display-brightness"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    Plasmoid.title: tr("Display", "Anzeige")
    toolTipMainText: tr("Display", "Anzeige")
    toolTipSubText: tr("Night Light", "Nachtlicht") + ": " + (nightLightEnabled ? nightTemperature + " K" : tr("off", "aus")) + "\n"
        + tr("Grayscale", "Graustufen") + ": " + (grayscaleOn ? intensity + " %" : tr("off", "aus")) + "\n"
        + tr("Scroll: brightness\nMiddle-click: Night Light",
             "Scrollen: Helligkeit\nMittelklick: Nachtlicht")

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.tr("Grayscale Follows Night Light", "Graustufen folgen dem Nachtlicht")
            icon.name: "link"
            checkable: true
            checked: root.followNightLight
            visible: root.followInstalled
            onTriggered: root.setFollowNightLight(!root.followNightLight)
        },
        PlasmaCore.Action {
            isSeparator: true
        },
        PlasmaCore.Action {
            text: root.tr("Configure Displays…", "Anzeigen einrichten …")
            icon.name: "preferences-desktop-display"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_kscreen")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Night Light…", "Nachtlicht einrichten …")
            icon.name: "redshift-status-on"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_nightlight")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Day-Night Cycle…", "Tag-Nacht-Zyklus einrichten …")
            icon.name: "clock"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_nighttime")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Color Correction…", "Farbkorrektur einrichten …")
            icon.name: "preferences-desktop-accessibility"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_access")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Global Theme…", "Globales Design einrichten …")
            icon.name: "preferences-desktop-theme-global"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_lookandfeel")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Shortcuts…", "Tastenkürzel einrichten …")
            icon.name: "preferences-desktop-keyboard-shortcut"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_keys")
        }
    ]

    // Standard tray behaviour: left click opens the popup, right click shows the context menu
    // (handled by the system tray), middle click toggles Night Light.
    compactRepresentation: MouseArea {
        id: mouseArea
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        property real wheelDelta: 0

        onContainsMouseChanged: if (containsMouse) {
            root.readIntensity();
            root.readNightLight();
        }
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) {
                root.toggleNightLight();
            } else {
                root.expanded = !root.expanded;
            }
        }
        onWheel: wheel => {
            // One mouse wheel notch (120) = 5 %; touchpads send small deltas, 1 % per 24 units
            let delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : -wheel.angleDelta.x;
            if (wheel.inverted) {
                delta = -delta;
            }
            wheelDelta += delta;
            const steps = Math.trunc(wheelDelta / 24);
            if (steps !== 0) {
                wheelDelta -= steps * 24;
                root.adjustBrightness(steps / 100);
            }
        }

        Kirigami.Icon {
            anchors.fill: parent
            source: Plasmoid.icon
            active: mouseArea.containsMouse
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 14
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredHeight: content.implicitHeight + Kirigami.Units.largeSpacing * 2
        collapseMarginsHint: true

        ColumnLayout {
            id: content
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: Kirigami.Units.largeSpacing
            }
            spacing: Kirigami.Units.largeSpacing

            Loader {
                Layout.fillWidth: true
                visible: status === Loader.Ready
                Component.onCompleted: setSource("BrightnessSection.qml", { tr: root.tr })
            }

            ControlRow {
                title: root.tr("Night Light", "Nachtlicht")
                iconSource: "redshift-status-on"
                settingsModule: "kcm_nightlight"
                settingsTip: root.tr("Configure Night Light…", "Nachtlicht einrichten …")
                statusText: root.nightLightStatus
                valueText: root.nightTemperature + " K"
                switchVisible: true
                switchChecked: root.nightLightEnabled
                onSwitched: on => root.setNightLight(on)
                from: 1000
                to: 6500
                value: root.nightTemperature
                onMoved: value => root.changeNightTemperature(value)
            }

            ControlRow {
                title: root.tr("Grayscale", "Graustufen")
                iconSource: "color-mode-black-white"
                settingsModule: "kcm_access"
                settingsTip: root.tr("Configure Color Correction…", "Farbkorrektur einrichten …")
                extra: PlasmaComponents.ToolButton {
                    visible: root.followInstalled
                    icon.name: "link"
                    icon.width: Kirigami.Units.iconSizes.small
                    icon.height: Kirigami.Units.iconSizes.small
                    display: PlasmaComponents.AbstractButton.IconOnly
                    text: root.tr("Follow Night Light", "Dem Nachtlicht folgen")
                    checkable: true
                    checked: root.followNightLight
                    onToggled: root.setFollowNightLight(checked)
                    PlasmaComponents.ToolTip {
                        text: root.tr("Fade in and out together with Night Light", "Mit dem Nachtlicht ein- und ausblenden")
                    }
                }
                valueText: root.intensity + " %"
                switchVisible: true
                switchChecked: root.grayscaleOn
                onSwitched: on => root.setGrayscale(on)
                from: 5
                to: 100
                value: root.intensity
                onMoved: value => root.changeIntensity(value)
            }

            Kirigami.Separator {
                Layout.fillWidth: true
                opacity: 0.5
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Loader {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    visible: status === Loader.Ready
                    Component.onCompleted: setSource("DarkModeTile.qml", { tr: root.tr })
                }
                ActionTile {
                    text: root.tr("Layout", "Ausgabe")
                    tip: root.tr("Choose how to use external screens", "Auswählen, wie externe Bildschirme genutzt werden")
                    icon.name: "osd-duplicate"
                    onClicked: {
                        root.expanded = false;
                        root.invokeShortcut("org_kde_kscreen_desktop", "ShowOSD");
                    }
                }
                ActionTile {
                    text: root.tr("Screen Off", "Ausschalten")
                    tip: root.tr("Turn off the screen until the next input", "Bildschirm bis zur nächsten Eingabe ausschalten")
                    icon.name: "system-shutdown-symbolic"
                    onClicked: {
                        root.expanded = false;
                        screenOff.start();
                    }
                }
                ActionTile {
                    text: root.tr("Options", "Optionen")
                    tip: root.tr("Resolution, scale and refresh rate", "Auflösung, Skalierung und Bildwiederholrate")
                    icon.name: "configure"
                    onClicked: {
                        root.expanded = false;
                        KCMUtils.KCMLauncher.openSystemSettings("kcm_kscreen");
                    }
                }
            }
        }
    }
}
