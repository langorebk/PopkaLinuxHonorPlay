// Меню питания (единый стиль Nothing / Naomi: токены Theme + точечные DotIcon).
import QtQuick
import Naomi.Ui

Item {
    id: menu
    anchors.fill: parent
    property bool open: false
    signal dismissed()
    signal takeShot()
    signal stopAllSandboxes()

    visible: open || fade.running
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { id: fade; duration: 180; easing.type: Theme.easing } }

    Rectangle {
        anchors.fill: parent
        color: Theme.canvas
        opacity: 0.78
        MouseArea { anchors.fill: parent; onClicked: menu.dismissed() }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.max(0, Math.min(310, parent.width - 48))
        height: col.implicitHeight + 32
        radius: Theme.radiusLg
        color: Theme.panel
        border.width: 1
        border.color: Theme.line
        scale: menu.open ? 1.0 : 0.92
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        Column {
            id: col
            x: 16; y: 16
            width: Math.max(0, parent.width - 32)
            spacing: 10

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Lang.t("ПИТАНИЕ И ДЕЙСТВИЯ", "POWER & ACTIONS")
                font.family: Theme.term
                font.pixelSize: 10
                font.letterSpacing: 1.5
                color: Theme.muted
            }

            Repeater {
                model: [
                    { key: "shot",     icon: "screenshot", label: Lang.t("Скриншот экрана", "Screenshot"),         danger: false, accent: true },
                    { key: "sleep",    icon: "bedtime",    label: Lang.t("Выключить экран", "Sleep"),              danger: false, accent: false },
                    { key: "reboot",   icon: "restart",    label: Lang.t("Перезагрузка", "Reboot"),                danger: false, accent: false },
                    { key: "fastboot", icon: "power",      label: Lang.t("В режим Fastboot", "Reboot Fastboot"),   danger: true,  accent: false },
                    { key: "cancel",   icon: "close",      label: Lang.t("Отмена", "Cancel"),                      danger: false, accent: false }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property color fg: modelData.danger ? Theme.bad : modelData.accent ? Theme.amber : (modelData.key === "cancel" ? Theme.muted : Theme.text)
                    width: col.width
                    height: 46
                    radius: Theme.radiusMd
                    color: btnMa.pressed ? (modelData.danger ? Theme.badBg : Theme.surfacePressed) : Theme.surface
                    border.width: 1
                    border.color: btnMa.pressed ? (modelData.danger ? Theme.badEdge : Theme.amberEdge) : (modelData.danger ? Theme.badEdge : Theme.line)

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 12
                        DotIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: modelData.icon
                            p: 1.5
                            color: parent.parent.fg
                            accent: modelData.danger ? Theme.bad : Theme.amber
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            font.family: Theme.soft
                            font.variableAxes: Theme.softAxes
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            color: parent.parent.fg
                        }
                    }

                    MouseArea {
                        id: btnMa
                        anchors.fill: parent
                        enabled: menu.open
                        onClicked: {
                            const k = modelData.key
                            menu.dismissed()
                            if (k === "shot") menu.takeShot()
                            else if (k === "sleep") naomiPower.sleep()
                            else if (k === "reboot" && naomiPhone && naomiPhone.system) naomiPhone.system.call("Reboot")
                            else if (k === "fastboot" && naomiPhone && naomiPhone.system) naomiPhone.system.call("RebootBootloader")
                        }
                    }
                }
            }
        }
    }
}
