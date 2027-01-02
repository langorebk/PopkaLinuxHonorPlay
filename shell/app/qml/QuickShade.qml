// Единая верхняя шторка быстрых настроек (Android-компоновка в палитре Theme и иконках DotIcon).
// Открывается свайпом вниз от верхней полосы или свайпом вниз на главном экране.
// Закрывается свайпом вверх, тапом по фону или жестом «назад» от края.
import QtQuick
import Naomi.Ui

Item {
    id: shade
    anchors.fill: parent
    property date now: new Date()
    property bool open: false
    property string mode: "unified"   // "unified" | "notif" | "qs"
    readonly property bool statusOnly: mode === "notif"
    property real progress: 0   // 0 — закрыта, 1 — открыта
    property bool dragging: false
    property int activeAppsCount: 0

    onOpenChanged: {
        if (!dragging)
            progress = open ? 1 : 0
        if (open && typeof naomiSystem !== "undefined" && naomiSystem)
            naomiSystem.refresh()
    }
    Component.onCompleted: {
        if (typeof naomiSystem !== "undefined" && naomiSystem)
            naomiSystem.refresh()
    }

    signal openSettings(string section)
    signal stopAllSandboxes()
    signal requestScreenshot()
    signal requestPowerMenu()

    Timer {
        interval: 2500
        repeat: true
        running: shade.open && naomiPower.displayOn
        onTriggered: if (typeof naomiSystem !== "undefined" && naomiSystem) naomiSystem.refresh()
    }

    readonly property var daysEn: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    readonly property var daysRu: ["ВС", "ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ"]
    readonly property var monsEn: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    readonly property var monsRu: ["ЯНВ", "ФЕВ", "МАР", "АПР", "МАЯ", "ИЮН", "ИЮЛ", "АВГ", "СЕН", "ОКТ", "НОЯ", "ДЕК"]

    readonly property bool wifiOn: !!(naomiPhone && naomiPhone.wifi && naomiPhone.wifi.enabled)
    readonly property string wifiSub: {
        if (!wifiOn) return Lang.t("Выкл", "Off")
        if (naomiPhone.wifi.state === "connected" && naomiPhone.wifi.ssid) return naomiPhone.wifi.ssid
        if (naomiPhone.wifi.state === "connecting") return Lang.t("Подкл...", "Conn...")
        return Lang.t("Вкл", "On")
    }
    readonly property bool btOn: !!(naomiPhone && naomiPhone.bluetooth && naomiPhone.bluetooth.powered)
    readonly property string btSub: {
        if (!btOn) return Lang.t("Выкл", "Off")
        const devs = (naomiPhone && naomiPhone.bluetooth && naomiPhone.bluetooth.devices) ? naomiPhone.bluetooth.devices : []
        const c = devs.find(d => d && d.connected)
        return c && c.name ? c.name : Lang.t("Вкл", "On")
    }
    readonly property bool muted: !!(naomiPhone && naomiPhone.audio && naomiPhone.audio.muted)
    readonly property int volPct: (naomiPhone && naomiPhone.audio && naomiPhone.audio.volume !== undefined) ? Math.round(naomiPhone.audio.volume) : 0
    readonly property int batPct: (naomiPhone && naomiPhone.battery && naomiPhone.battery.percent !== undefined) ? naomiPhone.battery.percent : 0
    readonly property bool batChg: !!(naomiPhone && naomiPhone.battery && naomiPhone.battery.charging)

    Behavior on progress {
        enabled: !shade.dragging && !closePull.active
        NumberAnimation { duration: Theme.openMs; easing.type: Theme.easing }
    }

    visible: progress > 0.005 || open

    // Затемнение фона
    Rectangle {
        anchors.fill: parent
        z: 0
        color: Theme.canvas
        opacity: 0.72 * shade.progress
        MouseArea {
            anchors.fill: parent
            enabled: shade.progress > 0.05
            onClicked: shade.open = false
        }
    }

    // Панель шторки
    Rectangle {
        id: panel
        z: 2
        clip: true
        width: parent.width
        height: contentCol.implicitHeight + Theme.statusBarHeight + 28
        y: -height + height * shade.progress
        radius: Theme.radiusLg
        color: Theme.panel
        border.width: 1
        border.color: Theme.line

        MouseArea { anchors.fill: parent }

        Column {
            id: contentCol
            x: Theme.pageMargin
            y: Theme.statusBarHeight + 10
            width: Math.max(0, parent.width - 2 * Theme.pageMargin)
            spacing: 12

            // Заголовок: время и дата слева; батарея, питание и настройки справа
            Item {
                width: parent.width
                height: 40
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Text {
                        text: Qt.formatTime(shade.now, "HH:mm")
                        font.family: Theme.soft
                        font.variableAxes: Theme.softAxes
                        font.pixelSize: 28
                        font.weight: Font.Medium
                        color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: {
                            const d = shade.now
                            const day = (Lang.en ? shade.daysEn : shade.daysRu)[d.getDay()]
                            const mon = (Lang.en ? shade.monsEn : shade.monsRu)[d.getMonth()]
                            return day + " " + d.getDate() + " " + mon
                        }
                        font.family: Theme.term
                        font.pixelSize: 11
                        font.letterSpacing: 1
                        color: Theme.muted
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Text {
                        text: (shade.batChg ? "+" : "") + shade.batPct + "%"
                        font.family: Theme.term
                        font.pixelSize: 11
                        color: shade.batChg ? Theme.good : (shade.batPct < 15 ? Theme.bad : Theme.amber)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        width: 36; height: 36; radius: 18
                        color: pwrHdrMa.pressed ? Theme.badBg : Theme.surface
                        border.width: 1
                        border.color: pwrHdrMa.pressed ? Theme.badEdge : Theme.line
                        DotIcon {
                            anchors.centerIn: parent
                            name: "power"
                            p: 1.5
                            color: pwrHdrMa.pressed ? Theme.bad : Theme.text
                            accent: Theme.bad
                        }
                        MouseArea {
                            id: pwrHdrMa
                            anchors.fill: parent
                            onClicked: { shade.open = false; shade.requestPowerMenu() }
                        }
                    }
                    Rectangle {
                        width: 36; height: 36; radius: 18
                        color: gearMa.pressed ? Theme.surfacePressed : Theme.surface
                        border.width: 1
                        border.color: gearMa.pressed ? Theme.amberEdge : Theme.line
                        DotIcon {
                            anchors.centerIn: parent
                            name: "settings"
                            p: 1.6
                            color: gearMa.pressed ? Theme.amber : Theme.text
                            accent: Theme.amber
                        }
                        MouseArea {
                            id: gearMa
                            anchors.fill: parent
                            onClicked: { shade.open = false; shade.openSettings("") }
                        }
                    }
                }
            }

            // Блок уведомлений и статуса (в режиме "notif" — основной; в "unified" — компактная сводка)
            Rectangle {
                visible: shade.mode === "notif" || shade.mode === "unified"
                width: parent.width
                height: notifCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.surface
                border.width: 1
                border.color: Theme.line

                Column {
                    id: notifCol
                    x: 14; y: 10
                    width: Math.max(0, parent.width - 28)
                    spacing: 8

                    Row {
                        width: parent.width
                        spacing: 8
                        Text {
                            text: Lang.t("УВЕДОМЛЕНИЯ", "NOTIFICATIONS")
                            font.family: Theme.term
                            font.pixelSize: 10
                            font.letterSpacing: 1.0
                            color: Theme.amber
                        }
                        Text {
                            text: Theme.look.dnd ? ("· " + Lang.t("НЕ БЕСПОКОИТЬ", "DND")) : ""
                            font.family: Theme.term
                            font.pixelSize: 10
                            color: Theme.muted
                        }
                    }

                    Text {
                        visible: shade.mode === "notif"
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: (shade.wifiOn ? ("Wi-Fi: " + shade.wifiSub) : Lang.t("Wi-Fi выкл", "Wi-Fi off"))
                              + " · "
                              + (shade.btOn ? ("BT: " + shade.btSub) : Lang.t("BT выкл", "BT off"))
                              + (shade.activeAppsCount > 0 ? (" · " + Lang.t("Приложений: ", "Apps: ") + shade.activeAppsCount) : "")
                        font.family: Theme.term
                        font.pixelSize: 10
                        color: Theme.text
                    }

                    Text {
                        width: parent.width
                        text: Lang.t("Нет новых уведомлений", "No new notifications")
                        font.family: Theme.soft
                        font.variableAxes: Theme.softAxes
                        font.pixelSize: 12
                        color: Theme.dim
                    }
                }
            }

            // Плитки быстрых переключателей (Android 14/15 2×3, только рабочие функции Mainline)
            Grid {
                visible: !shade.statusOnly
                width: parent.width
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: ["wifi", "bt", "dnd", "eco", "auto", "shot"]
                    delegate: Rectangle {
                        id: tile
                        required property string modelData
                        readonly property string key: modelData
                        readonly property bool on: key === "wifi" ? shade.wifiOn
                                                 : key === "bt" ? shade.btOn
                                                 : key === "dnd" ? Theme.look.dnd
                                                 : key === "eco" ? Theme.look.batterySaver
                                                 : key === "auto" ? naomiPower.aod
                                                 : false
                        readonly property string icon: key === "wifi" ? (shade.wifiOn ? "wifi" : "wifi_off")
                                                     : key === "bt" ? (shade.btOn ? "bluetooth" : "bluetooth_disabled")
                                                     : key === "dnd" ? "dnd"
                                                     : key === "eco" ? "eco"
                                                     : key === "auto" ? "bedtime"
                                                     : "screenshot"
                        readonly property string title: key === "wifi" ? "Wi-Fi"
                                                      : key === "bt" ? "Bluetooth"
                                                      : key === "dnd" ? Lang.t("Не беспок.", "DND")
                                                      : key === "eco" ? Lang.t("Эко режим", "Eco saver")
                                                      : key === "auto" ? "AOD"
                                                      : Lang.t("Скриншот", "Screenshot")
                        readonly property string sub: key === "wifi" ? shade.wifiSub
                                                    : key === "bt" ? shade.btSub
                                                    : key === "dnd" ? (Theme.look.dnd ? Lang.t("Вкл", "On") : Lang.t("Выкл", "Off"))
                                                    : key === "eco" ? (Theme.look.batterySaver ? Lang.t("Вкл", "On") : Lang.t("Выкл", "Off"))
                                                    : key === "auto" ? (naomiPower.aod ? Lang.t("Вкл", "On") : Lang.t("Выкл", "Off"))
                                                    : Lang.t("В галерею", "To gallery")
                        width: Math.max(0, (contentCol.width - 10) / 2)
                        height: 64
                        radius: Theme.radiusMd
                        color: tile.on ? Theme.amberBg : (tileMa.pressed ? Theme.surfacePressed : Theme.surface)
                        border.width: 1
                        border.color: tile.on ? Theme.amberEdge : Theme.line
                        scale: tileMa.pressed ? 0.97 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100; easing.type: Theme.easing } }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Rectangle {
                                width: 36; height: 36; radius: 18
                                anchors.verticalCenter: parent.verticalCenter
                                color: tile.on ? Theme.amberFill : Theme.surfaceHigh
                                DotIcon {
                                    anchors.centerIn: parent
                                    name: tile.icon
                                    p: 1.5
                                    color: tile.on ? Theme.amber : Theme.muted
                                    accent: Theme.amber
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - 46)
                                spacing: 2
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: tile.title
                                    font.family: Theme.soft
                                    font.variableAxes: Theme.softAxes
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: tile.on ? Theme.text : Theme.muted
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: tile.sub
                                    font.family: Theme.term
                                    font.pixelSize: 10
                                    color: tile.on ? Theme.amber : Theme.dim
                                }
                            }
                        }

                        MouseArea {
                            id: tileMa
                            anchors.fill: parent
                            onClicked: {
                                const k = tile.key
                                if (k === "wifi" && naomiPhone && naomiPhone.wifi) naomiPhone.wifi.call("SetEnabled", [!shade.wifiOn])
                                else if (k === "bt" && naomiPhone && naomiPhone.bluetooth) naomiPhone.bluetooth.call("SetPowered", [!shade.btOn])
                                else if (k === "dnd") Theme.look.dnd = !Theme.look.dnd
                                else if (k === "eco") Theme.look.batterySaver = !Theme.look.batterySaver
                                else if (k === "auto") naomiPower.aod = !naomiPower.aod
                                else if (k === "shot") { shade.open = false; shade.requestScreenshot() }
                            }
                            onPressAndHold: {
                                const k = tile.key
                                if (k === "wifi") { shade.open = false; shade.openSettings("wifi") }
                                else if (k === "bt") { shade.open = false; shade.openSettings("bluetooth") }
                                else if (k === "auto") { shade.open = false; shade.openSettings("display") }
                            }
                        }
                    }
                }
            }

            // Ползунок яркости
            Rectangle {
                visible: !shade.statusOnly
                width: parent.width
                height: 44
                radius: Theme.radiusMd
                color: Theme.surface
                border.width: 1
                border.color: Theme.line

                Rectangle {
                    height: Math.max(0, parent.height - 2)
                    y: 1; x: 1
                    radius: Theme.radiusMd - 1
                    width: Math.min(Math.max(0, parent.width - 2), Math.max(44, Math.max(0, parent.width - 2) * Math.max(0, Math.min(1, naomiPower.brightness))))
                    color: Theme.amberFill
                }
                DotIcon {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    name: "light_mode"
                    p: 1.5
                    color: Theme.amber
                    accent: Theme.amber
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(naomiPower.brightness * 100) + "%"
                    font.family: Theme.term
                    font.pixelSize: 11
                    color: Theme.text
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    onPressed: (m) => { if (width > 0) naomiPower.brightness = Math.max(0.05, Math.min(1.0, m.x / width)) }
                    onPositionChanged: (m) => { if (pressed && width > 0) naomiPower.brightness = Math.max(0.05, Math.min(1.0, m.x / width)) }
                }
            }

            // Строка громкости и вывода (тихий режим соблюдается)
            Row {
                visible: !shade.statusOnly
                width: parent.width
                spacing: 8

                Rectangle {
                    width: Math.max(0, parent.width - 88)
                    height: 44
                    radius: Theme.radiusMd
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.line

                    Rectangle {
                        height: Math.max(0, parent.height - 2)
                        y: 1; x: 1
                        radius: Theme.radiusMd - 1
                        width: (shade.muted || !(naomiPhone && naomiPhone.audio) || naomiPhone.audio.volume <= 0)
                               ? 0
                               : Math.min(Math.max(0, parent.width - 2), Math.max(44, Math.max(0, parent.width - 2) * Math.max(0, Math.min(1, naomiPhone.audio.volume / 100))))
                        color: Theme.amberBg
                    }
                    DotIcon {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        name: shade.muted || shade.volPct <= 0 ? "volume_off" : "volume_up"
                        p: 1.5
                        color: shade.muted ? Theme.muted : Theme.amber
                        accent: Theme.amber
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -8
                            onClicked: if (naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetMuted", [!shade.muted])
                        }
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: shade.muted ? "MUTE" : shade.volPct + "%"
                        font.family: Theme.term
                        font.pixelSize: 10
                        color: shade.muted ? Theme.dim : Theme.text
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.leftMargin: 38
                        preventStealing: true
                        onPressed: (m) => { if (width > 0 && naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetVolume", [Math.round(Math.max(0, Math.min(100, ((m.x + 38) / (width + 38)) * 100)))]) }
                        onPositionChanged: (m) => { if (pressed && width > 0 && naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetVolume", [Math.round(Math.max(0, Math.min(100, ((m.x + 38) / (width + 38)) * 100)))]) }
                    }
                }

                Rectangle {
                    width: 80
                    height: 44
                    radius: Theme.radiusMd
                    color: outMa.pressed ? Theme.surfacePressed : Theme.surface
                    border.width: 1
                    border.color: Theme.line
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 10
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: Theme.outputLabel(naomiPhone && naomiPhone.audio ? naomiPhone.audio.output : "speaker").toUpperCase()
                        font.family: Theme.term
                        font.pixelSize: 9
                        font.letterSpacing: 0.6
                        color: Theme.muted
                    }
                    MouseArea {
                        id: outMa
                        anchors.fill: parent
                        onClicked: { shade.open = false; shade.openSettings("sound") }
                    }
                }
            }

            // Нижний ряд: телеметрия + Скриншот + Не беспокоить + Kill-Switch
            Row {
                width: parent.width
                spacing: 8

                Rectangle {
                    id: telemetryPill
                    width: Math.max(0, parent.width - (shade.statusOnly ? 176 : 132))
                    height: 36
                    radius: Theme.radiusSm
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.line
                    property var sysd: ({})
                    Connections {
                        target: typeof naomiSystem !== "undefined" ? naomiSystem : null
                        function onSampled(d) { telemetryPill.sysd = d }
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 14
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: {
                            const d = telemetryPill.sysd
                            const t = (d && d.cpuC > 0) ? Math.round(d.cpuC) + "°C" : "--°C"
                            const r = (d && d.memTotal > 0) ? (d.memUsed / 1073741824).toFixed(1) + "/" + (d.memTotal / 1073741824).toFixed(1) + "G" : "--"
                            return "CPU " + t + " · RAM " + r
                        }
                        font.family: Theme.term
                        font.pixelSize: 10
                        font.letterSpacing: 0.5
                        color: Theme.muted
                    }
                }

                Rectangle {
                    width: 36; height: 36; radius: Theme.radiusSm
                    color: shotQsMa.pressed ? Theme.surfacePressed : Theme.surface
                    border.width: 1
                    border.color: shotQsMa.pressed ? Theme.amberEdge : Theme.line
                    DotIcon {
                        anchors.centerIn: parent
                        name: "screenshot"
                        p: 1.5
                        color: shotQsMa.pressed ? Theme.amber : Theme.text
                        accent: Theme.amber
                    }
                    MouseArea {
                        id: shotQsMa
                        anchors.fill: parent
                        onClicked: { shade.open = false; shade.requestScreenshot() }
                    }
                }

                Rectangle {
                    width: 36; height: 36; radius: Theme.radiusSm
                    color: Theme.look.dnd ? Theme.amberBg : (dndQsMa.pressed ? Theme.surfacePressed : Theme.surface)
                    border.width: 1
                    border.color: Theme.look.dnd ? Theme.amberEdge : Theme.line
                    DotIcon {
                        anchors.centerIn: parent
                        name: "dnd"
                        p: 1.5
                        color: Theme.look.dnd ? Theme.amber : Theme.muted
                        accent: Theme.amber
                    }
                    MouseArea {
                        id: dndQsMa
                        anchors.fill: parent
                        onClicked: Theme.look.dnd = !Theme.look.dnd
                    }
                }

                Rectangle {
                    visible: shade.statusOnly
                    width: 36; height: 36; radius: Theme.radiusSm
                    color: expandMa.pressed ? Theme.surfacePressed : Theme.surface
                    border.width: 1
                    border.color: expandMa.pressed ? Theme.amberEdge : Theme.line
                    DotIcon {
                        anchors.centerIn: parent
                        name: "arrow_downward"
                        p: 1.4
                        color: Theme.amber
                        accent: Theme.amber
                    }
                    MouseArea {
                        id: expandMa
                        anchors.fill: parent
                        onClicked: shade.mode = "qs"
                    }
                }

                Rectangle {
                    width: 36; height: 36; radius: Theme.radiusSm
                    color: killQsMa.pressed ? Theme.badBg : Theme.surface
                    border.width: 1
                    border.color: killQsMa.pressed ? Theme.badEdge : Theme.line
                    DotIcon {
                        anchors.centerIn: parent
                        name: "kill"
                        p: 1.5
                        color: Theme.bad
                        accent: Theme.bad
                    }
                    MouseArea {
                        id: killQsMa
                        anchors.fill: parent
                        onClicked: {
                            if (naomiPhone && naomiPhone.wifi) naomiPhone.wifi.call("SetEnabled", [false])
                            if (naomiPhone && naomiPhone.bluetooth) naomiPhone.bluetooth.call("SetPowered", [false])
                            shade.open = false
                        }
                    }
                }
            }

            // Нижний ползунок закрытия
            Item {
                width: parent.width
                height: 20
                Rectangle {
                    anchors.centerIn: parent
                    width: 44; height: 4; radius: 2
                    color: Theme.lineStrong
                }
            }
        }
    }

    // Глобальный свайп вверх по фону и панели закрывает шторку
    DragHandler {
        id: closePull
        target: null
        enabled: shade.open || shade.progress > 0.05
        xAxis.enabled: false
        dragThreshold: 12
        property real ty0: 0
        property real vy: 0
        onActiveChanged: {
            shade.dragging = active
            if (active) { ty0 = centroid.scenePressPosition.y; vy = 0; return }
            shade.open = !(vy < -350 || shade.progress < 0.72)
            shade.progress = shade.open ? 1 : 0
        }
        onTranslationChanged: {
            if (!active) return
            vy = centroid.velocity.y
            const dy = centroid.scenePosition.y - ty0
            shade.progress = Math.max(0, Math.min(1, 1 + dy / Math.max(1, panel.height)))
        }
    }

    // В раздельном режиме свайп влево/вправо по шторке переключает Уведомления <-> Быстрые настройки
    DragHandler {
        id: paneFlip
        target: null
        enabled: shade.open && Theme.look.splitShade
        yAxis.enabled: false
        dragThreshold: 18
        property real tx0: 0
        onActiveChanged: {
            if (active) { tx0 = centroid.scenePressPosition.x; return }
            const dx = centroid.scenePosition.x - tx0
            if (dx < -45) shade.mode = "qs"
            else if (dx > 45) shade.mode = "notif"
        }
    }
}
