// Значок «Настроек» и системных строк — единый точечный стиль Nothing/Naomi (DotIcon).
import QtQuick
import Naomi.Ui

Item {
    id: iconRoot
    property string name
    property int size: 26
    property color color: Theme.muted
    property color accent: Theme.amber
    width: size
    height: size

    DotIcon {
        anchors.centerIn: parent
        name: iconRoot.name
        p: Math.max(1.2, iconRoot.size / 13.0)
        color: iconRoot.color
        accent: iconRoot.accent
    }
}
