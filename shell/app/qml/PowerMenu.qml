// Современное меню питания (Android 15 стиль, единая палитра Nothing / Naomi):
// Скриншот, Закрыть все песочницы, Перезагрузка, Fastboot, Отмена.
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
    Behavior on opacity { NumberAnimation { id: fade; duration: 180; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.78
        MouseArea { anchors.fill: parent; onClicked: menu.dismissed() }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.max(0, Math.min(310, parent.width - 48))
        height: col.implicitHeight + 32
        radius: 26
        color: "#0f0f0f"
        border.width: 1
        border.color: "#2f2f2f"
        scale: menu.open ? 1.0 : 0.92
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        Column {
            id: col
            x: 16; y: 16
            width: parent.width - 32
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
                    { key: "shot", label: Lang.t("Скриншот экрана", "Screenshot"), color: Theme.amber },
                    { key: "stop", label: Lang.t("Закрыть все APK", "Stop all APKs"), color: Theme.text },
                    { key: "reboot", label: Lang.t("Перезагрузка", "Reboot"), color: Theme.text },
                    { key: "fastboot", label: Lang.t("В режим Fastboot", "Reboot to Fastboot"), color: "#d96b6b" },
                    { key: "cancel", label: Lang.t("Отмена", "Cancel"), color: Theme.muted }
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: col.width
                    height: 46
                    radius: 16
                    color: btnMa.pressed ? "#262014" : "#171717"
                    border.width: 1
                    border.color: btnMa.pressed ? Theme.amber : "#2b2b2b"
                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.soft
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        color: modelData.color
                    }
                    MouseArea {
                        id: btnMa
                        anchors.fill: parent
                        enabled: menu.open
                        onClicked: {
                            const k = modelData.key
                            menu.dismissed()
                            if (k === "shot") menu.takeShot()
                            else if (k === "stop") menu.stopAllSandboxes()
                            else if (k === "reboot" && naomiPhone && naomiPhone.system) naomiPhone.system.call("Reboot")
                            else if (k === "fastboot" && naomiPhone && naomiPhone.system) naomiPhone.system.call("RebootBootloader")
                        }
                    }
                }
            }
        }
    }
}
