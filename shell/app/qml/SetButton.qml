// Кнопка действия в листах «Настроек» (подключить, забыть, отмена): плашка 52 точки. accent — главное действие.
import QtQuick
import Naomi.Ui

Rectangle {
    id: root
    property string text
    property bool accent: false     // enabled: false — тусклая и не нажимается (свойство Item)
    signal clicked()
    implicitHeight: 52
    implicitWidth: caption.implicitWidth + 40
    radius: 16
    color: accent ? Theme.amber : Theme.surfacePressed
    scale: btnTap.pressed ? 0.96 : 1.0
    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
    opacity: !enabled ? 0.4 : 1 - 0.3 * flash.level   // отклик — после отпускания (TapFlash)
    TapFlash { id: flash }
    Text {
        id: caption
        anchors.centerIn: parent
        width: Math.max(0, root.width - 12)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.text
        font.family: Theme.soft
        font.variableAxes: Theme.softAxes
        font.pixelSize: 17
        font.weight: Font.Medium
        color: root.accent ? Theme.canvas : Theme.text
    }
    TapHandler { id: btnTap; onTapped: { flash.go(); root.clicked() } }
}
