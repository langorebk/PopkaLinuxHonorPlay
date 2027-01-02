// «Настройки» → Экран: яркость и автояркость, гашение экрана, AOD. Частота и разрешение на Nothing Phone (1) —
// справкой: своего драйвера экрана здесь нет (naomiDisplay.renderSize пустой), оболочка их не переключает, панель
// идёт на 120 Гц. Выбор разрешения 720p / 1080p показывается только там, где драйвер есть (Pixel).
// С AOD гашение уводит в AOD — та же полоса называется «AOD через»; это и автоблокировка.
import QtQuick
import Naomi.Ui

SetPage {
    id: page
    readonly property var timeouts: [10, 30, 60, 300, 600, 0]   // с; 0 — не гасить (30 с вместо 3 мин — просьба владельца, 2 декабря 2026)
    property var sys: ({ screen: { width: 0, height: 0 } })
    readonly property bool driver: naomiDisplay.renderSize.width > 0     // свой драйвер экрана: разрешение можно менять
    readonly property int pixels: driver ? naomiDisplay.renderSize.width : ((sys && sys.screen) ? sys.screen.width : 0)
    readonly property bool full: naomiDisplay.renderSize.width >= naomiDisplay.panelSize.width
    title: Lang.t("Экран", "Display")
    note: Math.round(naomiDisplay.refreshHz) + Lang.t(" Гц", " Hz") + (pixels > 0 ? " · " + pixels + "p" : "")

    SetFat {
        icon: "light_mode"
        label: Lang.t("Яркость", "Brightness")
        note: Math.round(naomiPower.brightness * 100) + "%"
        value: naomiPower.brightness
        onMoved: (v) => naomiPower.brightness = v
    }
    Item { width: 1; height: 10 }
    SetSwitchRow {
        title: Lang.t("Автояркость", "Auto brightness")
        sub: !naomiPower.autoBrightness ? "" : naomiPower.ambientLux >= 0 ? Lang.t("вокруг ", "ambient ") + naomiPower.ambientLux + Lang.t(" лк", " lx") : ""
        on: naomiPower.autoBrightness
        onToggled: naomiPower.autoBrightness = !naomiPower.autoBrightness
    }
    SetChoice {   // 720 — дисплей растягивает на панель; смена — перезапуск оболочки (≈ 2 с)
        visible: page.driver
        title: Lang.t("Разрешение", "Resolution")
        note: Lang.t("смена перезапустит оболочку", "changing it restarts the shell")
        options: ["720p", "1080p"]
        current: page.full ? 1 : 0
        onPicked: (i) => { if ((i === 1) !== page.full) naomiDisplay.setRenderWidth(i === 1 ? 1080 : 720) }
    }
    SetInfo {
        visible: !page.driver
        key: Lang.t("Панель", "Panel")
        value: ((page.sys && page.sys.screen && page.sys.screen.width > 0) ? page.sys.screen.width + " × " + page.sys.screen.height + " · " : "")
               + Math.round(naomiDisplay.refreshHz) + Lang.t(" Гц", " Hz")
    }
    SetChoice {
        title: naomiPower.aod ? Lang.t("AOD через", "AOD after") : Lang.t("Гасить экран", "Screen timeout")
        options: Lang.en ? ["10 s", "30 s", "1 m", "5 m", "10 m", "never"] : ["10 с", "30 с", "1 м", "5 м", "10 м", "нет"]
        current: Math.max(0, page.timeouts.indexOf(naomiPower.screenTimeout))
        onPicked: (i) => { if (i >= 0 && i < page.timeouts.length) naomiPower.screenTimeout = page.timeouts[i] }
    }
    SetChoice {   // вкл — через 20 минут без движения панель уходит в малое питание; «без экономии» — не уходит
        title: "Always On"
        options: Lang.en ? ["off", "on", "full power"] : ["выкл", "вкл", "без экономии"]
        current: !naomiPower.aod ? 0 : naomiPower.aodDeep ? 1 : 2
        onPicked: (i) => {
            if (i === 0) { naomiPower.aod = false; return }
            naomiPower.aodDeep = i === 1
            naomiPower.aod = true
        }
    }
    Item { width: 1; height: 8 }
    SetSwitchRow {   // P05: энергосбережение
        title: Lang.t("Энергосбережение", "Battery Saver")
        sub: Lang.t("яркость ≤ 35 %, без размытия и AOD", "caps brightness to 35%, disables blur & AOD")
        on: Theme.look.batterySaver
        onToggled: {
            const next = !Theme.look.batterySaver
            Theme.look.batterySaver = next
            if (next) {
                naomiPower.aod = false
                naomiPower.autoBrightness = false
                if (naomiPower.brightness > 0.35) naomiPower.brightness = 0.35
                Theme.look.homeBlur = 0
            }
        }
    }
    SetSwitchRow {   // G09: скрытие полосы жестов в приложениях
        title: Lang.t("Иммерсивная полоса жестов", "Immersive gesture bar")
        sub: Lang.t("прячет нижнюю палочку внутри приложений", "hides bottom pill inside apps")
        on: Theme.look.hideNavPill
        onToggled: Theme.look.hideNavPill = !Theme.look.hideNavPill
    }
    SetChoice {   // V08: размытие обоев в жесте «домой»
        title: Lang.t("Размытие обоев", "Wallpaper blur")
        options: Lang.en ? ["off", "soft", "med", "high"] : ["выкл", "слабое", "среднее", "сильное"]
        current: Theme.look.homeBlur <= 0 ? 0 : Theme.look.homeBlur <= 3 ? 1 : Theme.look.homeBlur <= 6 ? 2 : 3
        onPicked: (i) => { Theme.look.homeBlur = Theme.look.batterySaver ? 0 : ([0, 2, 5, 8][i] ?? 0) }
    }
    SetChoice {   // P04: профиль питания
        title: Lang.t("Профиль питания", "Power profile")
        options: Lang.en ? ["eco", "balanced", "perf"] : ["эко", "баланс", "макс"]
        current: Theme.look.batterySaver ? 0 : (Theme.look.homeBlur >= 5 ? 2 : 1)
        onPicked: (i) => {
            if (i === 0) {
                Theme.look.batterySaver = true
                naomiPower.aod = false
                naomiPower.autoBrightness = false
                if (naomiPower.brightness > 0.35) naomiPower.brightness = 0.35
                Theme.look.homeBlur = 0
            } else if (i === 1) {
                Theme.look.batterySaver = false
                Theme.look.homeBlur = 2
            } else {
                Theme.look.batterySaver = false
                Theme.look.homeBlur = 5
            }
        }
    }
    SetChoice {   // V09: масштаб шрифта / UI
        title: Lang.t("Масштаб шрифта", "Font scale")
        options: ["90%", "100%", "110%", "120%"]
        current: Theme.look.fontScale <= 0.94 ? 0 : Theme.look.fontScale <= 1.04 ? 1 : Theme.look.fontScale <= 1.14 ? 2 : 3
        onPicked: (i) => { Theme.look.fontScale = [0.9, 1.0, 1.1, 1.2][i] ?? 1.0 }
    }
    SetSwitchRow {   // M08: панель задач внутри приложений
        title: Lang.t("Панель задач в приложениях", "In-app taskbar")
        sub: Lang.t("быстрое переключение недавних программ", "compact dock strip for recent apps")
        on: Theme.look.taskbarInApps
        onToggled: Theme.look.taskbarInApps = !Theme.look.taskbarInApps
    }
    SetSwitchRow {   // S10: опциональный экран блокировки свайпом
        title: Lang.t("Экран блокировки", "Lock screen")
        sub: Lang.t("разблокировка свайпом вверх после сна", "swipe up to unlock after sleep")
        on: Theme.look.lockScreen
        onToggled: Theme.look.lockScreen = !Theme.look.lockScreen
    }
    SetSwitchRow {
        title: Lang.t("Раздельная шторка", "Split quick shade")
        sub: Lang.t("слева уведомления и статус, справа быстрые настройки", "left notifications & status, right quick settings")
        on: Theme.look.splitShade
        onToggled: Theme.look.splitShade = !Theme.look.splitShade
    }
    SetSwitchRow {
        title: Lang.t("Менеджер открытых приложений", "Recent apps switcher")
        sub: Lang.t("удержание нижней полоски и быстрое переключение", "bottom pill hold & horizontal app switching")
        on: Theme.look.recentsEnabled
        onToggled: Theme.look.recentsEnabled = !Theme.look.recentsEnabled
    }
    SetSwitchRow {
        title: Lang.t("Меню всех приложений", "App Drawer")
        sub: Lang.t("список всех программ по свайпу вверх на главном", "swipe up on home screen for all apps")
        on: Theme.look.appDrawerEnabled
        onToggled: Theme.look.appDrawerEnabled = !Theme.look.appDrawerEnabled
    }
    SetSwitchRow {   // P08: автоостановка песочниц при выключении экрана
        visible: typeof naomiSandbox !== "undefined" && naomiSandbox && naomiSandbox.apps && naomiSandbox.apps.length > 0
        title: Lang.t("Останавливать APK во сне", "Stop APKs on sleep")
        sub: Lang.t("выгружает фоновые песочницы при гашении", "stops running sandboxes when screen turns off")
        on: Theme.look.autoStopIdleSbx
        onToggled: Theme.look.autoStopIdleSbx = !Theme.look.autoStopIdleSbx
    }
}
