// HUD разработчика поверх всего: кадры по present-fence, температура, ток батареи (их HUD спрашивает у
// службы naomid раз в секунду, пока виден). Под строкой состояния. Включается в шторке или «Настройках».
// Покой (кадров < 20 в секунду) — экран не рисуется, потому что ничего не меняется: так и задумано.
import QtQuick
import Naomi.Ui

Rectangle {
    id: root
    readonly property bool idle: naomiDisplay.fps < 20
    property var sample: ({ currentMa: 0, cpuC: 0, skinC: 0 })
    height: line.height + 8
    radius: 4
    color: Qt.rgba(0, 0, 0, 0.62)
    border.color: Theme.amberFaint
    border.width: 1

    Text {
        id: line
        anchors.centerIn: parent
        width: parent.width - 12
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        font.family: Theme.mono
        font.pixelSize: 10
        color: root.idle ? Theme.dim : Theme.muted
        text: naomiDisplay.refreshHz.toFixed(0) + Lang.t("Гц ", "Hz ")
              + (root.idle ? Lang.t("покой", "idle") : naomiDisplay.fps.toFixed(0) + Lang.t("к/с p95 ", "fps p95 ") + naomiDisplay.p95Ms.toFixed(1))
              + Lang.t(" проп ", " drop ") + naomiDisplay.drops
              + " · CPU " + (root.sample && root.sample.cpuC != null ? root.sample.cpuC.toFixed(0) : "—") + Lang.t("° кор ", "° case ") + (root.sample && root.sample.skinC != null ? root.sample.skinC.toFixed(0) : "—")
              + "° · " + (root.sample && root.sample.currentMa != null ? root.sample.currentMa : "—") + Lang.t("мА", "mA")
    }

    property bool alive: true
    Component.onDestruction: alive = false
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.visible && naomiPower.displayOn
        onTriggered: if (naomiPhone && naomiPhone.battery) naomiPhone.battery.call("Sample", [], s => { if (root && root.alive && s) root.sample = s })
    }
}
