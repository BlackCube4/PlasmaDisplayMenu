import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

// Quick action in the bottom row: icon with a short label underneath
PlasmaComponents.ToolButton {
    id: tile

    property string tip: ""

    Layout.fillWidth: true
    Layout.preferredWidth: 1 // equal widths
    display: PlasmaComponents.AbstractButton.TextUnderIcon
    icon.width: Kirigami.Units.iconSizes.smallMedium
    icon.height: Kirigami.Units.iconSizes.smallMedium
    font: Kirigami.Theme.smallFont

    PlasmaComponents.ToolTip {
        text: tile.tip
        visible: tile.hovered && tile.tip !== ""
    }
}
