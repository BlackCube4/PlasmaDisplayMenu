import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils
import org.kde.plasma.components as PlasmaComponents

// One control: icon on the left (opens the matching settings page), title with value
// and switch on top, slider underneath, optional status line below
RowLayout {
    id: row

    required property string title
    required property string iconSource
    property string valueText: ""
    property string statusText: ""
    property string settingsModule: ""
    property string settingsTip: ""
    property alias extra: extraSlot.data // small control between value and switch
    property bool switchVisible: false
    property bool switchChecked: false
    property real from: 0
    property real to: 100
    property real value: 0

    signal switched(bool on)
    signal moved(real value)

    Layout.fillWidth: true
    spacing: Kirigami.Units.smallSpacing * 2

    PlasmaComponents.ToolButton {
        Layout.alignment: Qt.AlignTop
        icon.name: row.iconSource
        icon.width: Kirigami.Units.iconSizes.smallMedium
        icon.height: Kirigami.Units.iconSizes.smallMedium
        display: PlasmaComponents.AbstractButton.IconOnly
        text: row.settingsTip
        opacity: row.switchVisible && !row.switchChecked ? 0.5 : 1
        onClicked: KCMUtils.KCMLauncher.openSystemSettings(row.settingsModule)
        PlasmaComponents.ToolTip {
            text: row.settingsTip
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: row.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                visible: row.valueText !== ""
                text: row.valueText
                opacity: 0.7
            }
            RowLayout {
                id: extraSlot
                visible: children.length > 0
            }
            PlasmaComponents.Switch {
                id: toggle
                visible: row.switchVisible
                onToggled: row.switched(checked)
                Accessible.name: row.title
                Binding on checked {
                    value: row.switchChecked
                }
            }
        }

        PlasmaComponents.Slider {
            id: slider
            Layout.fillWidth: true
            from: row.from
            to: row.to
            // no stepSize: it would draw a tick mark for every step
            onMoved: row.moved(value)
            Accessible.name: row.title
            // Dragging would break a plain "value:" binding, so keep it in sync this way
            Binding on value {
                value: row.value
                when: !slider.pressed
            }
        }

        PlasmaComponents.Label {
            visible: text !== ""
            Layout.fillWidth: true
            text: row.statusText
            textFormat: Text.PlainText
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            elide: Text.ElideRight
        }
    }
}
