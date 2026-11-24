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
    readonly property bool german: Qt.locale().name.startsWith("de")

    property bool grayscaleOn: false
    property int intensity: 100     // percent, 5..100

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

    function refresh() {
        callKWinEffects("isEffectLoaded", value => root.grayscaleOn = value === true);
    }

    function showOsd(text) {
        DBus.SessionBus.asyncCall({
            service: "org.kde.plasmashell",
            path: "/org/kde/osdService",
            iface: "org.kde.osdService",
            member: "showText",
            arguments: [new DBus.string("color-management"), new DBus.string(text)],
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

    function toggle() { setGrayscale(!grayscaleOn) }

    function changeIntensity(percent, withOsd) {
        const value = Math.max(5, Math.min(100, Math.round(percent)));
        if (value === intensity) {
            return;
        }
        intensity = value;
        if (withOsd) {
            showOsd(tr("Grayscale intensity ", "Graustufen-Intensität ") + value + " %");
        }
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

    // Picks up changes made by the keyboard shortcut, the Night Light coupling or System Settings
    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: readIntensity()
    onExpandedChanged: () => {
        if (root.expanded) readIntensity();
    }

    Plasmoid.icon: "color-management"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    Plasmoid.title: tr("Grayscale", "Graustufen")
    toolTipMainText: tr("Grayscale", "Graustufen")
    toolTipSubText: (grayscaleOn ? tr("On", "An") : tr("Off", "Aus"))
        + ", " + tr("intensity", "Intensität") + " " + intensity + " %\n"
        + tr("Middle-click: switch on/off (Meta+Shift+G)\nScroll: intensity",
             "Mittelklick: an/aus (Meta+Shift+G)\nScrollen: Intensität")

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.tr("Configure Color Correction…", "Farbkorrektur einrichten …")
            icon.name: "preferences-desktop-accessibility"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_access")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Night Light…", "Nachtfarben einrichten …")
            icon.name: "redshift-status-on"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_nightlight")
        },
        PlasmaCore.Action {
            text: root.tr("Configure Shortcuts…", "Tastenkürzel einrichten …")
            icon.name: "preferences-desktop-keyboard-shortcut"
            onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_keys")
        }
    ]

    // Standard tray behaviour: left click opens the popup, right click shows the context menu
    // (handled by the system tray), middle click toggles.
    compactRepresentation: MouseArea {
        id: mouseArea
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        property real wheelDelta: 0

        onContainsMouseChanged: if (containsMouse) root.readIntensity()
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) {
                root.toggle();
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
                root.changeIntensity(root.intensity + steps, true);
            }
        }

        Kirigami.Icon {
            anchors.fill: parent
            source: Plasmoid.icon
            active: mouseArea.containsMouse
            opacity: root.grayscaleOn ? 1.0 : 0.5 // dimmed while off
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

            // Same layout as the items in "Brightness and Color":
            // icon on the left, title and value on top, control underneath
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.gridUnit

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: Kirigami.Units.iconSizes.medium
                    implicitHeight: Kirigami.Units.iconSizes.medium
                    source: "color-management"
                    opacity: root.grayscaleOn ? 1.0 : 0.5
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: root.tr("Grayscale", "Graustufen")
                            elide: Text.ElideRight
                        }
                        PlasmaComponents.Switch {
                            checked: root.grayscaleOn
                            onToggled: root.setGrayscale(checked)
                            Accessible.name: root.tr("Grayscale", "Graustufen")
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: root.tr("Intensity", "Intensität")
                            opacity: 0.7
                        }
                        PlasmaComponents.Label {
                            text: root.intensity + " %"
                            opacity: 0.7
                        }
                    }

                    PlasmaComponents.Slider {
                        id: slider
                        Layout.fillWidth: true
                        from: 5
                        to: 100
                        // no stepSize: it would draw a tick mark for every step
                        onMoved: root.changeIntensity(value, false)
                        Accessible.name: root.tr("Intensity", "Intensität")
                        // Dragging would break a plain "value:" binding, so keep it in sync this way
                        Binding on value {
                            value: root.intensity
                            when: !slider.pressed
                        }
                    }

                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        text: root.tr("Switches on and off together with Night Light. Middle-click the icon to toggle, scroll on it to change the intensity.",
                                      "Schaltet sich mit Nachtfarben an und aus. Mittelklick auf das Symbol schaltet um, Scrollen ändert die Intensität.")
                        wrapMode: Text.WordWrap
                        font: Kirigami.Theme.smallFont
                        opacity: 0.7
                    }
                }
            }
        }
    }
}
