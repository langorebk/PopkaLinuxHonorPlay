// Единая верхняя шторка быстрых настроек (стиль Nothing / Naomi) с учётом центральной чёлки Honor Play COR-L29.
// Свайп вниз от верхней полосы открывает шторку (работает и на главном экране, и поверх программ);
// свайп вверх или тап по фону закрывает.
import QtQuick
import Naomi.Ui

Item {
    id: shade
    anchors.fill: parent
    property date now: new Date()
    property bool open: false
    property bool statusOnly: false  // G05: левое ухо открывает компактный вид статуса
    property real progress: 0   // 0 — закрыта, 1 — открыта
    onOpenChanged: {
        progress = open ? 1 : 0
        if (open && typeof naomiSystem !== "undefined" && naomiSystem)
            naomiSystem.refresh()
    }
    onVisibleChanged: {
        if (!visible)
            statusOnly = false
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
        interval: 2000
        repeat: true
        running: shade.open && naomiPower.displayOn
        onTriggered: if (typeof naomiSystem !== "undefined" && naomiSystem) naomiSystem.refresh()
    }

    readonly property var daysEn: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    readonly property var daysRu: ["ВС", "ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ"]
    readonly property var monsEn: ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    readonly property var monsRu: ["ЯНВ", "ФЕВ", "МАР", "АПР", "МАЯ", "ИЮН", "ИЮЛ", "АВГ", "СЕН", "ОКТ", "НОЯ", "ДЕК"]
    readonly property bool wifiOn: !!(naomiPhone && naomiPhone.wifi && naomiPhone.wifi.enabled)
    readonly property bool btOn: !!(naomiPhone && naomiPhone.bluetooth && naomiPhone.bluetooth.powered)
    readonly property bool muted: !!(naomiPhone && naomiPhone.audio && naomiPhone.audio.muted)
    readonly property int batPct: (naomiPhone && naomiPhone.battery && naomiPhone.battery.percent !== undefined) ? naomiPhone.battery.percent : 0
    readonly property bool batChg: !!(naomiPhone && naomiPhone.battery && naomiPhone.battery.charging)
    readonly property int activeSbx: {
        const list = naomiSandbox.apps ?? []
        let n = 0
        for (let i = 0; i < list.length; ++i)
            if (list[i].status && list[i].status.state === "running") n++
        return n
    }

    property bool dragging: false

    Behavior on progress {
        enabled: !shade.dragging && !closePull.active
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    visible: progress > 0.005 || open

    // Затемнение фона (блокирует клики сквозь открытую шторку)
    Rectangle {
        anchors.fill: parent
        z: 0
        color: "#000000"
        opacity: 0.65 * shade.progress
        MouseArea {
            anchors.fill: parent
            enabled: shade.progress > 0.05
            preventStealing: true
            onClicked: shade.open = false
        }
    }

    // Панель шторки
    Rectangle {
        id: panel
        z: 2
        width: parent.width
        height: contentCol.implicitHeight + Theme.statusBarHeight + 30
        y: -height + height * shade.progress
        radius: 24
        color: "#0d0d0d"
        border.width: 1
        border.color: "#2a2a2a"

        // Блокируем прохождение тапов сквозь панель
        MouseArea { anchors.fill: parent }

        Column {
            id: contentCol
            x: Theme.pageMargin
            y: Theme.statusBarHeight + 10
            width: parent.width - 2 * Theme.pageMargin
            spacing: 16

            // Заголовок: время + дата слева, батарея + шестерня справа (без жесткого отступа — не режется на 393 dp)
            Item {
                width: parent.width
                height: 36
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Text {
                        text: Qt.formatTime(shade.now, "HH:mm")
                        font.family: Theme.soft
                        font.variableAxes: Theme.softAxes
                        font.pixelSize: 26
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
                        text: (shade.batChg ? "⚡ " : "") + shade.batPct + "%"
                        font.family: Theme.term
                        font.pixelSize: 12
                        color: shade.batPct < 15 && !shade.batChg ? Theme.bad : Theme.amber
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    // Иконка шестерни (точками) для перехода в Настройки
                    Item {
                        width: 34; height: 34
                        anchors.verticalCenter: parent.verticalCenter
                        DotIcon {
                            anchors.centerIn: parent
                            name: "settings"
                            p: 2.0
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

            // Плитки быстрых переключателей (2 ряда × 3); скрыты в компактном режиме статуса (G05)
            Grid {
                width: parent.width
                visible: !shade.statusOnly
                columns: 3
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    // Static key model prevents delegate recreation & preserves press scale animation
                    model: ["wifi", "bt", "mute", "auto", "aod", "sbx"]
                    delegate: Rectangle {
                        id: tile
                        required property string modelData
                        readonly property string key: modelData
                        readonly property bool on: key === "wifi" ? shade.wifiOn
                                                 : key === "bt" ? shade.btOn
                                                 : key === "mute" ? !shade.muted
                                                 : key === "auto" ? naomiPower.autoBrightness
                                                 : key === "aod" ? naomiPower.aod
                                                 : shade.activeSbx > 0
                        readonly property string icon: key === "wifi" ? (shade.wifiOn ? "wifi" : "wifi_off")
                                                     : key === "bt" ? (shade.btOn ? "bluetooth" : "bluetooth_disabled")
                                                     : key === "mute" ? (shade.muted ? "volume_off" : "volume_up")
                                                     : key === "auto" ? "brightness_auto"
                                                     : key === "aod" ? "bedtime"
                                                     : "shield"
                        readonly property string label: key === "wifi" ? "WI-FI"
                                                      : key === "bt" ? "BT"
                                                      : key === "mute" ? (shade.muted ? Lang.t("ТИХО", "MUTE") : Lang.t("ЗВУК", "SOUND"))
                                                      : key === "auto" ? Lang.t("АВТО", "AUTO")
                                                      : key === "aod" ? "AOD"
                                                      : (shade.activeSbx > 0 ? Lang.t("АКТ: ", "ACT: ") + shade.activeSbx : Lang.t("ЗАЩИТА", "SANDBOX"))
                        width: (contentCol.width - 20) / 3
                        height: 62
                        radius: 16
                        color: tile.on ? Qt.rgba(Theme.amber.r, Theme.amber.g, Theme.amber.b, 0.16) : "#161616"
                        border.width: 1
                        border.color: tile.on ? Theme.amber : "#2b2b2b"
                        scale: tileMa.pressed ? 0.94 : 1.0
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            DotIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: tile.icon
                                p: 1.8
                                color: tile.on ? Theme.amber : Theme.text
                                accent: tile.on ? Theme.amber : Theme.muted
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.label
                                font.family: Theme.term
                                font.pixelSize: 10
                                font.letterSpacing: 0.8
                                color: tile.on ? Theme.amber : Theme.muted
                            }
                        }
                        MouseArea {
                            id: tileMa
                            anchors.fill: parent
                            onClicked: {
                                const k = tile.key
                                if (k === "wifi" && naomiPhone && naomiPhone.wifi) naomiPhone.wifi.call("SetEnabled", [!shade.wifiOn])
                                else if (k === "bt" && naomiPhone && naomiPhone.bluetooth) naomiPhone.bluetooth.call("SetPowered", [!shade.btOn])
                                else if (k === "mute" && naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetMuted", [!shade.muted])
                                else if (k === "auto") naomiPower.autoBrightness = !naomiPower.autoBrightness
                                else if (k === "aod") naomiPower.aod = !naomiPower.aod
                                else if (k === "sbx") { shade.open = false; shade.openSettings("sandboxes") }
                            }
                            onPressAndHold: {
                                const k = tile.key
                                if (k === "wifi") { shade.open = false; shade.openSettings("wifi") }
                                else if (k === "bt") { shade.open = false; shade.openSettings("bluetooth") }
                                else if (k === "mute") { shade.open = false; shade.openSettings("sound") }
                                else if (k === "auto" || k === "aod") { shade.open = false; shade.openSettings("display") }
                                else if (k === "sbx") shade.stopAllSandboxes()
                            }
                        }
                    }
                }
            }

            // Ползунок яркости
            Rectangle {
                width: parent.width
                height: 44
                radius: 14
                color: "#161616"
                border.width: 1
                border.color: "#2b2b2b"

                Rectangle {
                    height: parent.height - 2
                    y: 1; x: 1
                    radius: 13
                    width: Math.min(Math.max(0, parent.width - 2), Math.max(44, Math.max(0, parent.width - 2) * Math.max(0, Math.min(1, naomiPower.brightness))))
                    color: Qt.rgba(Theme.amber.r, Theme.amber.g, Theme.amber.b, 0.28)
                }
                DotIcon {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    name: "light_mode"
                    p: 1.7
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
                    onPressed: (m) => { if (width > 0) naomiPower.brightness = Math.max(0.05, Math.min(1.0, m.x / width)) }
                    onPositionChanged: (m) => { if (pressed && width > 0) naomiPower.brightness = Math.max(0.05, Math.min(1.0, m.x / width)) }
                }
            }

            // Ползунок громкости (Android QS media/volume slider)
            Rectangle {
                width: parent.width
                height: 44
                radius: 14
                color: "#161616"
                border.width: 1
                border.color: "#2b2b2b"

                Rectangle {
                    height: parent.height - 2
                    y: 1; x: 1
                    radius: 13
                    width: (shade.muted || !(naomiPhone && naomiPhone.audio) || naomiPhone.audio.volume <= 0)
                           ? 0
                           : Math.min(Math.max(0, parent.width - 2), Math.max(44, Math.max(0, parent.width - 2) * Math.max(0, Math.min(1, naomiPhone.audio.volume / 100))))
                    color: Qt.rgba(Theme.amber.r, Theme.amber.g, Theme.amber.b, 0.24)
                }
                DotIcon {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    name: shade.muted || !naomiPhone.audio || naomiPhone.audio.volume <= 0 ? "volume_off" : "volume_up"
                    p: 1.7
                    color: shade.muted ? Theme.muted : Theme.amber
                    accent: Theme.amber
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: shade.muted ? "MUTE" : (naomiPhone.audio ? naomiPhone.audio.volume : 0) + "%"
                    font.family: Theme.term
                    font.pixelSize: 11
                    color: shade.muted ? Theme.dim : Theme.text
                }
                MouseArea {
                    anchors.fill: parent
                    onPressed: (m) => { if (width > 0 && naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetVolume", [Math.round(Math.max(0, Math.min(100, (m.x / width) * 100)))]) }
                    onPositionChanged: (m) => { if (pressed && width > 0 && naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetVolume", [Math.round(Math.max(0, Math.min(100, (m.x / width) * 100)))]) }
                }
            }

            // Живая строка телеметрии: CPU / RAM / Батарея / Песочницы
            Rectangle {
                id: telemetryPill
                width: parent.width
                height: 30
                radius: 10
                color: "#121212"
                border.width: 1
                border.color: "#232323"
                property var sysd: ({})
                Connections {
                    target: typeof naomiSystem !== "undefined" ? naomiSystem : null
                    function onSampled(d) { telemetryPill.sysd = d }
                }
                Text {
                    anchors.centerIn: parent
                    text: {
                        const d = telemetryPill.sysd
                        const t = (d && d.cpuC > 0) ? Math.round(d.cpuC) + "°C" : "--°C"
                        const r = (d && d.memTotal > 0) ? (d.memUsed / 1073741824).toFixed(1) + "/" + (d.memTotal / 1073741824).toFixed(1) + "G" : "--"
                        return "CPU " + t + "  ·  RAM " + r + "  ·  BAT " + shade.batPct + "%" + (shade.activeSbx > 0 ? "  ·  SBX " + shade.activeSbx : "")
                    }
                    font.family: Theme.term
                    font.pixelSize: 10
                    font.letterSpacing: 0.7
                    color: Theme.muted
                }
            }

            // S05: Компактная группа активных уведомлений/режимов
            Rectangle {
                width: parent.width
                height: 30
                radius: 10
                color: "#15120c"
                border.width: 1
                border.color: Theme.amberEdge
                visible: Theme.look.dnd || Theme.look.batterySaver || shade.activeSbx > 0 || shade.muted
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        visible: Theme.look.dnd
                        text: Lang.t("НЕТ БЕСП.", "DND")
                        font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 0.9
                        color: Theme.amber
                    }
                    Text {
                        visible: Theme.look.batterySaver
                        text: Lang.t("ЭКО", "SAVER")
                        font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 0.9
                        color: "#e0a94d"
                    }
                    Text {
                        visible: shade.muted
                        text: Lang.t("ТИХО", "MUTED")
                        font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 0.9
                        color: Theme.muted
                    }
                    Text {
                        visible: shade.activeSbx > 0
                        text: Lang.t("APK: ", "APK: ") + shade.activeSbx
                        font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 0.9
                        color: "#3dd68c"
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { shade.open = false; shade.openSettings(shade.activeSbx > 0 ? "sandboxes" : "sound") }
                }
            }

            // V05 / V06b: Компактная аудио-строка (mute + VOL- без автовключения звука) и выбор вывода
            Rectangle {
                width: parent.width
                height: 36
                radius: 12
                color: "#141414"
                border.width: 1
                border.color: "#262626"
                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8
                    Item {
                        width: parent.width - 124
                        height: parent.height
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: Theme.outputLabel(naomiPhone.audio ? naomiPhone.audio.output : "speaker").toUpperCase()
                                  + " · " + (shade.muted ? "MUTE" : (naomiPhone.audio ? naomiPhone.audio.volume : 0) + "%")
                            font.family: Theme.term
                            font.pixelSize: 10
                            font.letterSpacing: 0.8
                            color: shade.muted ? Theme.muted : Theme.amber
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: { shade.open = false; shade.openSettings("sound") }
                        }
                    }
                    Rectangle {
                        width: 52; height: 24; radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#1d1d1d"; border.width: 1; border.color: "#333333"
                        Text {
                            anchors.centerIn: parent
                            text: "VOL-"
                            font.family: Theme.term; font.pixelSize: 9; color: Theme.text
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (naomiPhone.audio) {
                                    const v = Math.max(0, (naomiPhone.audio.volume ?? 0) - 10)
                                    naomiPhone.audio.call("SetVolume", [v])
                                }
                            }
                        }
                    }
                    Rectangle {
                        width: 56; height: 24; radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: shade.muted ? Qt.rgba(Theme.amber.r, Theme.amber.g, Theme.amber.b, 0.16) : "#1d1d1d"
                        border.width: 1; border.color: shade.muted ? Theme.amber : "#333333"
                        Text {
                            anchors.centerIn: parent
                            text: shade.muted ? "UNMUTE" : "MUTE"
                            font.family: Theme.term; font.pixelSize: 9; color: shade.muted ? Theme.amber : Theme.text
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: if (naomiPhone.audio) naomiPhone.audio.call("SetMuted", [!shade.muted])
                        }
                    }
                }
            }

            // G05: кнопка разворачивания плиток в компактном режиме статуса
            Rectangle {
                visible: shade.statusOnly
                width: parent.width
                height: 28
                radius: 10
                color: "#151515"
                border.width: 1
                border.color: Theme.amberEdge
                Text {
                    anchors.centerIn: parent
                    text: Lang.t("ПОКАЗАТЬ ПЛИТКИ", "SHOW TILES")
                    font.family: Theme.term; font.pixelSize: 10; font.letterSpacing: 1
                    color: Theme.amber
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: shade.statusOnly = false
                }
            }

            // Нижний ряд быстрых действий: Фонарик, Скриншот, Kill-Switch и Меню питания
            Row {
                width: parent.width
                spacing: 8
                Rectangle {
                    width: (parent.width - 24) / 4
                    height: 36
                    radius: 12
                    readonly property bool lit: (typeof naomiTorch !== "undefined" && naomiTorch) ? naomiTorch.on : false
                    color: lit ? Qt.rgba(Theme.amber.r, Theme.amber.g, Theme.amber.b, 0.22) : (torchQsMa.pressed ? "#262014" : "#161616")
                    border.width: 1
                    border.color: lit || torchQsMa.pressed ? Theme.amber : "#2b2b2b"
                    Text {
                        anchors.centerIn: parent
                        text: Lang.t("СВЕТ", "TORCH")
                        font.family: Theme.term
                        font.pixelSize: 10
                        font.letterSpacing: 1
                        color: parent.lit ? Theme.amber : Theme.text
                    }
                    MouseArea {
                        id: torchQsMa
                        anchors.fill: parent
                        onClicked: {
                            if (typeof naomiTorch !== "undefined" && naomiTorch)
                                naomiTorch.toggle()
                        }
                    }
                }
                Rectangle {
                    width: (parent.width - 24) / 4
                    height: 36
                    radius: 12
                    color: shotQsMa.pressed ? "#262014" : "#161616"
                    border.width: 1
                    border.color: shotQsMa.pressed ? Theme.amber : "#2b2b2b"
                    Text {
                        anchors.centerIn: parent
                        text: Lang.t("СКРИН", "SHOT")
                        font.family: Theme.term
                        font.pixelSize: 10
                        font.letterSpacing: 1
                        color: Theme.text
                    }
                    MouseArea {
                        id: shotQsMa
                        anchors.fill: parent
                        onClicked: { shade.open = false; shade.requestScreenshot() }
                    }
                }
                Rectangle {   // P09: Radio & Sandbox Kill-Switch
                    width: (parent.width - 24) / 4
                    height: 36
                    radius: 12
                    color: killQsMa.pressed ? "#2b1616" : "#161616"
                    border.width: 1
                    border.color: killQsMa.pressed ? Theme.bad : "#2b2b2b"
                    Text {
                        anchors.centerIn: parent
                        text: Lang.t("БЛОК", "KILL")
                        font.family: Theme.term
                        font.pixelSize: 10
                        font.letterSpacing: 1
                        color: "#e0a94d"
                    }
                    MouseArea {
                        id: killQsMa
                        anchors.fill: parent
                        onClicked: {
                            if (naomiPhone && naomiPhone.wifi) naomiPhone.wifi.call("SetEnabled", [false])
                            if (naomiPhone && naomiPhone.bluetooth) naomiPhone.bluetooth.call("SetPowered", [false])
                            if (naomiPhone && naomiPhone.audio) naomiPhone.audio.call("SetMuted", [true])
                            shade.stopAllSandboxes()
                            shade.open = false
                        }
                    }
                }
                Rectangle {
                    width: (parent.width - 24) / 4
                    height: 36
                    radius: 12
                    color: pwrQsMa.pressed ? "#2b1616" : "#161616"
                    border.width: 1
                    border.color: pwrQsMa.pressed ? "#d96b6b" : "#2b2b2b"
                    Text {
                        anchors.centerIn: parent
                        text: Lang.t("ПИТ.", "PWR")
                        font.family: Theme.term
                        font.pixelSize: 10
                        font.letterSpacing: 1
                        color: "#d96b6b"
                    }
                    MouseArea {
                        id: pwrQsMa
                        anchors.fill: parent
                        onClicked: { shade.open = false; shade.requestPowerMenu() }
                    }
                }
            }

            // Нижний ползунок закрытия
            Item {
                width: parent.width
                height: 22
                Rectangle {
                    anchors.centerIn: parent
                    width: 48; height: 4; radius: 2
                    color: "#3f3f3f"
                }
                DragHandler {
                    id: closePull
                    target: null
                    xAxis.enabled: false
                    property real ty0: 0
                    property real vy: 0
                    onActiveChanged: {
                        if (active) { ty0 = centroid.scenePosition.y; vy = 0; return }
                        shade.open = !(vy < -400 || shade.progress < 0.72)
                        shade.progress = shade.open ? 1 : 0
                    }
                    onTranslationChanged: {
                        if (!active) return
                        vy = centroid.velocity.y
                        const dy = centroid.scenePosition.y - ty0
                        shade.progress = Math.max(0, Math.min(1, 1 + dy / Math.max(1, panel.height)))
                    }
                }
            }
        }
    }
}
