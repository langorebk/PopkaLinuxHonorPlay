// Строка состояния в полосе выреза камеры (50 точек). Вид выбран владельцем 1 декабря 2026 из десяти макетов —
// С8 «Glyph» (docs/mockups/settings-mockups.html): время после глазка камеры, справа вместо значков три полоски
// Glyph, как на рисунке телефона в «Настройках»:
//   кольцо — Wi-Fi: светлое — подключён, тусклое — нет;
//   косая — сотовая сеть: длина светлой части — сила сигнала; без сети — вся тусклая;
//   прямая — батарея: длина янтарной части — заряд; ниже 15 % — красная.
// На главном экране (home → 1) вместо времени — дата и место погоды моноширинным: «ПН 7 ДЕК · БРУКЛИН»; само время —
// крупными точками в панели под полосой (WeatherPanel.qml, макет №5 «Две колонки», 7 декабря 2026). Смена — вместе с
// проявлением главного (ShellView: homeOpacity).
// Только для вида: касаний не берёт (шторку тянет зона над ней в ShellView). Всё из прямоугольников; меняется
// раз в минуту (время) и когда меняется заряд или сеть. Данные — naomiPhone (служба naomid).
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

    readonly property color off: "#34322d"
    readonly property bool wifiOn: !!(naomiPhone && naomiPhone.wifi && naomiPhone.wifi.state === "connected")
    readonly property bool cellOn: !!(naomiPhone && naomiPhone.cell && (naomiPhone.cell.state === "registered" || naomiPhone.cell.state === "roaming"))
    readonly property real signal: cellOn ? Math.max(0.15, Math.min(1, (naomiPhone.cell.strength ?? 0) / 100)) : 0
    readonly property real charge: Math.max(0, Math.min(1, ((naomiPhone && naomiPhone.battery ? naomiPhone.battery.percent : 0) ?? 0) / 100))
    property bool camActive: false
    property real home: 0           // 0 — время, 1 — дата и место (главный экран)

    // Вырез (чёлка) Honor Play COR-L29 по центру (~108..285 dp): время/дата строго в левом «ухе»,
    // значки Wi-Fi/сети/батареи строго в правом «ухе». Центр свободен.
    Text {
        x: Theme.pageMargin
        width: 90
        elide: Text.ElideRight
        anchors.verticalCenter: parent.verticalCenter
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
        font.pixelSize: 11
        font.letterSpacing: 0.5
        color: Theme.muted
    }

    Text {
        x: Theme.pageMargin
        width: 90
        visible: opacity > 0.001
        opacity: 1 - bar.home
        anchors.verticalCenter: parent.verticalCenter
        text: bar.now ? Qt.formatTime(bar.now, "HH:mm") : ""
        font.family: Theme.soft
        font.variableAxes: Theme.softAxes
        font.pixelSize: 16
        font.weight: Font.Medium
        color: Theme.text
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: Theme.pageMargin
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Row {   // Group status dots compactly so right ear stays clear of Honor Play notch
            spacing: 4
            anchors.verticalCenter: parent.verticalCenter
            visible: Theme.look.dnd || Theme.look.batterySaver || bar.camActive
            Rectangle {   // S09: индикатор «Не беспокоить»
                visible: Theme.look.dnd
                width: 6; height: 6; radius: 3
                color: Theme.amber
                anchors.verticalCenter: parent.verticalCenter
            }
            Rectangle {   // P05: индикатор энергосбережения
                visible: Theme.look.batterySaver
                width: 6; height: 6; radius: 3
                color: "#e0a94d"
                border.width: 1; border.color: "#000000"
                anchors.verticalCenter: parent.verticalCenter
            }
            Rectangle {   // P02: индикатор приватности камеры (зелёная точка)
                visible: bar.camActive
                width: 6; height: 6; radius: 3
                color: "#3dd68c"
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Canvas {   // кольцо Wi-Fi с прозрачными разрывами (не чёрные заплатки поверх обоев)
            width: 19; height: 19
            anchors.verticalCenter: parent.verticalCenter
            property color ringColor: bar.wifiOn ? Theme.text : bar.off
            onRingColorChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = ringColor
                ctx.lineWidth = 3
                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.arc(9.5, 9.5, 7.5, -0.35, 2.25, false)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(9.5, 9.5, 7.5, 2.75, 5.40, false)
                ctx.stroke()
            }
        }
        Item {   // косая полоса: сигнал снизу вверх
            width: 12; height: 19
            anchors.verticalCenter: parent.verticalCenter
            Item {
                anchors.centerIn: parent
                width: 3; height: 19
                rotation: 33
                Rectangle { anchors.fill: parent; radius: 1.5; color: bar.off }
                Rectangle {
                    visible: bar.signal > 0
                    width: 3; radius: 1.5
                    height: Math.max(3, parent.height * bar.signal)
                    y: parent.height - height
                    color: Theme.text
                }
            }
        }
        Item {   // прямая полоса: заряд снизу вверх
            width: 3; height: 19
            anchors.verticalCenter: parent.verticalCenter
            Rectangle { anchors.fill: parent; radius: 1.5; color: bar.off }
            Rectangle {
                width: 3; radius: 1.5
                height: Math.max(3, parent.height * bar.charge)
                y: parent.height - height
                color: bar.charge < 0.15 && !(naomiPhone && naomiPhone.battery && naomiPhone.battery.charging) ? Theme.bad : Theme.amber
            }
        }
    }
}
