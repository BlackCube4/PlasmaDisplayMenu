import QtQuick
import org.kde.plasma.private.brightnesscontrolplugin as Brightness

// Private API like BrightnessSection.qml, therefore loaded separately as well
ActionTile {
    required property var tr

    text: tr("Dark Mode", "Dunkel")
    tip: tr("Switch between the light and dark global theme", "Zwischen hellem und dunklem Design wechseln")
    icon.name: "lighttable"
    checkable: true
    checked: Brightness.DarkModeControl.darkMode
    onToggled: Brightness.DarkModeControl.darkMode = checked
}
