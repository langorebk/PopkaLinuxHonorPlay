// НаомиФон — оболочка: главный экран, программы, строка состояния, HUD (шторки нет — убрана 2 декабря 2026). Экрана блокировки нет (решение
// пользователя, 12 ноября 2026): включили экран — главный; AOD — он же, притушенный (AodScreen).
// Слои снизу вверх: обои → главный экран → программа → строка состояния и зоны жестов → HUD → AOD.
// Программа — страница оболочки («Настройки», экраны проекта студии — "screen:<id>", ProjectPage) или окно
// отдельного процесса («Наоми», «Заметки»)
// (Wayland-клиент, Main.qml → addWindow). Жесты: снизу вверх — домой (программа уменьшается за пальцем;
// процесс остаётся жить); от левого края — назад (сначала клавиатура, потом back() страницы — её лист или
// раздел, потом закрыть программу).
// Клавиатура (Keyboard.qml) выезжает, когда поле ввода просит её (naomiKeyboard); окно программы на это
// время становится ниже. Кнопка питания гасит экран (C++: naomiPower); с AOD поверх всего — AodScreen, переход в
// него и обратно — aodAmount (см. там). Без AOD экран затухает в чёрный (blackout), под чёрным оболочка уходит на
// главный (программа живёт дальше, как после «домой»), и только потом панель выключается; включили — главный
// проявляется из чёрного.
import QtQuick
import QtQuick.Effects
import QtCore
import QtWayland.Compositor
import Naomi.Ui
import Naomi.Screens

