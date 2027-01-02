// Анимированный индикатор громкости поверх всего (единый стиль Nothing / Naomi с точечной иконкой).
// Плавно выезжает сверху, анимирует ширину янтарной полоски и мягко уходит через 1,6 с.
import QtQuick
import Naomi.Ui

Rectangle {
    id: root
    property bool shown: false
    function show() {
        shown = true
        hide.restart()
    }

    width: 256
    height: 48
    radius: 24
    color: Theme.panel
    border.width: 1
    border.color: shown ? Theme.amberEdge : Theme.line
    opacity: shown ? 1 : 0
    scale: shown ? 1.0 : 0.88
    transform: Translate {
        y: root.shown ? 0 : -14
        Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
    }
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }
    Timer { id: hide; interval: 1600; onTriggered: root.shown = false }

    readonly property bool muted: !!(naomiPhone && naomiPhone.audio && naomiPhone.audio.muted)
    readonly property int volPct: (naomiPhone && naomiPhone.audio && naomiPhone.audio.volume !== undefined) ? Math.round(naomiPhone.audio.volume) : 0
    readonly property real level: muted ? 0 : Math.max(0, Math.min(1, volPct / 100))
    property bool primed: false
    Component.onCompleted: Qt.callLater(() => { if (root) root.primed = true })
    onLevelChanged: if (primed && naomiPower.displayOn) show()
    onMutedChanged: if (primed && naomiPower.displayOn) show()

    DotIcon {
        id: spk
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        name: root.muted || root.level <= 0.001 ? "volume_off" : "volume_up"
        p: 1.5
        color: root.muted ? Theme.muted : Theme.amber
        accent: Theme.amber
    }

    Rectangle {
        id: track
        anchors.left: spk.right; anchors.leftMargin: 12
        anchors.right: percent.left; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        height: 6; radius: 3
        color: Theme.surfaceHigh
        Rectangle {
            height: parent.height
            radius: 3
            width: parent.width * root.level
            color: root.muted ? Theme.dim : Theme.amber
            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
    }

    Text {
        id: percent
        anchors.right: parent.right; anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        horizontalAlignment: Text.AlignRight
        text: root.muted ? "—" : root.volPct + "%"
        font.family: Theme.term
        font.pixelSize: 11
        color: root.muted ? Theme.dim : Theme.amber
    }
}
