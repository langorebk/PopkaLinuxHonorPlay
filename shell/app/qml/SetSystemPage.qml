// «Настройки» → Система: сведения о телефоне (модель, чип, экран, система, ядро, оболочка — раньше отдельный раздел
// «О телефоне»), нагрузка (память, процессор, частоты, видеочип, тепло), входы в «Рабочий стол» и «Браузер» (раньше —
// разделы главной; перенесены по просьбе владельца 7 декабря 2026), обновления, язык, погода (место для главного экрана), HUD разработчика, перезагрузка
// и перезагрузка в загрузчик (FASTBOOT MODE — для прошивки с Mac; просьба владельца, 2 декабря 2026).
// Обе — со второго касания: первое меняет надпись и ждёт 4 с (как раньше плитка, docs/NAOMID.md «Система»).
import QtQuick
import QtCore
import Naomi.Ui

SetPage {
    id: page
    property var sys
    property bool hudOn
    signal hudToggled()
    signal updateRequested()
    signal langRequested()
    signal weatherRequested()
    signal deskRequested()
    signal browserRequested()
    signal sandboxRequested()
    property string armed: ""        // какая строка ждёт второго касания: "reboot", "fastboot", "resetUi"
    readonly property var s: sys || ({})
    function resetLookDefaults() {
        Theme.look.accent = "amber"
        Theme.look.settings = "showcase"
        Theme.look.homeBlur = 0
        Theme.look.wallBright = 1
        Theme.look.dnd = false
        Theme.look.batterySaver = false
        Theme.look.hideNavPill = false
        Theme.look.threeFingerShot = false
        Theme.look.hapticsEnabled = false
        Theme.look.fontScale = 1.0
        Theme.look.lastSplitTop = ""
        Theme.look.lastSplitBottom = ""
        Theme.look.mutedApps = ""
        Theme.look.taskbarInApps = false
        Theme.look.lockScreen = false
        Theme.look.splitShade = false
        Theme.look.recentsEnabled = true
        Theme.look.appDrawerEnabled = true
        Theme.look.strictSandbox = false
        Theme.look.autoStopIdleSbx = false
    }
    function confirm(what, method) {
        if (armed === what) {
            armed = ""
            rebootTimer.stop()
            if (what === "resetUi") {
                resetLookDefaults()
            } else if (naomiPhone && naomiPhone.system) {
                naomiPhone.system.call(method)
            }
        } else {
            armed = what
            rebootTimer.restart()
        }
    }
    function num(v, digits) { return Lang.num(v, digits) }
    Timer { id: rebootTimer; interval: 4000; onTriggered: page.armed = "" }
    Component.onDestruction: rebootTimer.stop()
    title: Lang.t("Система", "System")
    fromBottom: true
    note: s.model || ""

    // о телефоне
    SetInfo { key: Lang.t("Модель", "Model"); value: page.s.model || "…" }
    SetInfo { key: Lang.t("Чип", "Chip"); visible: !!page.s.soc; value: page.s.soc || "" }
    SetInfo {
        key: Lang.t("Экран", "Display")
        value: (page.s.screen && page.s.screen.width > 0) ? page.s.screen.width + " × " + page.s.screen.height + " · "
                                           + Math.round(page.s.screen.hz || 0) + Lang.t(" Гц", " Hz") : "…"
    }
    SetInfo { key: Lang.t("Система", "System"); value: page.s.os || "…" }
    SetInfo { key: Lang.t("Ядро", "Kernel"); value: page.s.kernel ? "Linux " + page.s.kernel : "…" }
    SetInfo { key: "SensorHub"; visible: !!page.s.sensorhub; value: page.s.sensorhub || "" }
    SetInfo { key: Lang.t("Оболочка", "Shell"); value: "UnboundOS Mainline (COR-L29)" }
    Item { width: 1; height: 24 }

    // нагрузка
    SetInfo {
        key: Lang.t("Память", "Memory")
        value: page.s.memTotal > 0 ? page.num((page.s.memUsed || 0) / 1073741824, 1) + Lang.t(" из ", " of ")
                                       + page.num(page.s.memTotal / 1073741824, 1) + Lang.t(" ГБ", " GB") : "…"
    }
    SetInfo { key: Lang.t("Процессор", "Processor"); value: (page.s.cpuLoad == null || page.s.cpuLoad < 0 ? "…" : Math.round(page.s.cpuLoad) + "%") + (page.s.cores > 0 ? " · " + page.s.cores + " " + Lang.n(page.s.cores, "ядро", "ядра", "ядер", "core", "cores") : "") }
    SetInfo {   // кластеры: малые ядра · большие · главное
        key: Lang.t("Частота", "Frequency")
        value: (page.s.freqs && page.s.freqs.length) ? page.s.freqs.map(f => page.num(f, 2)).join(" · ") + Lang.t(" ГГц", " GHz") : "…"
    }
    SetInfo { key: Lang.t("Видеочип", "GPU"); visible: (page.s.gpuMhz || 0) > 0; value: Math.round(page.s.gpuMhz || 0) + Lang.t(" МГц", " MHz") }
    SetInfo {
        key: Lang.t("Тепло", "Heat")
        value: (page.s.cpuC == null || page.s.cpuC < 0 ? "…" : Lang.t("процессор ", "cpu ") + page.num(page.s.cpuC, 1) + "°")
               + (page.s.skinC == null || page.s.skinC < 0 ? "" : Lang.t(" · корпус ", " · case ") + page.num(page.s.skinC, 1) + "°")
    }
    Item { width: 1; height: 24 }

    // что нажимается — внизу, под пальцем
    SetRow {
        visible: sbApps.length > 0
        title: Lang.t("Песочницы Android", "Android Sandboxes")
        readonly property var sbApps: (typeof naomiSandbox !== "undefined" && naomiSandbox && naomiSandbox.apps) ? naomiSandbox.apps : []
        value: sbApps.length > 0 ? Lang.t("приложений: ", "apps: ") + sbApps.length : Lang.t("пусто", "empty")
        lit: sbApps.some(a => a && a.status && a.status.state === "running")
        onOpened: page.sandboxRequested()
    }
    SetRow {   // стол на внешних экранах (docs/SCREENS.md)
        visible: naomiStream.enabled
        title: Lang.t("Рабочий стол", "Desktop")
        readonly property int live: (naomiStream.screens || []).filter(s => s.state === "desk").length
        value: !naomiStream.enabled ? Lang.t("выкл", "off") : live ? Lang.t("экранов: ", "screens: ") + live : Lang.t("ждёт экран", "waiting for a screen")
        lit: naomiStream.enabled && live > 0
        onOpened: page.deskRequested()
    }
    SetRow {   // блокировка рекламы (docs/WEB.md)
        title: Lang.t("Браузер", "Browser")
        value: naomiWeb.shield ? Lang.t("без рекламы", "ads blocked") : Lang.t("с рекламой", "ads shown")
        onOpened: page.browserRequested()
    }
    SetSwitchRow {
        title: "HUD"
        sub: Lang.t("счётчик кадров поверх экрана", "frame counter on top of the screen")
        on: page.hudOn
        onToggled: page.hudToggled()
    }
    SetSwitchRow {
        title: Lang.t("Скриншот тремя пальцами", "3-finger screenshot")
        sub: Lang.t("свайп тремя пальцами вниз", "swipe down with three fingers")
        on: Theme.look.threeFingerShot
        onToggled: Theme.look.threeFingerShot = !Theme.look.threeFingerShot
    }
    SetSwitchRow {
        title: Lang.t("Глобальный хаптик", "Global haptics")
        sub: Lang.t("виброотклик нажатий и жестов", "haptic feedback for taps and gestures")
        on: Theme.look.hapticsEnabled
        onToggled: Theme.look.hapticsEnabled = !Theme.look.hapticsEnabled
    }
    SetRow {   // обновление системы без ядра (docs/UPDATE.md)
        title: Lang.t("Обновления", "Updates")
        readonly property var upd: naomiPhone.update || ({})
        value: upd.state === "reboot" ? Lang.t("нужна перезагрузка", "reboot needed")
             : (upd.count || 0) > 0 ? Lang.t("есть: ", "available: ") + upd.count : Lang.t("свежая", "up to date")
        lit: upd.state === "reboot" || (upd.count || 0) > 0
        onOpened: page.updateRequested()
    }
    SetRow {   // язык оболочки: русский или английский (docs/LANG.md)
        title: Lang.t("Язык", "Language")
        value: Lang.name
        onOpened: page.langRequested()
    }
    SetRow {   // место погоды на главном экране (Weather.qml)
        title: Lang.t("Погода", "Weather")
        value: (Weather.hasPlace && Weather.place) ? (Weather.place.name || "") + (Weather.place.zip ? " " + Weather.place.zip : "") : Lang.t("не задано", "not set")
        onOpened: page.weatherRequested()
    }
    SetRow {   // P10: безопасный сброс настроек интерфейса с двойным подтверждением
        height: 64
        chevron: false
        title: page.armed === "resetUi" ? Lang.t("Нажми ещё раз", "Tap again") : Lang.t("Сброс настроек UI", "Reset UI settings")
        value: page.armed === "resetUi" ? Lang.t("подтвердить", "confirm") : Lang.t("по умолчанию", "defaults")
        onOpened: page.confirm("resetUi", "")
    }
    SetRow {   // загрузчик: на его экране вынуть и вставить кабель — тогда Mac видит телефон (docs/INSTALL.md)
        height: 64
        chevron: false
        title: page.armed === "fastboot" ? Lang.t("Нажми ещё раз", "Tap again") : Lang.t("В режим FASTBOOT", "Reboot to FASTBOOT")
        value: page.armed === "fastboot" ? "" : Lang.t("для прошивки", "for flashing")
        onOpened: page.confirm("fastboot", "RebootBootloader")
    }
    SetRow {   // телефон целиком — службой железа
        height: 64
        chevron: false
        warn: true
        title: page.armed === "reboot" ? Lang.t("Нажми ещё раз", "Tap again") : Lang.t("Перезагрузка", "Reboot")
        onOpened: page.confirm("reboot", "Reboot")
    }
}