Item {
    id: root

    property string app: ""                 // открытая программа; "" — главный экран
    property var recentApps: []             // история открытых программ (для Recents / переключения по нижней полоске)
    property bool recentsOpen: false
    property string splitTopApp: ""
    property string splitBottomApp: ""
    property real splitRatio: 0.5
    property string floatingApp: ""
    property real floatX: 24
    property real floatY: 110
    property real floatW: 320
    property real floatH: 480
    property real shotFlash: 0
    property bool shotToast: false
    property string lastShotPath: ""
    property bool locked: false             // S10: опциональный экран блокировки свайпом
    property real swipeHomeX: 0
    property real swipeHomeY: 0
    property real swipeHomeProgress: 0
    property bool bottomDragging: false
    property bool bottomHoldFired: false
    property string pillPreviewName: ""
    property real bottomDragDy: 0
    Behavior on swipeHomeX { enabled: !root.bottomDragging; NumberAnimation { duration: 180; easing.type: Theme.easing } }
    Behavior on swipeHomeY { enabled: !root.bottomDragging; NumberAnimation { duration: 180; easing.type: Theme.easing } }
    Behavior on swipeHomeProgress { enabled: !root.bottomDragging; NumberAnimation { duration: 180; easing.type: Theme.easing } }
    readonly property bool canGoBack: root.keyboardUp || powerMenu.open || quickShade.open || root.recentsOpen || appDrawer.open || homeScreen.menuOpen || root.floatingApp !== "" || root.splitTopApp !== "" || (root.app !== "" && !root.appOwnsBack)
    Timer { id: shotToastTimer; interval: 3200; onTriggered: root.shotToast = false }
    function haptic(ms) {
        if (!Theme.look.hapticsEnabled) return
        if (typeof naomiHaptics !== "undefined" && naomiHaptics)
            naomiHaptics.pulse(ms || 35)
    }
    function takeScreenshot() {
        root.grabToImage(function(result) {
            if (!root || !result) return
            root.shotFlash = 0.85
            shotFlashAnim.restart()
            const path = naomiGallery.newScreenshotPath()
            if (result.saveToFile(path)) {
                root.lastShotPath = path
                naomiGallery.rescan()
                root.shotToast = true
                shotToastTimer.restart()
            }
        })
    }
    property string settingsSection: ""     // раздел «Настроек» ("wifi", "bluetooth"), пока их страница ещё создаётся
    // Программа над главным — Naomi.Ui Axis (переходы Unbound Studio для 7″, docs/SHELL.md «Переходы»):
    // 0 — главный, 1 — программа. Открыть — вбок, так же, как раздел внутри «Настроек» (0,30 с: главный уезжает
    // влево и гаснет, программа приезжает справа; просьба владельца 2 декабря 2026, прежде было fade through с ростом
    // с 0,92); «назад» — вбок, как назад из галереи (0,26 с по оставшемуся,
    // обратно — 0,16 с; сдвиг 28 dp ≈ 30 px платы); «домой» снизу вверх — по вертикали, как уход на циферблат
    // (0,38 с, 37 dp). Вид выбирается в начале перехода (useAxis)
    Axis { id: appAx; dir: -1; shift: 28; onSettled: (at) => root.appSettled(at) }
    property bool appAxisY: false
    // Переход жеста «домой» (по вертикали) — «Дыхание» с подъёмом (решение владельца 2 декабря 2026; «Карточка» и
    // прежний сдвиг убраны, выбора в «Темах» больше нет): программа тает за первую половину хода, уменьшаясь на 3 %
    // и поднимаясь на 24 точки — в ту же сторону, куда идёт палец; главный экран проявляется
    // на месте. Палец ведёт appAx.progress (1 — программа, 0 — главный). «Назад» вбок и открытие — через Axis.
    readonly property bool homeFx: appAxisY
    readonly property real homeC: 1 - appAx.progress                       // ход закрытия
    function part(v, from, len) { return Math.max(0, Math.min(1, (v - from) / len)) }
    readonly property real homeOut: part(homeC, 0, 0.5)                    // уход программы
    readonly property real homeIn: part(homeC, 0.37, 0.63)                 // приход главного
    // Размытие в этом переходе — на пробу (просьба владельца 2 декабря 2026: все десять вариантов из макетов на
    // телефон, выберет руками; «Настройки» → «Темы» → «Размытие», Theme.look.homeBlur). Набор:
    // [размытие уходящего, dp; с какой доли его ухода; размытие приходящего, dp; до какой доли прихода держать;
    //  до какой прозрачности тает уходящий (0 — до конца)]. Слой и эффект включаются только на время перехода.
    readonly property var blurSets: [[0, 0, 0, 0, 0],
        [6, 0.4, 6, 0, 0], [6, 0, 6, 0, 0], [12, 0.4, 12, 0, 0], [12, 0, 12, 0, 0], [24, 0.25, 24, 0, 0],
        [12, 0.3, 0, 0, 0], [0, 0, 12, 0, 0], [6, 0.4, 18, 0, 0], [10, 0.4, 14, 0.6, 0], [24, 0, 12, 0, 0.35]]
    readonly property var blurSet: blurSets[Theme.look.homeBlur] ?? blurSets[0]
    readonly property bool blurRun: homeFx && homeC > 0 && homeC < 1
    // Слои размытия готовятся заранее — с касания нижней полосы (homePrep), а не в первом кадре жеста. Включение
    // трёх слоёв (обои, главный, программа) — это создание эффектов и памяти под них: 26–41 мс, 3–5 кадров стоят,
    // потом картинка догоняет палец рывком (замер 7 декабря 2026, docs/SMOOTH.md). Пока палец до порога жеста,
    // ничего не движется — замирания не видно. Без размытия (blurSet 0) слоёв нет и готовить нечего
    readonly property bool homePrep: app !== "" && root.bottomDragging
    readonly property bool blurLayers: blurRun || homePrep
    readonly property real appBlur: blurRun ? blurSet[0] * part(homeOut, blurSet[1], 1 - blurSet[1]) : 0     // dp
    readonly property real homeBlur: blurRun ? blurSet[2] * (1 - part(homeIn, blurSet[3], 1 - blurSet[3])) : 0
    readonly property real appOpacity: !homeFx ? appAx.newAlpha
                                       : blurSet[4] > 0 ? (homeOut >= 1 ? 0 : 1 - (1 - blurSet[4]) * homeOut) : 1 - homeOut
    readonly property real appScale: homeFx ? 1 - 0.03 * homeOut : appAx.newScale
    readonly property real appDx: homeFx ? 0 : appAx.newDelta
    readonly property real appDy: homeFx ? -24 * homeOut : 0
    readonly property real homeOpacity: !homeFx ? appAx.oldAlpha : blurSet[3] > 0 ? Math.min(1, homeIn * 1.4) : homeIn
    // При уходе с программы (и «назад», и «домой») главный экран не едет и не растёт — только проявляется: кнопка
    // «Настройки» стоит на месте, как часы и батарея в строке состояния (просьба владельца 2 декабря 2026; прежде
    // «назад» вёл его сбоку, «домой» — с 103 %). Сдвигается он только при открытии программы (appAx.forward)
    readonly property real homeDx: !homeFx && appAx.forward ? appAx.oldDelta : 0
    property bool hudOn: false              // HUD разработчика — включается в «Настройки» → «Система»
    property date now: new Date()

    // программы — отдельные процессы: «Браузер» (apps/web), «Файлы» (apps/files)
    readonly property var external: ["web", "files"]
    // страница открытой программы-страницы («Настройки», экран проекта) — ей жест «назад» (backKind …)
    readonly property var appPage: app === "settings" ? settingsLoader.item : app === "gallery" ? galleryLoader.item
                                 : app === "camera" ? cameraLoader.item
                                 : app.startsWith("sandbox:") ? sandboxLoader.item : appLoader.item
    property bool cameraUsed: false         // «Камеру» открывали: страница живёт дальше, сама камера — только пока открыта
    property bool galleryUsed: false        // «Галерею» открывали: её страница создана и живёт дальше, как «Настройки»

    // Проект студии NaomiPhone (naomiProject, docs/SHELL.md «Проект студии»): первый экран — главный (у проектов,
    // сделанных, пока была блокировка, первый был ею — тогда главный — их main); нет проекта — свои экраны. Шторка
    // тянется, только если на главном проекта есть её слой. Load студии меняет файл — экраны меняются сразу
    readonly property var project: naomiProject.loaded ? naomiProject.data : null
    readonly property var projectScreens: project && project.screens ? project.screens : []
    readonly property var projectHome: (project && project.main ? projectScreens.find(s => s.id === project.main) : null)
                                       ?? (projectScreens.length ? projectScreens[0] : null)
    // AOD проекта: его экран Always On (ready "aod"), нет — главный, притушенный (AodScreen)
    readonly property var projectAod: projectScreens.find(s => s.ready === "aod") ?? null
    // Обои проекта (System → Wallpaper студии; Naomi.Screens Wallpaper) — под главным: стоят на месте, пока над ним
    // открывается программа; в AOD (wall.aod, по умолчанию да) — притушенные, ещё темнее слоёв; иначе гаснут.
    // Картинки проекта — рядом с его файлом, в assets/
    readonly property var wall: {
        const w = project && project.functions ? project.functions.wallpaper : null
        return w && w.on && w.file ? w : null
    }
    readonly property bool wallHome: wall !== null && projectHome !== null
    readonly property bool wallAod: wall !== null && wall.aod !== false
    // Свои обои главного («Настройки» → «Темы» → «Обои», naomiWallpaper — wallpaper_store.h): готовая вырезка под
    // размер экрана. Показываются, когда у проекта студии своих обоев нет. В AOD гаснут (экран AMOLED: чёрное не
    // светится и не выгорает); под открытой программой не рисуются вовсе.
    readonly property bool ownWall: !wallHome && naomiWallpaper.current.toString() !== ""
    readonly property string assetBase: "file://" + naomiProject.path.replace(/[^\/]*$/, "") + "assets/"
    readonly property bool shadeAllowed: project === null
                                         || (projectHome !== null && Array.isArray(projectHome.layers) && projectHome.layers.some(l => l.type === "shade" && !l.hidden))
    // Экран проекта по ссылке слоя (с главного): поверх главного, как программа ("screen:<id>", ProjectPage);
    // экран программы проекта (его строка ведёт туда) — сама программа телефона
    function openScreen(id) {
        const apps = project && project.apps ? project.apps : []
        const a = apps.find(x => x.to === id)
        if (a && a.id) openApp(a.id)
        else if (projectScreens.some(s => s.id === id)) openApp("screen:" + id)
    }
    onProjectChanged: {
        if (project === null && app.startsWith("screen:")) closeApp()
        applyFunctions()
    }

    // Функции System проекта (Always On, кнопка питания, Wi-Fi, Bluetooth, клавиатура) — настройки телефона. Только
    // те, что заданы в проекте (в студии их меняли руками: project.functions[id], лишь тронутые поля); остальные —
    // как на телефоне. Load (studio.loaded новый, без live) ставит все заданные; Live и перезапуск оболочки — только
    // изменившиеся с прошлого раза (studio.ini): что поменяли на самом телефоне, остаётся до новой правки в студии
    Settings {
        id: applied
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/naomi/studio.ini"
        category: "applied"
        property string functions: ""     // функции проекта, поставленные в прошлый раз (JSON)
        property string load: ""          // studio.loaded того Load
    }
    function applyFunctions() {
        if (!project || !naomiPhone.available) return   // (служба железа ещё не ответила — когда ответит)
        const fns = project.functions || {}
        const meta = project.studio || {}
        let before = {}
        try { before = applied.functions ? JSON.parse(applied.functions) : {} } catch (e) {}
        const freshLoad = !meta.live && (meta.loaded || "") !== applied.load
        for (const id of ["aod", "power", "wifi", "bt", "keyboard"]) {
            const f = fns[id]
            if (f === undefined || f === null) continue
            if (!freshLoad && JSON.stringify(f) === JSON.stringify(before[id])) continue
            applyFunction(id, f)
        }
        applied.functions = JSON.stringify(fns)
        if (!meta.live) applied.load = meta.loaded || ""
    }
    function applyFunction(id, f) {
        console.info("naomi: функция проекта", id, JSON.stringify(f))
        if (id === "aod") {
            if ("on" in f) naomiPower.aod = !!f.on
            if ("deep" in f) naomiPower.aodDeep = !!f.deep
            if ("after" in f) naomiPower.screenTimeout = f.after
        } else if (id === "power") {
            naomiPower.powerKey = f.on === false ? "none" : (f.act || "lock")
        } else if (id === "wifi") {
            if ("on" in f && naomiPhone && naomiPhone.wifi && !!f.on !== naomiPhone.wifi.enabled) naomiPhone.wifi.call("SetEnabled", [!!f.on])
        } else if (id === "bt") {
            if ("on" in f && naomiPhone && naomiPhone.bluetooth && !!f.on !== naomiPhone.bluetooth.powered) naomiPhone.bluetooth.call("SetPowered", [!!f.on])
        } else if (id === "keyboard") {
            if (f.langs) keyboard.langs = f.langs
        }
    }

    // окна программ-процессов: имя → { pid, xdgSurface, toplevel }
    property var windows: ({})
    property bool sandboxConfigOnly: false
    readonly property var appWindow: windows[app] ?? null
    // у программы-процесса открыт свой раздел (заметка в блокноте): заголовок её окна начинается с «‹». Тогда
    // жест «назад» от края оболочка не берёт — касание достаётся окну, и раздел закрывает сама программа
    readonly property bool appOwnsBack: !!(appWindow && appWindow.toplevel && appWindow.toplevel.title && appWindow.toplevel.title.startsWith("\u2039"))
    // программы во весь экран, и под вырезом камеры: окно — от верхнего края, что попадёт под вырез, программа
    // решает сама. Остальные — под полосой
    readonly property var underCutout: []
    // Программа сама попросила весь экран (naomiApps.Fullscreen по шине: браузер — видео на весь экран, docs/WEB.md,
    // «Видео на весь экран и поворот»): pid → true. Её окно — от верхнего края, строки состояния нет
    property var fullPids: ({})
    readonly property bool appFull: appWindow !== null && fullPids[appWindow.pid] === true
    onAppFullChanged: fitWindow()
    Connections {
        target: naomiApps
        // открыть по шине (org.naomi.Shell.Apps.Open) — только свои программы телефона
        function onOpenRequested(name) {
            if (root.external.includes(name) || ["settings", "gallery", "camera"].includes(name))
                root.openApp(name)
        }
        function onFullscreenRequested(pid, on) {
            const f = Object.assign({}, root.fullPids)
            if (on) f[pid] = true
            else delete f[pid]
            root.fullPids = f
        }
    }
    // верх окна программы: под полосой выреза камеры, край на целом пикселе панели (50 точек — это 137,5
    // пикселя, встаёт на 138); у программ под вырезом и во весь экран — 0
    function appTop(name) {
        return underCutout.includes(name) || name.startsWith("screen:") || (name === app && appFull) ? 0
             : Math.round(Theme.statusBarHeight * naomiDensity) / naomiDensity
    }

    // Размер окна программы — в целых пикселях панели (у программы QT_SCALE_FACTOR = плотность,
    // docs/SHELL.md, «Окна программ»): всё ниже appTop, кроме клавиатуры. Окно оболочки в
    // точках округлено вверх (393 × 851 = 1080,75 × 2340,25 пикселя), поэтому экран — floor.
    function windowSize(name) {
        const d = naomiDensity
        return Qt.size(Math.max(1, Math.floor(width * d)),
                       Math.max(1, Math.floor(height * d) - Math.round(appTop(name) * d) - (keyboardUp ? Math.round(keyboard.height * d) : 0)))
    }
    function fitWindow() {
        if (appWindow && appWindow.toplevel)
            appWindow.toplevel.sendFullscreen(windowSize(app))
    }

    // Main.qml: новое окно клиента. Программу узнаём по pid процесса.
    function addWindow(toplevel, xdgSurface) {
        const c = xdgSurface && xdgSurface.surface ? xdgSurface.surface.client : null
        if (!c)
            return
        const pid = c.processId
        let name = Object.keys(running).find(n => running[n] === pid)
        if (!name && root.app.startsWith("sandbox:") && !root.sandboxConfigOnly)
            name = root.app
        if (!name) {
            console.warn("naomi: окно неизвестного процесса", pid)
            return
        }
        toplevel.sendFullscreen(windowSize(name))
        const w = Object.assign({}, windows)
        // Второе окно той же программы (окно выбора файла у браузера) встаёт поверх первого, первое помним под ним:
        // раньше второе окно затирало первое, и после его закрытия программа оставалась на заставке (3 декабря 2026)
        const under = w[name]
        w[name] = { pid: pid, xdgSurface: xdgSurface, toplevel: toplevel,
                    below: under && under.pid === pid && under.xdgSurface && under.xdgSurface.surface ? under : null }
        windows = w
        // Track surface teardown per window so background sandbox/external apps don't leak stale entries
        if (xdgSurface && xdgSurface.surface && xdgSurface.surface.surfaceDestroyed) {
            xdgSurface.surface.surfaceDestroyed.connect(() => root.removeWindow(name, xdgSurface))
        }
    }
    function removeWindow(name, onlySurface) {
        const cur = windows[name]
        if (!cur) return
        if (onlySurface) {
            if (cur.xdgSurface !== onlySurface) {
                if (cur.below && cur.below.xdgSurface === onlySurface) {
                    const wb = Object.assign({}, windows)
                    wb[name] = Object.assign({}, cur, { below: null })
                    windows = wb
                }
                return
            }
        }
        const w = Object.assign({}, windows)
        const below = cur.below
        if (below && below.xdgSurface && below.xdgSurface.surface) {   // закрылось верхнее окно — снова первое
            w[name] = below
            windows = w
            return
        }
        delete w[name]
        windows = w
        if (app === name)
            closeApp()
    }
    property var running: ({})        // имя → pid запущенных программ

    // Фокус клавиатуры Wayland — только у открытой программы: у кого он есть, та активна. Без него поле
    // программы теряет фокус — курсор не мигает, клавиатура прячется, программа ничего не рисует.
    // Дома и при погасшем экране фокуса нет ни у кого.
    function setAppActive(active) {
        if (active) {
            if (appSurface.visible)
                appSurface.takeFocus()
        } else {
            root.forceActiveFocus()
            naomiApps.releaseFocus()
        }
    }
    Connections {
        target: naomiApps
        function onExited(pid, name, code) {
            if (root.fullPids[pid]) {
                const f = Object.assign({}, root.fullPids)
                delete f[pid]
                root.fullPids = f
            }
            const r = Object.assign({}, root.running)
            delete r[name]
            root.running = r
            root.removeWindow(name)
        }
    }

    // Открыть программу — один путь для всех: готова — сразу переход; нет — переход, когда будет готова.
    // Готова: у процесса («Наоми», «Заметки») уже есть окно с картинкой; страница «Настроек» создана (это
    // делается один раз, в фоне после запуска оболочки, — дальше она живёт, как процесс); страница экрана
    // проекта или заставка программы, которая только запускается, загрузилась (appLoader, в фоне: создание
    // прямо во время анимации стоило пропущенного кадра на каждое открытие).
    function pushRecent(name) {
        if (!name || name === "" || name.startsWith("screen:")) return
        const next = recentApps.filter(x => x !== name)
        next.unshift(name)
        recentApps = next.slice(0, 12)
    }
    function buildRecentsModel() {
        const out = []
        const sbxs = naomiSandbox.apps ?? []
        const seen = {}
        const labelFor = (id) => {
            if (id === "settings") return { title: Lang.t("Настройки", "Settings"), icon: "settings", isSandbox: false, pkg: "" }
            if (id === "gallery") return { title: Lang.t("Галерея", "Gallery"), icon: "gallery", isSandbox: false, pkg: "" }
            if (id === "camera") return { title: Lang.t("Камера", "Camera"), icon: "camera", isSandbox: false, pkg: "" }
            if (id === "web") return { title: Lang.t("Браузер", "Browser"), icon: "web", isSandbox: false, pkg: "" }
            if (id === "files") return { title: Lang.t("Файлы", "Files"), icon: "files", isSandbox: false, pkg: "" }
            if (id.startsWith("sandbox:")) {
                const pkg = id.substring(8)
                const s = sbxs.find(x => x.pkg === pkg)
                return { title: (s && s.name) ? s.name : pkg, icon: (s && s.icon) ? s.icon : "shield", isSandbox: true, pkg: pkg }
            }
            return { title: id, icon: "shield", isSandbox: false, pkg: "" }
        }
        // Include open history + any running sandboxes
        const ids = recentApps.slice()
        for (let i = 0; i < sbxs.length; ++i) {
            if (sbxs[i].status && sbxs[i].status.state === "running") {
                const sid = "sandbox:" + sbxs[i].pkg
                if (!ids.includes(sid)) ids.push(sid)
            }
        }
        for (let i = 0; i < ids.length; ++i) {
            const id = ids[i]
            if (seen[id]) continue
            seen[id] = true
            const meta = labelFor(id)
            out.push({ id: id, title: meta.title, icon: meta.icon, isSandbox: meta.isSandbox, pkg: meta.pkg, active: id === root.app })
        }
        return out
    }
    function openApp(name, section = "") {
        recentsOpen = false
        pushRecent(name)
        if (app.startsWith("screen:") && name !== app && appAx.atRest)
            appAx.jump(0)                   // с экрана проекта в программу: переход открытия заново, от главного
        if (name === "settings") {
            settingsSection = section
            if (settingsLoader.item && section !== "")   // на экране — переходом, спрятанные — сразу
                settingsLoader.item.openSection(section, app === "settings")
            // открыли с главного экрана без раздела — всегда с главной страницы «Настроек», а не там, где вышли
            // (просьба владельца, 2 декабря 2026)
            else if (settingsLoader.item && app !== "settings")
                settingsLoader.item.openSection("", false)
        }
        if (name === "gallery") {           // с главного экрана — всегда с сетки, а не с открытого снимка
            galleryUsed = true
            if (galleryLoader.item && app !== "gallery") galleryLoader.item.reset()
        }
        if (name === "camera")
            cameraUsed = true
        if (root.splitTopApp !== "") {
            root.splitTopApp = ""
            root.splitBottomApp = ""
        }
        if (name.startsWith("sandbox:")) {
            sandboxConfigOnly = false
            const pkg = name.substring(8)
            naomiSandbox.launch(pkg)
        }
        if (external.includes(name) && running[name] === undefined) {
            const pid = naomiApps.launch(name)
            if (pid < 0)
                return
            const r = Object.assign({}, running)
            r[name] = pid
            running = r
        }
        app = name
        if (appReady(name))
            startOpen()
    }
    function appReady(name) {
        if (name === "settings")
            return settingsLoader.status === Loader.Ready
        if (name === "gallery")
            return galleryLoader.status === Loader.Ready
        if (name === "camera")
            return cameraLoader.status === Loader.Ready
        if (name.startsWith("sandbox:"))
            return sandboxConfigOnly ? sandboxLoader.status === Loader.Ready : (drawn(name) || appLoader.status === Loader.Ready)
        return drawn(name) || appLoader.status === Loader.Ready
    }
    function drawn(name) {          // у программы-процесса есть окно с картинкой
        const w = windows[name]
        return !!(w && w.xdgSurface && w.xdgSurface.surface && w.xdgSurface.surface.hasContent)   // (процесс ушёл — поверхности нет)
    }
    // программа стала готова, пока ждали (окно ещё открывается — не трогать)
    function openWhenReady(name) {
        if (app === name && appAx.atRest && appAx.progress === 0)
            startOpen()
    }
    function useAxis(vertical, fade) {      // только с места: на ходу вид не меняется
        if (!appAx.atRest) return
        appAxisY = vertical
        appAx.fade = !!fade
        appAx.dir = vertical ? 1 : -1
        appAx.shift = vertical ? 37 : 28
    }
    function startOpen() {
        useAxis(false, false)
        appAx.goTo(1, 300, false)
    }
    // закрыть: «назад» — вбок, «домой» (byHome) — по вертикали
    function closeApp(byHome) {
        if (app === "")
            return
        setAppActive(false)
        useAxis(!!byHome)
        appAx.goTo(0, byHome ? 380 : 260, true)
    }
    function appSettled(at) {
        if (at === 0) app = ""
        else setAppActive(true)
    }
    // жест «домой» или «назад» с программы: палец ведёт переход (appAx), отпустили — решает Axis
    function appGestureBegin(byHome) {
        appAx.finish()                // прошлый переход ещё доезжал — доиграть сразу: новый жест — новый переход
        if (app === "" || appAx.progress < 1) return false
        useAxis(byHome)
        setAppActive(false)
        appAx.dragBegin()
        return true
    }
    function appGestureEnd(byHome, v) {
        if (appAx.decide(v) === 0) closeApp(byHome)
        else appAx.goTo(1, byHome ? 380 : 160, byHome)
    }

    // часы: обновляем раз в минуту и только при включённом экране или AOD — без лишних кадров
    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: naomiPower.displayOn || naomiPower.dozing
        onTriggered: {
            const d = new Date()
            if (d.getMinutes() !== root.now.getMinutes() || d.getHours() !== root.now.getHours()
                    || d.getDate() !== root.now.getDate()) {
                root.now = d
                // погода главного: раз в минуту проверить возраст, запрос — только если данным больше 30 минут
                // (Weather.qml); в AOD не спрашиваем
                if (naomiPower.displayOn) Weather.touch()
            }
        }
    }
    // датчики (naomid): свет — для автояркости, пока горит экран; движение — в AOD со второй ступенью (сдвинули —
    // панель из малого питания, отсчёт заново); экран погашен — датчики стоят
    readonly property bool wantLight: naomiPower.displayOn && naomiPower.autoBrightness
    readonly property bool wantMotion: naomiPower.watchMotion
    function watchSensors() {
        naomiPhone.sensors.call("Watch", [(wantLight ? ["light"] : []).concat(wantMotion ? ["motion"] : [])])
    }
    onWantLightChanged: watchSensors()
    onWantMotionChanged: watchSensors()
    readonly property var motion: naomiPhone.sensors.motion   // счётчик движений службы
    onMotionChanged: naomiPower.moved()
    Component.onCompleted: { watchSensors(); applyFunctions(); Weather.touch() }   // (Load перезапустил оболочку — его функции)
    Connections {
        target: naomiPhone
        function onAvailableChanged() { if (naomiPhone.available) root.watchSensors(), root.applyFunctions() }   // naomid перезапустилась
    }
    Binding { target: naomiPower; property: "ambientLux"; value: naomiPhone.sensors.light }

    // Переход в AOD и обратно: 0 — обычный экран, 1 — AOD; ход ведёт naomiPower на каждом кадре (вместе с
    // яркостью). Главный тускнеет на месте под чёрным поверх всего (AodScreen)
    readonly property real aodAmount: naomiPower.aodAmount

    Connections {
        target: naomiPower
        function onDisplayOnChanged() {
            if (naomiPower.displayOn)
                Weather.touch()
            if (!naomiPower.displayOn) {
                if (Theme.look.lockScreen)
                    root.locked = true
                if (Theme.look.autoStopIdleSbx && typeof naomiSandbox !== "undefined" && naomiSandbox) {
                    const list = naomiSandbox.apps ?? []
                    for (let i = 0; i < list.length; ++i)
                        if (list[i].status && list[i].status.state === "running")
                            naomiSandbox.stop(list[i].pkg)
                }
                root.goHome()
            }
        }
        // гаснет совсем: под чёрным — на главный, его кадр уйдёт на панель до выключения (включат — сразу главный)
        function onBlackoutChanged() {
            if (naomiPower.blackout >= 1)
                root.goHome()
        }
    }
    // на главный сразу, без перехода (экран погас или ушёл в чёрный по пути в AOD): программа живёт дальше
    function goHome(keepOverlays) {
        root.bottomDragging = false
        root.bottomDragDy = 0
        root.pillPreviewName = ""
        root.swipeHomeX = 0
        root.swipeHomeY = 0
        root.swipeHomeProgress = 0
        setAppActive(false)
        Qt.inputMethod.hide()
        if (!keepOverlays) {
            root.recentsOpen = false
            recentsOverlay.pulling = false
            recentsOverlay.progress = 0
            appDrawer.open = false
            appDrawer.pulling = false
            appDrawer.progress = 0
            quickShade.open = false
            quickShade.progress = 0
            powerMenu.open = false
            homeScreen.menuOpen = false
            root.splitTopApp = ""
            root.splitBottomApp = ""
            root.floatingApp = ""
        }
        if (app !== "") {
            appAx.jump(0)
            app = ""
        }
    }

    Item {   // обои главного: размываются в жесте «домой» вместе с кнопками (тем же радиусом, homeBlur)
        anchors.fill: parent
        layer.enabled: root.blurLayers && root.blurSet[2] > 0 && (root.wallHome || root.ownWall)
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 64
            blur: Math.min(1, root.homeBlur * naomiDensity / 64)
            autoPaddingEnabled: false   // края обоев не тают в прозрачное — размытие берёт крайние пиксели
        }
        Wallpaper {   // обои главного
            anchors.fill: parent
            visible: root.wallHome && opacity > 0
            wall: root.wall
            assetBase: root.assetBase
            opacity: (root.wallAod ? aod.wallIn : 1 - root.aodAmount)
        }
        Image {   // свои обои главного: файл уже размером с экран — ни пересчёта, ни уменьшенных копий
            anchors.fill: parent
            source: root.ownWall ? naomiWallpaper.current : ""
            asynchronous: true
            smooth: true
            visible: root.ownWall && opacity > 0 && !(root.app !== "" && appAx.atRest && appAx.progress === 1)
            opacity: 1 - root.aodAmount
        }
        Rectangle {   // в AOD обои ещё темнее слоёв (часы читаются)
            anchors.fill: parent
            color: Theme.canvas
            visible: root.wallHome && root.wallAod && opacity > 0
            opacity: 0.35 * root.aodAmount
        }
        Rectangle {   // яркость обоев («Темы» → ползунок под обоями, Theme.look.wallBright): чёрный слой, без шейдера
            anchors.fill: parent
            color: Theme.canvas
            visible: (root.wallHome || root.ownWall) && opacity > 0
                     && !(root.app !== "" && appAx.atRest && appAx.progress === 1)   // под открытой программой не рисуется
            opacity: 1 - Math.max(0.2, Math.min(1, Theme.look.wallBright))
        }
    }
    HomeScreen {
        id: homeScreen
        anchors.fill: parent
        enabled: root.app === "" && !appDrawer.open && !root.recentsOpen && !quickShade.open && !powerMenu.open && root.floatingApp === "" && root.splitTopApp === ""
        screen: root.projectHome
        projectApps: root.project && root.project.apps ? root.project.apps : []
        now: root.now
        glass: root.wallHome || root.ownWall ? "transparent" : Theme.canvas
        shiftX: aod.shiftX; shiftY: aod.shiftY   // (в AOD — против выгорания)
        backdrop: aod.wallIn                     // (вторая ступень AOD: без панели «Background»)
        visible: root.homeOpacity > 0 || root.bottomDragging || (root.homePrep && root.blurSet[2] > 0)
        opacity: Math.max(root.homeOpacity, root.bottomDragging ? root.swipeHomeProgress : 0)
        scale: root.bottomDragging ? (0.95 + 0.05 * root.swipeHomeProgress) : (1.0 - 0.05 * appAx.progress)
        layer.enabled: root.blurLayers && root.blurSet[2] > 0
        layer.effect: MultiEffect {   // размытие — в пикселях панели: dp × плотность, не больше blurMax
            blurEnabled: true
            blurMax: 64
            blur: Math.min(1, root.homeBlur * naomiDensity / 64)
        }
        transform: Translate { x: root.homeDx }
        onOpen: (name) => root.openApp(name)
        onOpenScreen: (id) => root.openScreen(id)
        onOpenSandboxConfig: (pkg) => { root.sandboxConfigOnly = true; root.app = "sandbox:" + pkg; if (root.appReady(root.app)) root.startOpen() }
        onSleepRequested: { root.haptic(25); naomiPower.sleep() }
        onDrawerOpenRequested: if (Theme.look.appDrawerEnabled) appDrawer.open = true
        onDrawerDragBegin: { if (!Theme.look.appDrawerEnabled) return; appDrawer.pulling = true; appDrawer.progress = 0 }
        onDrawerDragMove: (dy) => { if (!Theme.look.appDrawerEnabled) return; appDrawer.progress = Math.max(0, Math.min(1, dy / 260)) }
        onDrawerDragEnd: (dy, vy) => {
            if (!Theme.look.appDrawerEnabled) return
            appDrawer.pulling = false
            const wantOpen = dy > 75 || vy < -350
            appDrawer.open = wantOpen
            appDrawer.progress = wantOpen ? 1 : 0
        }
        onShadeDragBegin: (startX) => {
            if (!root.shadeAllowed) return
            quickShade.mode = Theme.look.splitShade ? (startX < root.width * 0.5 ? "notif" : "qs") : "unified"
            quickShade.dragging = true
        }
        onShadeDragMove: (dy) => {
            if (!root.shadeAllowed) return
            quickShade.progress = Math.max(0, Math.min(1, dy / 220))
        }
        onShadeDragEnd: (dy, vy) => {
            if (!root.shadeAllowed) return
            quickShade.dragging = false
            const wantOpen = dy > 75 || vy > 350
            quickShade.open = wantOpen
            quickShade.progress = wantOpen ? 1 : 0
        }
    }

    Item {
        id: appLayer
        anchors.fill: parent
        visible: root.app !== "" && (root.appOpacity > 0 || root.bottomDragging)
        opacity: root.bottomDragging ? Math.max(0.15, 1 - 0.35 * root.swipeHomeProgress) : root.appOpacity
        scale: root.bottomDragging ? (1 - 0.42 * root.swipeHomeProgress) : (homeFx ? (1 - 0.03 * homeOut) : 1)
        layer.enabled: root.blurLayers && root.blurSet[0] > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 64
            blur: Math.min(1, root.appBlur * naomiDensity / 64)
        }
        transform: Translate {
            x: root.bottomDragging ? (root.swipeHomeX * 0.45) : (homeFx ? 0 : appAx.newDelta)
            y: root.bottomDragging ? (root.swipeHomeY * 0.55) : (homeFx ? -24 * homeOut : 0)
        }
        // «Настройки» — как программа-процесс: создаются один раз, в фоне после запуска оболочки, и после
        // закрытия не выгружаются, а прячутся (на экране — только пока открыты; спрятанные ничего не опрашивают)
        Loader {
            id: settingsLoader
            anchors.fill: parent
            asynchronous: true
            visible: root.app === "settings"
            sourceComponent: SettingsPage {
                open: root.app === "settings"
                still: root.app === "settings" && appAx.atRest && appAx.progress === 1
                hudOn: root.hudOn
                onHudToggled: root.hudOn = !root.hudOn
                keyboardHeight: keyboard.height * root.keyboardShown
            }
            onLoaded: {
                item.openSection(root.settingsSection, false)
                root.openWhenReady("settings")
            }
        }
        // «Галерея» (GalleryPage) — создаётся при первом открытии и дальше прячется, как «Настройки»
        Loader {
            id: galleryLoader
            anchors.fill: parent
            asynchronous: true
            active: root.galleryUsed
            visible: root.app === "gallery"
            sourceComponent: GalleryPage { open: root.app === "gallery" }
            onLoaded: root.openWhenReady("gallery")
        }
        // «Камера» на экране — экран сам по таймеру не гаснет (просьба владельца 6 декабря 2026; кнопка гасит)
        Binding { target: naomiPower; property: "keepAwake"; value: root.app === "camera" || root.floatingApp === "camera" || (root.splitTopApp !== "" && (root.splitTopApp === "camera" || root.splitBottomApp === "camera")) }
        // «Камера» (CameraPage, docs/CAMERA.md) — так же; датчик включён, только пока она на экране и экран горит
        Loader {
            id: cameraLoader
            anchors.fill: parent
            asynchronous: true
            active: root.cameraUsed
            visible: root.app === "camera"
            sourceComponent: CameraPage {
                open: root.app === "camera" && naomiPower.displayOn
                onOpenGallery: root.openApp("gallery")
            }
            onLoaded: root.openWhenReady("camera")
        }
        Loader {
            id: sandboxLoader
            anchors.fill: parent
            active: root.app.startsWith("sandbox:") && root.sandboxConfigOnly
            visible: root.app.startsWith("sandbox:") && root.sandboxConfigOnly
            sourceComponent: SandboxAppPage {
                pkg: root.app.startsWith("sandbox:") ? root.app.substring(8) : ""
                keyboardHeight: keyboard.height * root.keyboardShown
                onBackRequested: root.closeApp(false)
            }
            onLoaded: root.openWhenReady(root.app)
        }
        // страница экрана проекта или заставка программы-процесса — только пока у той нет картинки (запускается)
        Loader {
            id: appLoader
            anchors.fill: parent
            active: root.app !== "" && root.app !== "settings" && root.app !== "gallery" && root.app !== "camera" && (!root.app.startsWith("sandbox:") || !root.sandboxConfigOnly) && !root.drawn(root.app)
            asynchronous: true
            sourceComponent: root.app.startsWith("screen:") ? projectPage : appSplash
            onLoaded: root.openWhenReady(root.app)
        }
        // окно программы-процесса поверх её заставки; касания и клавиатура — ему. Размер — по буферу
        // программы в её пикселях, на экран — уменьшено в плотность раз: изображение 1:1, а координаты
        // внутри элемента и есть координаты окна программы. Касания Qt отдаёт программе как есть, не
        // пересчитывая (мышь — пересчитывая); при размере в точках палец попадал в 2,75 раза ближе к углу.
        ShellSurfaceItem {
            id: appSurface
            visible: root.appWindow !== null && !root.sandboxConfigOnly && surface !== null && surface.hasContent
            shellSurface: root.appWindow ? root.appWindow.xdgSurface : null
            // экран погашен — новые кадры программы не берём: оболочке нечего перерисовывать (Main.qml, WaylandOutput)
            bufferLocked: !naomiPower.displayOn
            // xdg-интеграция Qt ставит окно «на весь экран» в угол вывода (0, 0) — двигаем пустышку,
            // а место окна задаёт оболочка
            moveItem: Item {}
            y: root.appTop(root.app)
            width: surface ? surface.destinationSize.width : 0
            height: surface ? surface.destinationSize.height : 0
            scale: root.app.startsWith("sandbox:")
                   ? (surface && surface.destinationSize.width > 0
                      ? Math.min(root.width / surface.destinationSize.width,
                                 (root.height - root.appTop(root.app)) / Math.max(1, surface.destinationSize.height))
                      : 1)
                   : 1 / naomiDensity
            transformOrigin: Item.TopLeft
            // Compensate QtWayland double-scaling (outputScale=1 / dpr=2.75) on GLSurfaceView wl_subsurface children
            onChildrenChanged: {
                if (!root.app.startsWith("sandbox:")) return
                for (let i = 0; i < children.length; ++i) {
                    const ch = children[i]
                    if (ch && ch.surface !== undefined && ch !== appSurface) {
                        ch.scale = naomiDensity
                        ch.transformOrigin = Item.TopLeft
                        if (ch.surface && ch.surface.subsurfacePosition) {
                            ch.x = ch.surface.subsurfacePosition.x
                            ch.y = ch.surface.subsurfacePosition.y
                        }
                    }
                }
            }
            onSurfaceDestroyed: if (shellSurface) root.removeWindow(root.app, shellSurface)
            onVisibleChanged: {
                if (visible) {
                    root.setAppActive(true)
                    if (root.app.startsWith("sandbox:") && surface)
                        console.log("naomi.sbx.surface:", root.app, "dest=", surface.destinationSize.width, "x", surface.destinationSize.height, "root=", root.width, "x", root.height, "scale=", scale, "density=", naomiDensity)
                }
            }
        }
    }
    // заставка, пока программа запускается и не нарисовала первый кадр (потом её нет — appLoader: в переходах окно
    // программы полупрозрачно, и надпись заставки проступала сквозь него)
    Component {
        id: appSplash
        Rectangle {
            color: Theme.canvas
            Spinner { anchors.centerIn: parent }   // крутилка по центру, без надписи (просьба пользователя)
        }
    }
    Component {
        id: projectPage
        ProjectPage {
            project: root.project
            first: root.app.startsWith("screen:") ? root.app.slice(7) : ""
            now: root.now
            onOpenApp: (name) => root.openApp(name)
        }
    }

    // клавиатура оболочки — для её собственных полей («Настройки»); у программ-процессов клавиатура своя, в их
    // окне (Naomi.Ui: KeyboardPanel, docs/KEYBOARD.md) — оболочка их окна под клавиатуру не сжимает
    readonly property bool keyboardUp: naomiKeyboard !== null && naomiKeyboard.visible && naomiPower.displayOn
    property real keyboardShown: keyboardUp ? 1 : 0
    Behavior on keyboardShown {
        NumberAnimation { duration: root.keyboardUp ? keyboard.openMs : keyboard.closeMs; easing.type: Theme.easing }
    }
    onKeyboardUpChanged: {
        if (naomiKeyboard)
            naomiKeyboard.setRect(0, keyboardUp ? height - keyboard.height : height, width, keyboardUp ? keyboard.height : 0)
        fitWindow()
    }
    Item {   // клавиатура оболочки — в тех же переходах, что и её страница (appLayer): ездит с ней одним окном
        anchors.fill: parent
        visible: root.app === "" ? root.keyboardUp : appLayer.visible
        opacity: root.app === "" ? 1 : appLayer.opacity
        scale: root.app === "" ? 1 : appLayer.scale
        transform: Translate {
            x: root.app === "" ? 0 : root.appDx
            y: root.app === "" ? 0 : root.appDy
        }
        Keyboard {
            id: keyboard
            width: parent.width
            height: implicitHeight
            y: parent.height - height * root.keyboardShown
            visible: root.keyboardShown > 0
            onHideRequested: Qt.inputMethod.hide()
        }
    }

    // Визуальная нижняя полоска (жесты перехватываются глобально в C++ GestureRouter поверх Wayland/QML)
    Item {
        id: navPillArea
        anchors.bottom: parent.bottom
        width: parent.width; height: 34
        z: 72
        visible: !root.keyboardUp && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked)
        Rectangle {
            id: navPillBar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 9 + (root.bottomDragging ? Math.min(10, Math.max(0, -root.bottomDragDy * 0.14)) : 0)
            width: root.bottomDragging || root.pillPreviewName !== "" ? 158 : 136
            height: 4; radius: 2
            color: root.recentsOpen || root.bottomHoldFired ? Theme.amber : Theme.text
            opacity: (Theme.look.hideNavPill && root.app !== "" && !root.recentsOpen && !root.bottomDragging && root.pillPreviewName === "")
                     ? 0.04
                     : (root.app === "" && !root.recentsOpen && !root.bottomDragging ? 0.35 : 0.85)
            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
        TapHandler {   // G07: долгое нажатие на нижнюю полосу открывает меню питания
            onLongPressed: {
                if (root.bottomDragging || root.pillPreviewName !== "") return
                root.haptic(35)
                powerMenu.open = true
            }
        }
    }
    // M09: Alt-Tab quick-switch preview pill when dragging horizontally on bottom gesture bar
    Rectangle {
        z: 73
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 62
        visible: root.pillPreviewName !== ""
        height: 28
        width: Math.min(220, pillPrevText.implicitWidth + 28)
        radius: 14
        color: Theme.surface
        border.width: 1
        border.color: Theme.amber
        Text {
            id: pillPrevText
            anchors.centerIn: parent
            text: {
                const id = root.pillPreviewName
                if (id === "settings") return Lang.t("НАСТРОЙКИ", "SETTINGS")
                if (id === "gallery") return Lang.t("ГАЛЕРЕЯ", "GALLERY")
                if (id === "camera") return Lang.t("КАМЕРА", "CAMERA")
                if (id === "web") return Lang.t("БРАУЗЕР", "BROWSER")
                if (id === "files") return Lang.t("ФАЙЛЫ", "FILES")
                if (id.startsWith("sandbox:")) return id.substring(8).split(".").pop().toUpperCase()
                return id.toUpperCase()
            }
            font.family: Theme.term
            font.pixelSize: 10
            font.letterSpacing: 1.1
            color: Theme.amber
            elide: Text.ElideRight
            width: Math.min(192, implicitWidth)
            horizontalAlignment: Text.AlignHCenter
        }
    }

    // Жест «назад» от обоих краёв (визуал поверх всех оверлеев; ввод идёт глобально из C++ GestureRouter)
    Item {
        id: backHud
        anchors.fill: parent
        z: 71
        visible: pull > 0.5 || showAnim.running
        property bool active: false
        property bool fromRight: false
        property real anchorY: root.height * 0.5
        property real pull: 0
        property real maxPull: 66
        property real commitPull: 30
        readonly property bool committed: pull >= commitPull

        Behavior on pull {
            id: pullBeh
            enabled: !backHud.active
            NumberAnimation { id: showAnim; duration: 190; easing.type: Easing.OutCubic }
        }

        function triggerBack() {
            if (root.keyboardUp) { Qt.inputMethod.hide(); return }
            if (powerMenu.open) { powerMenu.open = false; return }
            if (quickShade.open) { quickShade.open = false; quickShade.progress = 0; return }
            if (root.recentsOpen) { root.recentsOpen = false; recentsOverlay.progress = 0; return }
            if (appDrawer.open) { appDrawer.open = false; appDrawer.progress = 0; return }
            if (homeScreen.menuOpen) { homeScreen.menuOpen = false; return }
            if (root.floatingApp !== "") { root.floatingApp = ""; return }
            if (root.splitTopApp !== "") { root.splitTopApp = ""; root.splitBottomApp = ""; return }
            if (root.app !== "" && !root.appOwnsBack) {
                if (root.appPage && root.appPage.back && root.appPage.back())
                    return
                root.closeApp(false)
            }
        }

        Canvas {
            id: waveCanvas
            width: 56
            height: 220
            x: backHud.fromRight ? parent.width - width : 0
            y: Math.max(0, Math.min(parent.height - height, backHud.anchorY - height / 2))
            property real p: backHud.pull
            property real ay: backHud.anchorY - y
            property bool fr: backHud.fromRight
            property bool cm: backHud.committed
            property color amb: Theme.amber
            onPChanged: requestPaint()
            onAyChanged: requestPaint()
            onFrChanged: requestPaint()
            onCmChanged: requestPaint()
            onAmbChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                if (p < 1) return
                const w = Math.min(backHud.maxPull, p) * 0.64
                const h = 74 + Math.min(28, p * 0.35)
                const y0 = ay - h
                const y1 = ay + h
                const s = fr ? -1 : 1
                const ex = fr ? width : 0
                const ar = Math.round(amb.r * 255)
                const ag = Math.round(amb.g * 255)
                const ab = Math.round(amb.b * 255)

                ctx.save()
                ctx.beginPath()
                ctx.moveTo(ex, y0)
                ctx.bezierCurveTo(ex, y0 + h * 0.38, ex + s * w, ay - h * 0.34, ex + s * w, ay)
                ctx.bezierCurveTo(ex + s * w, ay + h * 0.34, ex, y1 - h * 0.38, ex, y1)
                ctx.closePath()
                ctx.fillStyle = cm ? "rgba(18, 16, 12, 0.94)" : "rgba(14, 14, 14, 0.90)"
                ctx.fill()
                ctx.lineWidth = 1.1
                ctx.strokeStyle = cm ? ("rgba(" + ar + "," + ag + "," + ab + ",0.92)") : Theme.lineStrong
                ctx.stroke()

                const alpha = Math.max(0, Math.min(1, (p - 6) / 18))
                if (alpha > 0.02) {
                    const cx = ex + s * (w * 0.48)
                    const sz = cm ? 6.5 : 5.5
                    ctx.beginPath()
                    ctx.moveTo(cx + s * sz * 0.55, ay - sz)
                    ctx.lineTo(cx - s * sz * 0.55, ay)
                    ctx.lineTo(cx + s * sz * 0.55, ay + sz)
                    ctx.strokeStyle = cm ? ("rgba(" + ar + "," + ag + "," + ab + "," + alpha + ")") : ("rgba(255,255,255," + (alpha * 0.92) + ")")
                    ctx.lineWidth = cm ? 2.4 : 2.0
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.stroke()
                }
                ctx.restore()
            }
        }
        // G10: Predictive back preview pill
        Rectangle {
            visible: backHud.committed
            x: backHud.fromRight ? parent.width - width - 58 : 58
            y: Math.max(Theme.statusBarHeight + 12, Math.min(parent.height - 60, backHud.anchorY - height / 2))
            height: 22
            width: predTxt.implicitWidth + 16
            radius: 11
            color: Theme.panel
            border.width: 1
            border.color: Theme.amber
            Text {
                id: predTxt
                anchors.centerIn: parent
                text: root.keyboardUp ? Lang.t("КЛАВ.", "KB")
                    : (powerMenu.open || quickShade.open || root.recentsOpen || appDrawer.open || homeScreen.menuOpen || root.floatingApp !== "" || root.splitTopApp !== "")
                      ? Lang.t("ЗАКРЫТЬ", "CLOSE")
                    : (root.appPage && root.appPage.backKind && root.appPage.backKind() !== "" && root.appPage.backKind() !== "app")
                      ? Lang.t("НАЗАД", "BACK")
                      : Lang.t("ДОМОЙ", "HOME")
                font.family: Theme.term
                font.pixelSize: 9
                font.letterSpacing: 1.0
                color: Theme.amber
            }
        }
    }

    // Левый/правый край «назад» теперь обрабатываются глобально в C++ GestureRouter (работает поверх Wayland/QML/оверлеев)

    // строка состояния в полосе выреза камеры (StatusBar.qml); у программ и экранов, которые сами рисуют под
    // вырезом, её нет. Под AOD: он ниже по файлу и закрывает её
    StatusBar {
        width: parent.width
        now: root.now
        camActive: root.app === "camera" || root.floatingApp === "camera" || root.splitTopApp === "camera" || root.splitBottomApp === "camera"
        // на своём главном (не проекта студии) вместо времени — дата и место: время там крупно, в панели погоды
        home: root.projectHome === null ? Math.max(0, Math.min(1, root.homeOpacity)) * (root.app === "" || !appAx.atRest || appAx.progress < 1 ? 1 : 0) : 0
        visible: !root.app.startsWith("screen:") && !root.underCutout.includes(root.app) && !root.appFull
    }

    DevHud {
        z: 50
        visible: root.hudOn
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 2 * Theme.margin
        y: Theme.statusBarHeight + 2
    }

    // Шторки быстрых настроек нет: убрана по решению владельца 2 декабря 2026 (прежний код — docs/archive/shade/).
    // Всё, что в ней было, есть в «Настройках».

    // кнопки громкости (ловит naomiPower до программ) → служба звука; громкость поверх всего. Экран погашен — без
    // плашки, громкость меняется, только если звук идёт (решает служба). На открытой «Камере» любая из двух кнопок —
    // затвор (docs/CAMERA.md): снимок по первому нажатию, удержание не снимает пачкой
    Connections {
        target: naomiPower
        function onVolumeKey(direction, repeat) {
            if (root.app === "camera" && cameraLoader.item && cameraLoader.item.open) {
                if (!repeat)
                    cameraLoader.item.shoot()
                return
            }
            naomiPhone.audio.call(direction > 0 ? "VolumeUp" : "VolumeDown")
            volumeOsd.show()
        }
        function onVolumeKeyDark(direction) {
            naomiPhone.audio.call("VolumeKeyDark", [direction])
        }
    }
    // Плавающее окно (Floating Window) — перетаскиваемое окно поверх рабочего стола / приложения
    Rectangle {
        id: floatWin
        visible: root.floatingApp !== "" && !root.recentsOpen
        z: 36
        x: Math.max(8, Math.min(root.width - width - 8, root.floatX))
        y: Math.max(Theme.statusBarHeight + 6, Math.min(root.height - height - 40, root.floatY))
        width: root.floatW
        height: root.floatH
        radius: 20
        color: Theme.panel
        border.width: 1.5
        border.color: Theme.amberEdge

        MouseArea { anchors.fill: parent }   // block taps falling through to HomeScreen

        // Заголовок для перетаскивания + кнопки развернуть/закрыть
        Rectangle {
            id: floatHead
            width: parent.width
            height: 36
            radius: 20
            color: Theme.surface
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 14; color: Theme.surface }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            Text {
                x: 14
                width: parent.width - 90
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
                text: (root.floatingApp.startsWith("sandbox:") ? root.floatingApp.substring(8) : root.floatingApp).toUpperCase()
                font.family: Theme.term; font.pixelSize: 10; font.letterSpacing: 1
                color: Theme.amber
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    width: 22; height: 22; radius: 11; color: Theme.surfacePressed
                    DotIcon { anchors.centerIn: parent; name: "expand"; p: 1.0; color: Theme.text; accent: Theme.amber }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            const id = root.floatingApp
                            root.floatingApp = ""
                            root.openApp(id)
                        }
                    }
                }
                Rectangle {
                    width: 22; height: 22; radius: 11; color: Theme.badBg
                    DotIcon { anchors.centerIn: parent; name: "close"; p: 1.0; color: Theme.bad; accent: Theme.bad }
                    MouseArea { anchors.fill: parent; onClicked: root.floatingApp = "" }
                }
            }
            DragHandler {
                target: null
                property real ox: 0
                property real oy: 0
                onActiveChanged: {
                    if (active) { ox = floatWin.x; oy = floatWin.y; return }
                    // M05: snap floating window cleanly to nearest horizontal edge if released close
                    const maxRight = Math.max(8, root.width - root.floatW - 8)
                    if (root.floatX < 36) root.floatX = 8
                    else if (root.floatX > maxRight - 28) root.floatX = maxRight
                    if (root.floatY < Theme.statusBarHeight + 24) root.floatY = Theme.statusBarHeight + 6
                }
                onTranslationChanged: if (active) {
                    const maxX = Math.max(8, root.width - root.floatW - 8)
                    const maxY = Math.max(Theme.statusBarHeight + 6, root.height - root.floatH - 36)
                    root.floatX = Math.max(8, Math.min(maxX, ox + (centroid.scenePosition.x - centroid.scenePressPosition.x)))
                    root.floatY = Math.max(Theme.statusBarHeight + 6, Math.min(maxY, oy + (centroid.scenePosition.y - centroid.scenePressPosition.y)))
                }
            }
        }
        Loader {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: floatHead.bottom; anchors.bottom: parent.bottom
            anchors.margins: 4
            clip: true
            active: root.floatingApp === "settings" || root.floatingApp === "gallery" || root.floatingApp === "camera" || root.floatingApp.startsWith("sandbox:")
            sourceComponent: root.floatingApp === "settings" ? floatSettingsComp
                           : root.floatingApp === "gallery" ? floatGalleryComp
                           : root.floatingApp === "camera" ? floatCameraComp
                           : floatSbxComp
        }
        Component { id: floatSettingsComp; SettingsPage { open: root.floatingApp === "settings"; still: true; hudOn: root.hudOn; onHudToggled: root.hudOn = !root.hudOn } }
        Component { id: floatGalleryComp; GalleryPage { open: root.floatingApp === "gallery" } }
        Component { id: floatCameraComp; CameraPage { open: root.floatingApp === "camera" && naomiPower.displayOn; onOpenGallery: root.floatingApp = "gallery" } }
        Component { id: floatSbxComp; SandboxAppPage { pkg: root.floatingApp.startsWith("sandbox:") ? root.floatingApp.substring(8) : ""; onBackRequested: root.floatingApp = "" } }

        // Изменение размера за края и нижние углы рамки (без джиттера: считаем от scenePosition)
        readonly property real minFloatW: 220
        readonly property real minFloatH: 240
        readonly property real maxFloatW: Math.max(minFloatW, root.width - 16)
        readonly property real maxFloatH: Math.max(minFloatH, root.height - Theme.statusBarHeight - 46)

        // Левый край
        Item {
            x: -8; y: 40; width: 18; height: parent.height - 64; z: 5
            DragHandler {
                target: null
                yAxis.enabled: false
                property real sx0: 0; property real x0: 0; property real w0: 0
                onActiveChanged: if (active) { sx0 = centroid.scenePosition.x; x0 = floatWin.x; w0 = root.floatW }
                onTranslationChanged: if (active) {
                    const dx = centroid.scenePosition.x - sx0
                    const nw = Math.max(floatWin.minFloatW, Math.min(floatWin.maxFloatW, Math.min(x0 + w0 - 8, w0 - dx)))
                    root.floatX = Math.max(8, x0 + (w0 - nw))
                    root.floatW = nw
                }
            }
        }
        // Правый край
        Item {
            x: parent.width - 10; y: 40; width: 18; height: parent.height - 64; z: 5
            DragHandler {
                target: null
                yAxis.enabled: false
                property real sx0: 0; property real w0: 0
                onActiveChanged: if (active) { sx0 = centroid.scenePosition.x; w0 = root.floatW }
                onTranslationChanged: if (active) {
                    const dx = centroid.scenePosition.x - sx0
                    root.floatW = Math.max(floatWin.minFloatW, Math.min(floatWin.maxFloatW, w0 + dx))
                }
            }
        }
        // Нижний край
        Item {
            x: 24; y: parent.height - 10; width: parent.width - 48; height: 18; z: 5
            DragHandler {
                target: null
                xAxis.enabled: false
                property real sy0: 0; property real h0: 0
                onActiveChanged: if (active) { sy0 = centroid.scenePosition.y; h0 = root.floatH }
                onTranslationChanged: if (active) {
                    const dy = centroid.scenePosition.y - sy0
                    root.floatH = Math.max(floatWin.minFloatH, Math.min(floatWin.maxFloatH, h0 + dy))
                }
            }
        }
        // Левый нижний угол (диагональный ресайз + визуальная дуга)
        Item {
            id: floatResizeBL
            x: -6; y: parent.height - 28; width: 34; height: 34; z: 6
            Canvas {
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = blDrag.active ? Theme.amber : Theme.dim
                    ctx.lineWidth = 2.2
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.arc(20, 14, 10, Math.PI * 0.55, Math.PI * 0.95)
                    ctx.stroke()
                }
                Connections { target: blDrag; function onActiveChanged() { parent.requestPaint() } }
            }
            DragHandler {
                id: blDrag
                target: null
                property real sx0: 0; property real sy0: 0
                property real x0: 0; property real w0: 0; property real h0: 0
                onActiveChanged: if (active) {
                    sx0 = centroid.scenePosition.x; sy0 = centroid.scenePosition.y
                    x0 = floatWin.x; w0 = root.floatW; h0 = root.floatH
                }
                onTranslationChanged: if (active) {
                    const dx = centroid.scenePosition.x - sx0
                    const dy = centroid.scenePosition.y - sy0
                    const nw = Math.max(floatWin.minFloatW, Math.min(floatWin.maxFloatW, Math.min(x0 + w0 - 8, w0 - dx)))
                    root.floatX = Math.max(8, x0 + (w0 - nw))
                    root.floatW = nw
                    root.floatH = Math.max(floatWin.minFloatH, Math.min(floatWin.maxFloatH, h0 + dy))
                }
            }
        }
        // Правый нижний угол (диагональный ресайз + визуальная дуга)
        Item {
            id: floatResizeBR
            x: parent.width - 28; y: parent.height - 28; width: 34; height: 34; z: 6
            Canvas {
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = brDrag.active ? Theme.amber : Theme.dim
                    ctx.lineWidth = 2.2
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.arc(14, 14, 10, Math.PI * 0.05, Math.PI * 0.45)
                    ctx.stroke()
                }
                Connections { target: brDrag; function onActiveChanged() { parent.requestPaint() } }
            }
            DragHandler {
                id: brDrag
                target: null
                property real sx0: 0; property real sy0: 0
                property real w0: 0; property real h0: 0
                onActiveChanged: if (active) {
                    sx0 = centroid.scenePosition.x; sy0 = centroid.scenePosition.y
                    w0 = root.floatW; h0 = root.floatH
                }
                onTranslationChanged: if (active) {
                    const dx = centroid.scenePosition.x - sx0
                    const dy = centroid.scenePosition.y - sy0
                    root.floatW = Math.max(floatWin.minFloatW, Math.min(floatWin.maxFloatW, w0 + dx))
                    root.floatH = Math.max(floatWin.minFloatH, Math.min(floatWin.maxFloatH, h0 + dy))
                }
            }
        }
    }

    // Режим разделённого экрана (Split-Screen):
    // при выборе 2-го приложения верхнее окно свёрнуто в компактную полосу под статус-баром,
    // видна разделительная полоса; после выбора 2-го приложения делится 50/50 с плавной анимацией.
    Item {
        id: splitLayer
        visible: root.splitTopApp !== "" && !root.recentsOpen
        z: 35
        x: 0; y: Theme.statusBarHeight
        width: parent.width
        height: parent.height - Theme.statusBarHeight - 34
        MouseArea { anchors.fill: parent }   // block taps falling through to HomeScreen
        readonly property bool pickingSecond: root.splitBottomApp === ""
        property real topH: pickingSecond ? 62 : Math.max(140, Math.min(height - 160, height * root.splitRatio - 10))
        Behavior on topH {
            enabled: !splitDividerDrag.active
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }
        function appLabel(id) {
            if (id === "settings") return Lang.t("НАСТРОЙКИ", "SETTINGS")
            if (id === "gallery") return Lang.t("ГАЛЕРЕЯ", "GALLERY")
            if (id === "camera") return Lang.t("КАМЕРА", "CAMERA")
            if (id === "web") return Lang.t("БРАУЗЕР", "BROWSER")
            if (id === "files") return Lang.t("ФАЙЛЫ", "FILES")
            if (id.startsWith("sandbox:")) {
                const pkg = id.substring(8)
                const list = naomiSandbox.apps ?? []
                for (let i = 0; i < list.length; ++i)
                    if (list[i].pkg === pkg) return (list[i].name || pkg).toUpperCase()
                return pkg.toUpperCase()
            }
            return id.toUpperCase()
        }
        function appIcon(id) {
            if (id === "settings") return "settings"
            if (id === "gallery") return "gallery"
            if (id === "camera") return "camera"
            if (id === "web") return "web"
            if (id === "files") return "files"
            if (id.startsWith("sandbox:")) {
                const pkg = id.substring(8)
                const list = naomiSandbox.apps ?? []
                for (let i = 0; i < list.length; ++i)
                    if (list[i].pkg === pkg) return list[i].icon || "shield"
            }
            return "shield"
        }

        Rectangle {
            width: parent.width; height: splitLayer.topH
            color: Theme.canvas; clip: true
            Row {
                anchors.left: parent.left; anchors.leftMargin: 18
                anchors.right: parent.right; anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                visible: splitLayer.pickingSecond
                DotIcon {
                    name: splitLayer.appIcon(root.splitTopApp)
                    p: 1.6; color: Theme.amber; accent: Theme.amber
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    width: parent.width - 110; elide: Text.ElideRight
                    text: splitLayer.appLabel(root.splitTopApp)
                    font.family: Theme.term; font.pixelSize: 12; font.letterSpacing: 1.2
                    color: Theme.text; anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: Lang.t("СВЕРХУ", "TOP")
                    font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 1.2
                    color: Theme.amber; anchors.verticalCenter: parent.verticalCenter
                }
            }
            Loader {
                anchors.fill: parent
                visible: !splitLayer.pickingSecond
                active: !splitLayer.pickingSecond && (root.splitTopApp === "settings" || root.splitTopApp === "gallery" || root.splitTopApp === "camera" || root.splitTopApp.startsWith("sandbox:"))
                sourceComponent: root.splitTopApp === "settings" ? splitTopSet
                               : root.splitTopApp === "gallery" ? splitTopGal
                               : root.splitTopApp === "camera" ? splitTopCam
                               : splitTopSbx
            }
            Component { id: splitTopSet; SettingsPage { open: !splitLayer.pickingSecond && root.splitTopApp === "settings"; still: true; hudOn: root.hudOn; onHudToggled: root.hudOn = !root.hudOn } }
            Component { id: splitTopGal; GalleryPage { open: !splitLayer.pickingSecond && root.splitTopApp === "gallery" } }
            Component { id: splitTopCam; CameraPage { open: !splitLayer.pickingSecond && root.splitTopApp === "camera" && naomiPower.displayOn; onOpenGallery: root.splitTopApp = "gallery" } }
            Component { id: splitTopSbx; SandboxAppPage { pkg: root.splitTopApp.startsWith("sandbox:") ? root.splitTopApp.substring(8) : ""; onBackRequested: { root.splitTopApp = ""; root.splitBottomApp = "" } } }
        }

        Rectangle {
            y: splitLayer.topH
            width: parent.width; height: 22
            color: Theme.surface
            Rectangle { anchors.centerIn: parent; width: 58; height: 4; radius: 2; color: Theme.amber }
            DotIcon {
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                name: "close"; p: 1.2; color: Theme.muted; accent: Theme.bad
                MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: { root.splitTopApp = ""; root.splitBottomApp = "" } }
            }
            Item {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: 44
                anchors.verticalCenter: parent.verticalCenter
                height: 36
                DragHandler {
                    id: splitDividerDrag
                    target: null
                    enabled: !splitLayer.pickingSecond
                    xAxis.enabled: false
                    property real r0: 0.5
                    onActiveChanged: {
                        if (active) { r0 = root.splitRatio; return }
                        // Прилипание разделителя к 30/70, 50/50, 70/30 (Android 14/15 snap)
                        const snaps = [0.30, 0.50, 0.70]
                        let best = root.splitRatio
                        for (let i = 0; i < snaps.length; ++i)
                            if (Math.abs(root.splitRatio - snaps[i]) < 0.08) best = snaps[i]
                        if (best !== root.splitRatio) {
                            root.splitRatio = best
                            root.haptic(30)
                        }
                    }
                    onTranslationChanged: if (active) root.splitRatio = Math.max(0.25, Math.min(0.75, r0 + (centroid.scenePosition.y - centroid.scenePressPosition.y) / Math.max(1, splitLayer.height)))
                }
            }
        }

        Rectangle {
            y: splitLayer.topH + 22
            width: parent.width
            height: Math.max(0, parent.height - splitLayer.topH - 22)
            color: Theme.panel; clip: true
            Column {
                anchors.fill: parent
                anchors.margins: 20
                anchors.topMargin: 28
                visible: splitLayer.pickingSecond
                spacing: 18
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Lang.t("ВЫБЕРИТЕ 2-Е ПРИЛОЖЕНИЕ", "PICK 2ND APP")
                        font.family: Theme.term; font.pixelSize: 11; font.letterSpacing: 1.4; color: Theme.amber
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Lang.t("откроется под разделительной полосой", "opens below the divider bar")
                        font.family: Theme.soft; font.pixelSize: 12; color: Theme.dim
                    }
                }
                Grid {
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 3; columnSpacing: 14; rowSpacing: 16
                    Repeater {
                        model: {
                            const out = []
                            const base = [
                                { id: "settings", label: Lang.t("НАСТР.", "SET."), icon: "settings" },
                                { id: "gallery", label: Lang.t("ГАЛЕРЕЯ", "GALLERY"), icon: "gallery" },
                                { id: "camera", label: Lang.t("КАМЕРА", "CAMERA"), icon: "camera" }
                            ]
                            for (let i = 0; i < base.length; ++i)
                                if (base[i].id !== root.splitTopApp) out.push(base[i])
                            const sbxs = naomiSandbox.apps ?? []
                            for (let j = 0; j < sbxs.length; ++j) {
                                const sid = "sandbox:" + sbxs[j].pkg
                                if (sid === root.splitTopApp) continue
                                out.push({ id: sid, label: (sbxs[j].name || sbxs[j].pkg).toUpperCase(), icon: sbxs[j].icon || "shield" })
                            }
                            return out
                        }
                        delegate: Item {
                            required property var modelData
                            width: 100; height: 96
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 62; height: 62; radius: 31
                                color: pickMa.pressed ? Theme.amberBg : Theme.surface
                                border.width: 1
                                border.color: pickMa.pressed ? Theme.amber : Theme.lineStrong
                                DotIcon {
                                    anchors.centerIn: parent
                                    name: modelData.icon; p: 2.0
                                    color: pickMa.pressed ? Theme.amber : Theme.text
                                    accent: Theme.amber
                                }
                            }
                            Text {
                                anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter
                                text: modelData.label
                                font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 0.8
                                color: Theme.muted
                            }
                            MouseArea {
                                id: pickMa; anchors.fill: parent
                                onClicked: {
                                    root.haptic(30)
                                    root.splitBottomApp = modelData.id
                                    root.splitRatio = 0.5
                                    // M06: persist last used split-screen app pair
                                    Theme.look.lastSplitTop = root.splitTopApp
                                    Theme.look.lastSplitBottom = modelData.id
                                }
                            }
                        }
                    }
                }
            }
            Loader {
                anchors.fill: parent
                visible: !splitLayer.pickingSecond && root.splitTopApp !== ""
                active: !splitLayer.pickingSecond && root.splitTopApp !== "" && (root.splitBottomApp === "settings" || root.splitBottomApp === "gallery" || root.splitBottomApp === "camera" || root.splitBottomApp.startsWith("sandbox:"))
                sourceComponent: root.splitBottomApp === "settings" ? splitBotSet
                               : root.splitBottomApp === "gallery" ? splitBotGal
                               : root.splitBottomApp === "camera" ? splitBotCam
                               : splitBotSbx
            }
            Component { id: splitBotSet; SettingsPage { open: !splitLayer.pickingSecond && root.splitTopApp !== "" && root.splitBottomApp === "settings"; still: true; hudOn: root.hudOn; onHudToggled: root.hudOn = !root.hudOn } }
            Component { id: splitBotGal; GalleryPage { open: !splitLayer.pickingSecond && root.splitTopApp !== "" && root.splitBottomApp === "gallery" } }
            Component { id: splitBotCam; CameraPage { open: !splitLayer.pickingSecond && root.splitTopApp !== "" && root.splitBottomApp === "camera" && naomiPower.displayOn; onOpenGallery: root.splitBottomApp = "gallery" } }
            Component { id: splitBotSbx; SandboxAppPage { pkg: root.splitBottomApp.startsWith("sandbox:") ? root.splitBottomApp.substring(8) : ""; onBackRequested: root.splitBottomApp = "" } }
        }
    }

    // Меню всех приложений (App Drawer)
    AppDrawer {
        id: appDrawer
        z: 53
        onLaunchApp: (id) => root.openApp(id)
        onOpenSandboxConfig: (pkg) => {
            root.sandboxConfigOnly = true
            root.app = "sandbox:" + pkg
            if (root.appReady(root.app)) root.startOpen()
        }
        onDismissed: {
            appDrawer.open = false
            appDrawer.pulling = false
            appDrawer.progress = 0
        }
    }

    // Менеджер открытых приложений (Recents)
    RecentsOverlay {
        id: recentsOverlay
        z: 54
        open: root.recentsOpen
        items: (root.recentsOpen || recentsOverlay.pulling || recentsOverlay.progress > 0.01) ? root.buildRecentsModel() : []
        onDismissed: {
            root.recentsOpen = false
            recentsOverlay.pulling = false
            recentsOverlay.progress = 0
        }
        onZoneEntered: () => root.haptic(30)
        onPickApp: (id) => root.openApp(id)
        onSplitApp: (id) => {
            if (id === "web" || id === "files") { root.recentsOpen = false; root.openApp(id); return }
            root.recentsOpen = false
            root.floatingApp = ""
            root.goHome(true)
            root.splitTopApp = id
            root.splitBottomApp = ""
        }
        onFloatApp: (id) => {
            if (id === "web" || id === "files") { root.recentsOpen = false; root.openApp(id); return }
            root.recentsOpen = false
            root.splitTopApp = ""
            root.splitBottomApp = ""
            root.goHome(true)
            root.floatingApp = id
        }
        onCloseAppItem: (id, isSandbox, pkg) => {
            root.recentApps = root.recentApps.filter(x => x !== id)
            if (isSandbox && pkg) {
                naomiSandbox.stop(pkg)
                root.removeWindow("sandbox:" + pkg)
            }
            if (root.app === id) root.goHome()
            if (root.splitTopApp === id) { root.splitTopApp = ""; root.splitBottomApp = "" }
            if (root.splitBottomApp === id) root.splitBottomApp = ""
            if (root.floatingApp === id) root.floatingApp = ""
        }
        onCloseAll: () => {
            const sbxs = naomiSandbox.apps ?? []
            for (let i = 0; i < sbxs.length; ++i)
                if (sbxs[i].status && sbxs[i].status.state === "running") {
                    naomiSandbox.stop(sbxs[i].pkg)
                    root.removeWindow("sandbox:" + sbxs[i].pkg)
                }
            root.recentApps = []
            root.splitTopApp = ""
            root.splitBottomApp = ""
            root.floatingApp = ""
            root.recentsOpen = false
            root.goHome()
        }
    }

    VolumeOsd {
        id: volumeOsd
        z: 55
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.statusBarHeight + 46
    }

    QuickShade {
        id: quickShade
        z: 58
        now: root.now
        activeAppsCount: root.recentApps.length
        onOpenSettings: (section) => root.openApp("settings", section)
        onRequestScreenshot: () => {
            shotDelayTimer.restart()
        }
        onRequestPowerMenu: () => powerMenu.open = true
        onStopAllSandboxes: () => {
            const list = naomiSandbox.apps ?? []
            for (let i = 0; i < list.length; ++i)
                if (list[i].status && list[i].status.state === "running")
                    naomiSandbox.stop(list[i].pkg)
        }
    }

    Timer {
        id: shotDelayTimer
        interval: 260
        onTriggered: {
            root.haptic(35)
            root.takeScreenshot()
        }
    }

    PowerMenu {
        id: powerMenu
        z: 59
        onDismissed: powerMenu.open = false
        onTakeShot: () => shotDelayTimer.restart()
        onStopAllSandboxes: () => {
            const list = naomiSandbox.apps ?? []
            for (let i = 0; i < list.length; ++i)
                if (list[i].status && list[i].status.state === "running")
                    naomiSandbox.stop(list[i].pkg)
        }
    }

    // Тап по верхней полосе (StatusBar) — открывает QuickShade (с учётом опции Theme.look.splitShade).
    // Сам свайп вниз от верхнего края обрабатывается глобально в C++ GestureRouter.
    Item {
        x: 0; y: 0
        width: parent.width
        height: Theme.statusBarHeight
        z: 59
        visible: !quickShade.open && !powerMenu.open && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked) && !root.appFull && !root.app.startsWith("screen:") && root.shadeAllowed
        TapHandler {
            onTapped: (eventPoint) => {
                root.haptic(25)
                quickShade.mode = Theme.look.splitShade
                                  ? (eventPoint.position.x < width * 0.5 ? "notif" : "qs")
                                  : "unified"
                quickShade.open = true
                quickShade.progress = 1
            }
        }
    }

    // Привязки и обработчики глобального C++ GestureRouter (работают поверх Wayland, QML и всех оверлеев)
    Binding { target: naomiGestures; property: "backEnabled"; value: root.canGoBack && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked) }
    Binding { target: naomiGestures; property: "topShadeEnabled"; value: root.shadeAllowed && !quickShade.open && !powerMenu.open && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked) && !root.app.startsWith("screen:") }
    Binding { target: naomiGestures; property: "bottomEnabled"; value: !root.keyboardUp && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked) }
    Binding { target: naomiGestures; property: "recentsEnabled"; value: Theme.look.recentsEnabled }
    Binding { target: naomiGestures; property: "threeFingerShotEnabled"; value: Theme.look.threeFingerShot && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked) }
    Binding { target: naomiGestures; property: "twoFingerShadeEnabled"; value: root.shadeAllowed && !quickShade.open && !powerMenu.open && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked) }
    Binding { target: naomiGestures; property: "appFull"; value: root.appFull }
    Binding { target: naomiGestures; property: "recentsOpen"; value: root.recentsOpen }
    Binding { target: naomiGestures; property: "statusBarHeight"; value: Theme.statusBarHeight }

    Connections {
        target: naomiGestures
        function onBackBegin(fromRight, y) {
            backHud.active = true
            backHud.fromRight = fromRight
            backHud.anchorY = Math.max(Theme.statusBarHeight + 80, Math.min(root.height - 110, y))
            backHud.pull = 0
        }
        function onBackMove(pull, y) {
            backHud.anchorY = Math.max(Theme.statusBarHeight + 80, Math.min(root.height - 110, y))
            backHud.pull = Math.min(backHud.maxPull, pull * 0.9)
        }
        function onBackEnd(pull, vx) {
            const go = vx > 550 || (vx > -500 && pull >= backHud.commitPull)
            backHud.active = false
            backHud.pull = 0
            if (go) {
                root.haptic(20)
                backHud.triggerBack()
            }
        }
        function onTopShadeBegin(startX) {
            quickShade.dragging = true
            quickShade.mode = Theme.look.splitShade
                              ? (startX < root.width * 0.5 ? "notif" : "qs")
                              : "unified"
            quickShade.progress = 0
        }
        function onTopShadeMove(dy, vy) {
            quickShade.progress = Math.max(0, Math.min(1, dy / 220))
        }
        function onTopShadeEnd(dy, vy) {
            quickShade.dragging = false
            const wantOpen = vy > 350 || quickShade.progress > 0.28
            quickShade.open = wantOpen
            quickShade.progress = wantOpen ? 1 : 0
        }
        function onBottomUpBegin() {
            root.bottomDragging = true
            root.bottomHoldFired = false
            root.bottomDragDy = 0
            root.swipeHomeX = 0
            root.swipeHomeY = 0
            root.swipeHomeProgress = 0
        }
        function onBottomUpMove(dx, dy, vy) {
            root.bottomDragDy = dy
            if (root.recentsOpen) {
                recentsOverlay.pulling = true
                recentsOverlay.progress = Math.max(0, Math.min(1, 1 + dy / 170))
                return
            }
            if (root.bottomHoldFired)
                return
            if (root.app !== "") {
                root.swipeHomeX = dx
                root.swipeHomeY = dy
                root.swipeHomeProgress = Math.max(0, Math.min(1, -dy / 220))
            }
        }
        function onBottomHoldRecents() {
            if (!Theme.look.recentsEnabled || !naomiPower.displayOn || root.bottomHoldFired)
                return
            root.bottomHoldFired = true
            root.haptic(35)
            recentsOverlay.pulling = false
            root.recentsOpen = true
            recentsOverlay.progress = 1
            root.goHome(true)
        }
        function onBottomUpEnd(dy, vy, heldRecents) {
            root.bottomDragging = false
            root.bottomDragDy = 0
            recentsOverlay.pulling = false
            if (heldRecents || root.bottomHoldFired) {
                root.bottomHoldFired = false
                recentsOverlay.progress = 1
                return
            }
            if (powerMenu.open) {
                if (dy < -32 || vy < -300) powerMenu.open = false
                return
            }
            if (quickShade.open) {
                if (dy < -32 || vy < -300) { quickShade.open = false; quickShade.progress = 0 }
                return
            }
            if (root.recentsOpen) {
                if (dy < -32 || vy < -300) {
                    root.recentsOpen = false
                    recentsOverlay.progress = 0
                    root.haptic(30)
                    root.goHome()
                } else {
                    recentsOverlay.progress = 1
                }
                return
            }
            if (appDrawer.open) {
                if (dy < -32 || vy < -300) {
                    appDrawer.open = false
                    appDrawer.progress = 0
                    root.goHome()
                }
                return
            }
            if (dy < -36 || vy < -350) {
                root.swipeHomeX = 0
                root.swipeHomeY = 0
                root.swipeHomeProgress = 0
                root.goHome()
            } else {
                root.swipeHomeX = 0
                root.swipeHomeY = 0
                root.swipeHomeProgress = 0
            }
        }
        function onBottomSwipeXMove(dx) {
            if (!Theme.look.recentsEnabled || root.recentsOpen || appDrawer.open || quickShade.open || powerMenu.open || root.splitTopApp !== "" || root.floatingApp !== "") {
                root.pillPreviewName = ""
                return
            }
            if (Math.abs(dx) >= 24 && root.recentApps.length >= 2) {
                const cur = root.recentApps.indexOf(root.app)
                const idx = dx < 0
                    ? (cur < 0 ? 0 : (cur + 1) % root.recentApps.length)
                    : (cur < 0 ? 0 : (cur - 1 + root.recentApps.length) % root.recentApps.length)
                root.pillPreviewName = root.recentApps[idx]
            } else {
                root.pillPreviewName = ""
            }
        }
        function onBottomSwipeXEnd(dx) {
            const target = root.pillPreviewName
            root.pillPreviewName = ""
            if (Math.abs(dx) < 38 || root.recentApps.length < 2 || target === "" || target === root.app)
                return
            root.haptic(25)
            root.openApp(target)
        }
        function onThreeFingerShot() {
            root.haptic(40)
            root.takeScreenshot()
        }
        function onTwoFingerShade() {
            root.haptic(25)
            quickShade.mode = Theme.look.splitShade ? "qs" : "unified"
            quickShade.open = true
            quickShade.progress = 1
        }
    }

    AodScreen {
        id: aod
        z: 60
        anchors.fill: parent
        visible: root.aodAmount > 0
        amount: root.aodAmount
        screen: root.projectAod
        // на экране главный, ничего поверх: AOD — на месте; иначе — через чёрный, под ним — на главный
        homeUnder: root.app === "" && appAx.atRest && !quickShade.open && !root.recentsOpen && !powerMenu.open && root.splitTopApp === "" && root.floatingApp === "" && !(Theme.look.lockScreen && root.locked)
        deep: naomiPower.deep
        now: root.now
        onCovered: root.goHome()
    }

    // Гашение и включение экрана без AOD (naomiPower.blackout): «Затухание» в чёрный и «Проявление» из него
    Rectangle {
        z: 70
        anchors.fill: parent
        color: Theme.canvas
        opacity: naomiPower.blackout
        visible: opacity > 0
    }

    // Вспышка при скриншоте тремя пальцами
    Rectangle {
        z: 72
        anchors.fill: parent
        color: Theme.text
        opacity: root.shotFlash
        visible: opacity > 0
        NumberAnimation {
            id: shotFlashAnim
            target: root
            property: "shotFlash"
            from: 0.85
            to: 0
            duration: 240
            easing.type: Easing.OutCubic
        }
    }

    // 2-/3-пальцевые жесты перехватываются глобально в C++ GestureRouter (работает поверх Wayland/QML)

    // G08: Bottom-corner swipe-up quick launch (left=Camera, right=Settings) on home screen
    Item {
        x: 0; y: parent.height - 40; width: 44; height: 40; z: 52
        visible: root.app === "" && !root.recentsOpen && !quickShade.open && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked)
        DragHandler {
            target: null; xAxis.enabled: false
            property real y0: 0; property bool fired: false
            onActiveChanged: if (active) { y0 = centroid.scenePosition.y; fired = false }
            onTranslationChanged: if (active && !fired && (y0 - centroid.scenePosition.y) > 36) {
                fired = true; root.haptic(25); root.openApp("camera")
            }
        }
    }
    Item {
        x: parent.width - 44; y: parent.height - 40; width: 44; height: 40; z: 52
        visible: root.app === "" && !root.recentsOpen && !quickShade.open && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked)
        DragHandler {
            target: null; xAxis.enabled: false
            property real y0: 0; property bool fired: false
            onActiveChanged: if (active) { y0 = centroid.scenePosition.y; fired = false }
            onTranslationChanged: if (active && !fired && (y0 - centroid.scenePosition.y) > 36) {
                fired = true; root.haptic(25); root.openApp("settings")
            }
        }
    }
    // V10: Screenshot saved toast pill w/ tap-to-open Gallery
    Rectangle {
        z: 76
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.statusBarHeight + 12
        visible: root.shotToast
        height: 34
        width: shotToastRow.implicitWidth + 24
        radius: 17
        color: Theme.panel
        border.width: 1
        border.color: Theme.amber
        Row {
            id: shotToastRow
            anchors.centerIn: parent
            spacing: 10
            Text {
                text: Lang.t("СКРИНШОТ СОХРАНЁН", "SCREENSHOT SAVED")
                font.family: Theme.term; font.pixelSize: 10; font.letterSpacing: 1
                color: Theme.amber
            }
            Text {
                text: Lang.t("ОТКРЫТЬ", "OPEN")
                font.family: Theme.term; font.pixelSize: 10; font.letterSpacing: 1
                color: Theme.text
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.shotToast = false
                shotToastTimer.stop()
                root.openApp("gallery")
            }
        }
    }

    // M08: Taskbar quick-dock strip inside apps
    Rectangle {
        z: 55
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 64
        visible: Theme.look.taskbarInApps && root.app !== "" && !root.keyboardUp && root.pillPreviewName === "" && !quickShade.open && !root.recentsOpen && !powerMenu.open && naomiPower.displayOn && root.aodAmount === 0 && !(Theme.look.lockScreen && root.locked)
        height: 30
        width: Math.max(0, Math.min(parent.width - 28, taskRow.implicitWidth + 16))
        radius: 15
        color: Theme.surface
        border.width: 1
        border.color: Theme.line
        Row {
            id: taskRow
            anchors.centerIn: parent
            spacing: 8
            Repeater {
                model: {
                    const out = ["home"]
                    const rec = root.recentApps || []
                    for (let i = 0; i < rec.length && out.length < 4; ++i)
                        if (rec[i] && rec[i] !== root.app && out.indexOf(rec[i]) < 0)
                            out.push(rec[i])
                    if (out.indexOf("settings") < 0 && root.app !== "settings") out.push("settings")
                    return out.slice(0, 4)
                }
                delegate: Text {
                    required property string modelData
                    text: modelData === "home" ? Lang.t("ДОМОЙ", "HOME")
                        : modelData === "settings" ? Lang.t("НАСТР.", "SET")
                        : modelData === "gallery" ? Lang.t("ГАЛ.", "GAL")
                        : modelData === "camera" ? "CAM"
                        : modelData.replace(/^sandbox:/, "").slice(0, 6).toUpperCase()
                    font.family: Theme.term; font.pixelSize: 9; font.letterSpacing: 0.7
                    color: modelData === "home" ? Theme.amber : Theme.text
                    padding: 4
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.haptic(20)
                            if (modelData === "home") root.goHome()
                            else root.openApp(modelData)
                        }
                    }
                }
            }
        }
    }

    // S10: Optional swipe-to-unlock privacy LockScreen overlay
    Rectangle {
        id: lockOverlay
        z: 65
        anchors.fill: parent
        visible: Theme.look.lockScreen && root.locked && naomiPower.displayOn && root.aodAmount < 0.5
        color: Theme.canvas
        opacity: Math.max(0.15, 1 - lockDrag.pull / 260)
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40 - lockDrag.pull * 0.25
            spacing: 10
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.now, "HH:mm")
                font.family: Theme.clock
                font.pixelSize: 72
                font.weight: Font.Light
                color: Theme.text
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Lang.t("СВАЙП ВВЕРХ — РАЗБЛОКИРОВАТЬ", "SWIPE UP TO UNLOCK")
                font.family: Theme.term
                font.pixelSize: 10
                font.letterSpacing: 1.4
                color: Theme.amber
            }
        }
        DragHandler {
            id: lockDrag
            target: null
            xAxis.enabled: false
            property real y0: 0
            property real pull: 0
            onActiveChanged: {
                if (active) { y0 = centroid.scenePosition.y; pull = 0; return }
                if (pull > 90) {
                    root.haptic(30)
                    root.locked = false
                }
                pull = 0
            }
            onTranslationChanged: {
                if (!active) return
                pull = Math.max(0, y0 - centroid.scenePosition.y)
            }
        }
    }

    // замер плавности «строго» (tools/phone bench, frame_meter.h): невидимая точка вертится — кадр каждый период панели
    Rectangle {
        visible: naomiDisplay.spin
        width: 1; height: 1; opacity: 0.02
        RotationAnimation on rotation { running: naomiDisplay.spin; loops: Animation.Infinite; from: 0; to: 360; duration: 1000 }
    }
}