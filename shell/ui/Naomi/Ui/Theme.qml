// НаомиФон — дизайн: палитра и типографика НаомиОС (docs/DESIGN.md там) на телефоне.
// Фон — чистый чёрный (экран AMOLED: чёрная точка не светится), янтарь, подписи капсом с разрядкой.
// Шрифты — Google (мягкие, скруглённые; SIL OFL, ставит tools/naomi fonts, docs/UI.md «Шрифты»).
// Размеры — в dp (логические точки Qt, 393 × 851).
pragma Singleton
import QtQuick
import QtCore

QtObject {
    readonly property color canvas: "#000000"     // фон всех экранов и панелей
    readonly property color panel: "#0c0c0a"      // приподнятые шторки, модалки, drawer, recents, OSD
    readonly property color surface: "#161614"
    readonly property color surfaceHigh: "#1b1b18"
    readonly property color surfacePressed: "#22211d"
    readonly property color line: "#272621"
    readonly property color lineStrong: "#38362f"
    readonly property color text: "#ece9e3"
    readonly property color muted: "#a9a49a"
    readonly property color dim: "#7d786e"
    // Вид, который выбирают в «Настройки» → «Темы» (1 декабря 2026); помнится в ~/.config/naomi/look.ini.
    //   accent — цвет акцента: amber (янтарь), teal (бирюза), white (белый). Имя amber осталось: его зовут все экраны.
    //   settings — вид главного экрана «Настроек»: showcase («Витрина») или rings («Кольца»).
    //   homeBlur — размытие в жесте «домой»: 0 — нет, 1…10 — наборы Р1…Р10 (ShellView, blurSets); на пробу владельцу.
    //   wallBright — яркость обоев главного: 0.2…1 (1 — как есть); поверх обоев — чёрный слой прозрачностью 1 − wallBright.
    property Settings look: Settings {
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/naomi/look.ini"
        category: "look"
        property string accent: "amber"
        property string settings: "showcase"
        property int homeBlur: 0
        property real wallBright: 1
        property string lang: "ru"      // язык оболочки: ru | en (Lang.qml, docs/LANG.md)
        property bool dnd: false        // S09: режим «Не беспокоить»
        property bool batterySaver: false // P05: энергосбережение
        property bool hideNavPill: false  // G09: скрывать нижнюю полосу в приложениях
        property bool threeFingerShot: false  // G02: скриншот тремя пальцами
        property bool hapticsEnabled: false   // V02: глобальный хаптик
        property real fontScale: 1.0          // V09: масштаб текста/интерфейса
        property string lastSplitTop: ""      // M06: последняя пара split-screen
        property string lastSplitBottom: ""
        property string mutedApps: ""         // S06: пакеты с заглушенными уведомлениями (CSV)
        property bool taskbarInApps: false    // M08: быстрая панель задач внутри приложений
        property bool lockScreen: false       // S10: экран блокировки свайпом
        property bool splitShade: false       // раздельная шторка: слева уведомления, справа быстрые настройки
        property bool recentsEnabled: true    // менеджер открытых приложений (Recents)
        property bool appDrawerEnabled: true  // меню всех приложений (App Drawer)
        property bool strictSandbox: false    // P01: строгий режим песочниц (default-deny)
        property bool autoStopIdleSbx: false  // P08: автоостановка фоновых песочниц во сне
    }
    readonly property color amber: look.accent === "teal" ? "#63b6b0"
                                 : look.accent === "coral" ? "#e06c65"
                                 : look.accent === "sage" ? "#63b682"
                                 : look.accent === "white" ? "#ece9e3"
                                 : "#d8b25a"
    readonly property color amberEdge: Qt.rgba(amber.r, amber.g, amber.b, 0.36)
    readonly property color amberBg: Qt.rgba(amber.r, amber.g, amber.b, 0.16)
    readonly property color amberFill: Qt.rgba(amber.r, amber.g, amber.b, 0.28)
    readonly property color amberFaint: Qt.rgba(amber.r, amber.g, amber.b, 0.12)
    readonly property color teal: "#63b6b0"
    readonly property color bad: "#d9705f"
    readonly property color badBg: Qt.rgba(bad.r, bad.g, bad.b, 0.14)
    readonly property color badEdge: Qt.rgba(bad.r, bad.g, bad.b, 0.45)
    readonly property color good: "#7fc98f"
    readonly property color goodBg: Qt.rgba(good.r, good.g, good.b, 0.14)
    readonly property color goodEdge: Qt.rgba(good.r, good.g, good.b, 0.45)
    readonly property int radiusSm: 12
    readonly property int radiusMd: 16
    readonly property int radiusLg: 24
    readonly property int radiusPill: 999

    readonly property string sans: "Google Sans"         // текст и подписи: с кириллицей, насыщенность 400–700
    readonly property string clock: "Google Sans Flex"   // цифры часов: скругление (ROND) и любая насыщенность; кириллицы нет
    readonly property string mono: "Ubuntu Sans Mono"    // цифры столбиком: HUD
    // «терминальный» моноширинный с кириллицей: погода и дата главного экрана, подписи кнопок под ней. Владельцу
    // понравился (7 декабря 2026); прежде код звал «Adwaita Mono», которого на телефоне нет, — подставлялся этот же
    readonly property string term: "Droid Sans Mono"
    // «Настройки»: мягкий шрифт Google Sans Flex со скруглением (ROND 100) — просьба владельца, 1 декабря 2026.
    // Кириллицы в нём нет: русские буквы берутся из запасного шрифта, латиница и цифры — из него.
    readonly property string soft: "Google Sans Flex"
    readonly property var softAxes: ({ "ROND": 100 })

    readonly property int margin: 22          // поля экрана
    readonly property int pageMargin: 14      // поля «Настроек» — уже (просьба владельца, 1 декабря 2026)
    // полоса выреза камеры сверху (136 пикселей = 49,5 точки): в ней строка состояния (app/qml/StatusBar.qml); окна
    // программ, «Настройки» и шторка начинаются под ней (окно чата — от края: лента идёт под полосу)
    readonly property int statusBarHeight: 50
    // верх названия страницы («Настройки», «Галерея») от низа строки состояния. Было 24 — название стояло слишком
    // низко (замечание владельца 2 декабря 2026); −4 — буквы начинаются сразу под строкой состояния
    readonly property int headTop: -4

    // состояние сотовой сети (naomiPhone.cell.state, служба naomid) — словом
    function cellLabel(state) {
        return ({ nosim: Lang.t("нет sim", "no sim"), searching: Lang.t("поиск", "searching"), unregistered: Lang.t("нет сети", "no service"), denied: Lang.t("отказ сети", "denied"),
                  off: Lang.t("модем выкл", "modem off"), unknown: Lang.t("неизвестно", "unknown") })[state] ?? String(state ?? "")
    }

    // столбики силы сигнала (Bars.level) по 0…100: 0 — ни одного, дальше по четверти
    function signalLevel(strength) { return !(strength > 0) ? 0 : Math.min(4, 1 + Math.floor(strength / 25)) }
    // Wi-Fi одним словом (naomiPhone.wifi)
    function wifiLabel(wifi) {
        if (!wifi) return Lang.t("выкл", "off")
        return !wifi.enabled ? Lang.t("выкл", "off") : wifi.state === "connected" ? Lang.t("подключено", "connected")
             : wifi.state === "connecting" ? Lang.t("подключаюсь", "connecting") : Lang.t("нет сети", "no service")
    }

    // куда идёт звук (naomiPhone.audio.output) — словом
    function outputLabel(output) {
        return ({ speaker: Lang.t("динамик", "speaker"), earpiece: Lang.t("разговорный", "earpiece"), headphones: Lang.t("наушники", "headphones"), bluetooth: "bluetooth",
                  usb: "usb", desk: Lang.t("монитор", "monitor") })[output] ?? Lang.t("звук", "sound")
    }
    // вид устройства Bluetooth по значку BlueZ
    function deviceKind(icon) {
        return ({ "audio-headset": Lang.t("гарнитура", "headset"), "audio-headphones": Lang.t("наушники", "headphones"), "audio-card": Lang.t("колонка", "speaker"),
                  phone: Lang.t("телефон", "phone"), computer: Lang.t("компьютер", "computer"), "input-keyboard": Lang.t("клавиатура", "keyboard"), "input-mouse": Lang.t("мышь", "mouse"),
                  "input-gaming": Lang.t("геймпад", "gamepad"), "input-tablet": Lang.t("планшет", "tablet"), printer: Lang.t("принтер", "printer"),
                  "camera-video": Lang.t("камера", "camera"), "camera-photo": Lang.t("камера", "camera") })[icon] ?? ""
    }

    // движение: открыть быстрее, чем закрыть; кривые без «пружинного» отскока
    readonly property int openMs: 240
    readonly property int closeMs: 200
    readonly property int easing: Easing.OutCubic
}
