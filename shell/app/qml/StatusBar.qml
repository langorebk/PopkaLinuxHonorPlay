// Строка состояния с учётом центральной чёлки Honor Play COR-L29 (свободна зона ~108..285 dp).
// Левое ухо: время (в приложениях) / дата (на главном) + компактные точки режимов (DND, Эко, Камера).
// Правое ухо: точечные значки Wi-Fi, звук/сигнал и горизонтальная батарея Android с процентом.
import QtQuick
import Naomi.Ui

Item {
    id: bar
    property date now: new Date()
    height: Theme.statusBarHeight

    readonly property var daysEn: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    readonly property var daysRu: ["ВС", "ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ"]
    readonly property var monsEn: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    readonly property var monsRu: ["ЯНВ", "ФЕВ", "МАР", "АПР", "МАЯ", "ИЮН", "ИЮЛ", "АВГ", "СЕН", "ОКТ", "НОЯ", "ДЕК"]

    readonly property bool wifiOn: !!(naomiPhone && naomiPhone.wifi && naomiPhone.wifi.state === "connected")
    readonly property bool btOn: !!(naomiPhone && naomiPhone.bluetooth && naomiPhone.bluetooth.powered)
    readonly property bool btConn: !!(naomiPhone && naomiPhone.bluetooth && naomiPhone.bluetooth.devices && naomiPhone.bluetooth.devices.some(d => d && d.connected))
    readonly property bool cellOn: !!(naomiPhone && naomiPhone.cell && (naomiPhone.cell.state === "registered" || naomiPhone.cell.state === "roaming"))
    readonly property int cellBars: cellOn ? Theme.signalLevel(naomiPhone.cell.strength ?? 0) : 0
    readonly property bool audioMuted: !!(naomiPhone && naomiPhone.audio && naomiPhone.audio.muted)
    readonly property bool batCharging: !!(naomiPhone && naomiPhone.battery && naomiPhone.battery.charging)
    readonly property real charge: Math.max(0, Math.min(1, ((naomiPhone && naomiPhone.battery ? naomiPhone.battery.percent : 0) ?? 0) / 100))
    readonly property int batPct: Math.round(charge * 100)
    property bool camActive: false
    property real home: 0           // 0 — время, 1 — дата (главный экран)

    // Левое ухо (<= 94 dp)
    Item {
        x: Theme.pageMargin
        width: 94
        height: parent.height
        clip: true

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            Item {
                width: Math.min(72, Math.max(timeTxt.implicitWidth, dateTxt.implicitWidth))
                height: 20
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    id: dateTxt
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 72
                    elide: Text.ElideRight
                    visible: opacity > 0.001
                    opacity: bar.home
                    text: {
                        const d = bar.now
                        if (!d) return ""
                        const day = (Lang.en ? bar.daysEn : bar.daysRu)[d.getDay()]
                        const mon = (Lang.en ? bar.monsEn : bar.monsRu)[d.getMonth()]
                        return day + " " + d.getDate() + " " + mon
                    }
                    font.family: Theme.term
                    font.pixelSize: 10
                    font.letterSpacing: 0.3
                    color: Theme.muted
                }

                Text {
                    id: timeTxt
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0.001
                    opacity: 1 - bar.home
                    text: bar.now ? Qt.formatTime(bar.now, "HH:mm") : ""
                    font.family: Theme.soft
                    font.variableAxes: Theme.softAxes
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.text
                }
            }

            Row {
                spacing: 3
                anchors.verticalCenter: parent.verticalCenter
                visible: Theme.look.dnd || Theme.look.batterySaver || bar.camActive
                Rectangle {
                    visible: Theme.look.dnd
                    width: 5; height: 5; radius: 2.5
                    color: Theme.amber
                }
                Rectangle {
                    visible: Theme.look.batterySaver
                    width: 5; height: 5; radius: 2.5
                    color: Theme.amber
                    opacity: 0.72
                }
                Rectangle {
                    visible: bar.camActive
                    width: 5; height: 5; radius: 2.5
                    color: Theme.good
                }
            }
        }
    }

    // Правое ухо (<= 96 dp)
    Item {
        anchors.right: parent.right
        anchors.rightMargin: Theme.pageMargin
        width: 96
        height: parent.height
        clip: true

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            DotIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: bar.wifiOn ? "wifi" : "wifi_off"
                p: 0.95
                color: bar.wifiOn ? Theme.text : Theme.dim
                accent: Theme.amber
            }

            DotIcon {
                visible: bar.btOn
                anchors.verticalCenter: parent.verticalCenter
                name: bar.btConn ? "bluetooth_connected" : "bluetooth"
                p: 0.95
                color: bar.btConn ? Theme.amber : Theme.text
                accent: Theme.amber
            }

            DotIcon {
                visible: bar.audioMuted
                anchors.verticalCenter: parent.verticalCenter
                name: "volume_off"
                p: 0.95
                color: Theme.dim
                accent: Theme.amber
            }

            Row {
                visible: !bar.audioMuted && bar.cellOn
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1.5
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 2
                        height: 3 + index * 2.2
                        radius: 1
                        color: index < bar.cellBars ? Theme.text : Theme.lineStrong
                    }
                }
            }

            // Горизонтальная батарея Android + процент
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Item {
                    width: 27
                    height: 12
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        id: batBody
                        x: 0; y: 0
                        width: 24; height: 12
                        radius: 3.5
                        color: "transparent"
                        border.width: 1
                        border.color: bar.batCharging ? Theme.good : (bar.charge < 0.15 ? Theme.bad : Theme.lineStrong)
                        Rectangle {
                            x: 2; y: 2
                            height: Math.max(0, parent.height - 4)
                            width: Math.max(bar.charge > 0.01 ? 2 : 0, (parent.width - 4) * bar.charge)
                            radius: 1.5
                            color: bar.batCharging ? Theme.good : (bar.charge < 0.15 ? Theme.bad : Theme.amber)
                        }
                    }
                    Rectangle {
                        x: batBody.width + 1
                        y: 3
                        width: 2; height: 6
                        radius: 1
                        color: bar.batCharging ? Theme.good : (bar.charge < 0.15 ? Theme.bad : Theme.lineStrong)
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: bar.batPct + "%"
                    font.family: Theme.term
                    font.pixelSize: 10
                    color: bar.batCharging ? Theme.good : (bar.charge < 0.15 ? Theme.bad : Theme.text)
                }
            }
        }
    }
}
