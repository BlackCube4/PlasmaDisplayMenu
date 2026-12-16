import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.brightnesscontrolplugin as Brightness

// Screen brightness and keyboard backlight, using the backend of Plasma's own applet.
// That module is private API. Everything that needs it is in this file, which main.qml loads
// separately: if a Plasma update changes the module, only this section disappears.
ColumnLayout {
    id: section

    required property var tr

    spacing: Kirigami.Units.largeSpacing

    Brightness.ScreenBrightnessControl {
        id: screens
    }
    Brightness.KeyboardBrightnessControl {
        id: keyboard
    }

    Repeater {
        model: screens.displays
        delegate: ControlRow {
            required property string displayName
            required property string label
            required property int brightness
            required property int maxBrightness

            title: screens.displays.rowCount() > 1 ? label : section.tr("Brightness", "Helligkeit")
            iconSource: "brightness-high-symbolic"
            settingsModule: "kcm_kscreen"
            settingsTip: section.tr("Configure Displays…", "Anzeigen einrichten …")
            valueText: Math.round(brightness / Math.max(1, maxBrightness) * 100) + " %"
            // Not completely dark, like Plasma's own slider
            from: Math.min(1, maxBrightness / 100)
            to: maxBrightness
            value: brightness
            onMoved: value => screens.setBrightness(displayName, Math.round(value))
        }
    }

    ControlRow {
        visible: keyboard.isBrightnessAvailable
        title: section.tr("Keyboard Backlight", "Tastaturbeleuchtung")
        iconSource: "input-keyboard-brightness"
        settingsModule: "kcm_powerdevilprofilesconfig"
        settingsTip: section.tr("Configure Power Management…", "Energieverwaltung einrichten …")
        valueText: Math.round(keyboard.brightness / Math.max(1, keyboard.brightnessMax) * 100) + " %"
        to: keyboard.brightnessMax
        value: keyboard.brightness
        onMoved: value => keyboard.brightness = Math.round(value)
    }
}
