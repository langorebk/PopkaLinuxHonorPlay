// Главный экран — ряд из четырёх круглых кнопок программ внизу (макет №5 «Ряд кругов», выбор владельца 7 декабря
// 2026; до того — список строк по образцу приложения Tesla). Сверху — часы и погода (WeatherPanel; 7 декабря 2026, выбор владельца из макетов). Касание кнопки открывает программу; когда палец отпущен, кнопка тускнеет
// вместе с началом перехода (TapFlash; просьба владельца 2 декабря 2026), при нажатии — ничего.
// Проект студии NaomiPhone загружен (screen — его главный экран, ShellView) — вместо списка его слои (Naomi.Screens):
// строка программы проекта открывает программу телефона с тем же именем (apps[row].id: chat, notes, settings),
// слой со ссылкой — экран проекта (openScreen → ShellView: ProjectPage).
// Обои проекта на главном рисует ShellView под ним (стоят на месте, пока над главным открывается программа) — тогда
// glass прозрачный.
import QtQuick
import Naomi.Ui
import Naomi.Screens

Item {
    id: root
    signal open(string app)
    signal openScreen(string id)        // ссылка слоя проекта на его экран
    signal openSandboxConfig(string pkg) // долгое нажатие на иконку Android-песочницы
    signal sleepRequested()              // двойной тап по пустому месту главного экрана (G06)
    signal drawerDragBegin()
    signal drawerDragMove(real dy)
    signal drawerDragEnd(real dy, real vy)
    signal drawerOpenRequested()
    signal shadeDragBegin(real startX)
    signal shadeDragMove(real dy)
    signal shadeDragEnd(real dy, real vy)
    property var screen: null            // главный экран проекта студии (null — свой список)
    property var projectApps: []         // программы проекта: [{id, title, sub, icon, to}]
    property date now: new Date()
    property color glass: Theme.canvas   // фон (прозрачный — под ним обои проекта)
    property real shiftX: 0              // сдвиг слоёв против выгорания (AOD — это главный, притушенный: AodScreen)
    property real shiftY: 0
    property real backdrop: 1            // панель «Background» (вторая ступень AOD — без неё)
    property bool menuOpen: false
    property string menuPkg: ""
    property string menuTitle: ""
    property real menuX: 0
    property real menuY: 0

    readonly property int cols: 4
    readonly property int page0Cap: 4          // первый экран: до 4 Android-иконок в ряд над доком
    readonly property int pageOverflowCap: 16  // следующие экраны: сетка 4 × 4
    readonly property real btnD: 70
    readonly property real rowH: btnD + 12 + 14   // круг и подпись
    readonly property real rowGap: 22

    readonly property var baseApps: [
        { app: "web",      title: Lang.t("Браузер", "Browser"),    sub: "",            icon: "language" },
        { app: "files",    title: Lang.t("Файлы", "Files"),        sub: "",            icon: "files" },
        { app: "gallery",  title: Lang.t("Галерея", "Gallery"),    sub: "",            icon: "photo_library" },
        { app: "settings", title: Lang.t("Настройки", "Settings"), sub: "",            icon: "settings" }
    ]
    readonly property var sandboxApps: {
        const list = []
        const sbxs = naomiSandbox.apps ?? []
        for (let i = 0; i < sbxs.length; ++i) {
            const s = sbxs[i]
            const active = s.status && s.status.state === "running"
            list.push({
                app: "sandbox:" + s.pkg,
                pkg: s.pkg,
                isSandbox: true,
                active: active,
                title: s.name || s.pkg,
                sub: "",
                icon: s.icon || "shield"
            })
        }
        return list
    }
    readonly property var pages: {
        const out = [{ kind: "home", pageNum: 0, items: sandboxApps.slice(0, page0Cap) }]
        let offset = page0Cap
        let p = 1
        while (offset < sandboxApps.length) {
            out.push({ kind: "grid", pageNum: p, items: sandboxApps.slice(offset, offset + pageOverflowCap) })
            offset += pageOverflowCap
            p += 1
        }
        return out
    }
    property int savedPage: 0
    readonly property int pageCount: pages.length

    component AppCircle: Item {
        id: btn
        property var itemData
        property real diameter: root.btnD
        signal activated(string app)
        signal contextRequested(var target, var data)

        width: diameter
        height: root.rowH
        opacity: 1 - 0.45 * flash.level
        TapFlash { id: flash }
        Rectangle {
            width: btn.diameter; height: btn.diameter; radius: btn.diameter / 2
            color: Theme.surface
            opacity: 0.78 + 0.22 * flash.level
            border.width: btn.itemData.isSandbox ? 1.5 : 1
            border.color: btn.itemData.isSandbox ? (btn.itemData.active ? Theme.good : Theme.amber) : Theme.line
            DotIcon {
                anchors.centerIn: parent
                name: btn.itemData.isSandbox ? (btn.itemData.icon || "shield") : btn.itemData.app
                p: 2.4
                color: btn.itemData.active ? Theme.good : Theme.text
                accent: btn.itemData.active ? Theme.good : Theme.amber
            }
            Rectangle {
                visible: !!btn.itemData.isSandbox
                width: 10; height: 10; radius: 5
                anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 3
                color: btn.itemData.active ? Theme.good : Theme.amber
                border.width: 1.5; border.color: Theme.canvas
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: btn.diameter + 16
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            y: btn.diameter + 12
            text: (btn.itemData.title || "").toUpperCase()
            font.family: Theme.term; font.pixelSize: 10; font.letterSpacing: 1
            color: Theme.muted
        }
        TapHandler {
            gesturePolicy: TapHandler.DragThreshold
            onTapped: {
                if (root.menuOpen) {
                    root.menuOpen = false
                    return
                }
                flash.go()
                btn.activated(btn.itemData.app)
            }
            onLongPressed: {
                if (root.menuOpen) return
                if (btn.itemData.isSandbox) {
                    flash.go()
                    btn.contextRequested(btn, btn.itemData)
                }
            }
        }
    }

    function openContextMenu(target, data) {
        const p = target.mapToItem(root, target.width / 2, 0)
        root.menuPkg = data.pkg
        root.menuTitle = data.title || data.pkg
        root.menuX = Math.max(Theme.margin, Math.min(root.width - Theme.margin - 196, p.x - 98))
        root.menuY = Math.max(Theme.statusBarHeight + 16, Math.min(root.height - 150, p.y - 140))
        root.menuOpen = true
    }

    Rectangle { anchors.fill: parent; color: root.glass }

    ScreenView {
        visible: root.screen !== null
        scr: root.screen
        apps: root.projectApps
        device: ({ w: root.width, h: root.height, radius: 0, cutout: null })
        bezel: "transparent"
        glass: "transparent"
        shiftX: root.shiftX; shiftY: root.shiftY
        backdrop: root.backdrop
        now: root.now
        live: true
        onOpen: (to, row) => {
            const a = row >= 0 ? root.projectApps[row] : null
            if (a && a.id) root.open(a.id)
            else if (row < 0 && to) root.openScreen(to)
        }
    }

    // Многостраничная карусель над доком: стр. 0 — часы/погода + первый ряд песочниц, стр. 1+ — сетка 4 × 4
    ListView {
        id: pager
        visible: root.screen === null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: pageDots.top
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: 0
        boundsBehavior: Flickable.StopAtBounds
        interactive: !root.menuOpen && root.pageCount > 1
        clip: true
        cacheBuffer: width
        model: root.pages
        onMovementEnded: root.savedPage = currentIndex
        onModelChanged: {
            if (count > 0)
                currentIndex = Math.max(0, Math.min(root.savedPage, count - 1))
        }
        transform: Translate { x: root.shiftX; y: root.shiftY }

        delegate: Item {
            id: pageItem
            required property var modelData
            required property int index
            width: pager.width
            height: pager.height
            readonly property var items: modelData.items || []
            readonly property bool isHomePage: modelData.kind === "home"
            readonly property real gap: (width - 2 * Theme.margin - root.cols * root.btnD) / (root.cols - 1)
            readonly property int rows: Math.max(1, Math.ceil(items.length / root.cols))
            readonly property real gridH: rows * root.rowH + (rows - 1) * root.rowGap

            TapHandler {   // G06: двойной тап по пустому месту главного экрана усыпляет экран / AOD
                id: sleepMa
                enabled: !root.menuOpen && naomiPower.displayOn
                property real lastTapMs: 0
                onTapped: {
                    const t = Date.now()
                    if (lastTapMs > 0 && t - lastTapMs < 400) {
                        lastTapMs = 0
                        root.sleepRequested()
                    } else {
                        lastTapMs = t
                    }
                }
            }

            // стр. 0: время, погода и шесть часов вперёд — под полосой камеры (с учётом чёлки Honor Play)
            WeatherPanel {
                visible: pageItem.isHomePage
                now: root.now
            }

            // стр. 1+: заголовок ниже строки состояния / чёлки Honor Play
            Text {
                visible: !pageItem.isHomePage
                x: Theme.margin
                y: Theme.statusBarHeight + 18
                text: Lang.t("ПРИЛОЖЕНИЯ", "APPS") + (root.pageCount > 2 ? " · " + pageItem.modelData.pageNum : "")
                font.family: Theme.term
                font.pixelSize: 11
                font.letterSpacing: 1.4
                color: Theme.muted
            }

            Item {
                visible: pageItem.items.length > 0
                anchors.left: parent.left
                anchors.right: parent.right
                y: pageItem.isHomePage
                   ? pageItem.height - pageItem.gridH - 12
                   : Theme.statusBarHeight + 48
                height: pageItem.gridH
                Repeater {
                    model: pageItem.items
                    AppCircle {
                        required property var modelData
                        required property int index
                        itemData: modelData
                        x: Theme.margin + (index % root.cols) * (root.btnD + pageItem.gap)
                        y: pageItem.isHomePage
                           ? pageItem.gridH - root.rowH - Math.floor(index / root.cols) * (root.rowH + root.rowGap)
                           : Math.floor(index / root.cols) * (root.rowH + root.rowGap)
                        onActivated: (app) => { sleepMa.lastTapMs = 0; root.open(app) }
                        onContextRequested: (target, data) => root.openContextMenu(target, data)
                    }
                }
            }
        }
    }

    // Вертикальный жест на главном экране: вверх -> App Drawer, вниз -> QuickShade (не мешает горизонтальному pager)
    DragHandler {
        id: homeVertDrag
        enabled: !root.menuOpen && root.screen === null
        target: null
        xAxis.enabled: false
        dragThreshold: 14
        property real tx0: 0
        property real ty0: 0
        property real dy: 0
        property real vy: 0
        property string mode: ""   // "" | "drawer" | "shade"
        onActiveChanged: {
            if (active) {
                tx0 = centroid.scenePressPosition.x
                ty0 = centroid.scenePressPosition.y
                dy = 0; vy = 0; mode = ""
                return
            }
            if (mode === "drawer")
                root.drawerDragEnd(-dy, vy)
            else if (mode === "shade")
                root.shadeDragEnd(dy, vy)
            mode = ""
        }
        onTranslationChanged: {
            if (!active) return
            dy = centroid.scenePosition.y - ty0
            vy = centroid.velocity.y
            if (mode === "") {
                if (dy < -12 && Theme.look.appDrawerEnabled) {
                    mode = "drawer"
                    root.drawerDragBegin()
                } else if (dy > 12) {
                    mode = "shade"
                    root.shadeDragBegin(tx0)
                }
            }
            if (mode === "drawer")
                root.drawerDragMove(Math.max(0, -dy))
            else if (mode === "shade")
                root.shadeDragMove(Math.max(0, dy))
        }
    }

    // Индикатор страниц + тонкая стрелка-подсказка открытия App Drawer над доком
    Item {
        id: pageDots
        visible: root.screen === null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: dock.top
        height: root.pageCount > 1 ? 38 : 26
        transform: Translate { x: root.shiftX; y: root.shiftY }
        DotIcon {
            visible: Theme.look.appDrawerEnabled
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 2
            name: "arrow_upward"
            p: 1.0
            color: Theme.dim
            accent: Theme.dim
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                onClicked: root.drawerOpenRequested()
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            visible: root.pageCount > 1
            spacing: 7
            Repeater {
                model: root.pageCount
                Rectangle {
                    required property int index
                    readonly property bool active: pager.currentIndex === index
                    width: active ? 16 : 5
                    height: 5
                    radius: 2.5
                    color: active ? Theme.amber : Theme.dim
                    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        onClicked: {
                            root.savedPage = index
                            pager.currentIndex = index
                        }
                    }
                }
            }
        }
    }

    // Закреплённый нижний док из четырёх базовых кнопок программ (значки точками DotIcon)
    Item {
        id: dock
        visible: root.screen === null
        readonly property real gap: (width - 2 * Theme.margin - root.cols * root.btnD) / (root.cols - 1)
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom; anchors.bottomMargin: 36
        height: root.rowH
        transform: Translate { x: root.shiftX; y: root.shiftY }
        Repeater {
            model: root.baseApps
            AppCircle {
                required property var modelData
                required property int index
                itemData: modelData
                x: Theme.margin + index * (root.btnD + dock.gap)
                y: 0
                onActivated: (app) => root.open(app)
                onContextRequested: (target, data) => root.openContextMenu(target, data)
            }
        }
    }

    // Контекстное меню по зажатию иконки приложения (единый стиль Nothing / Naomi)
    Item {
        id: ctxLayer
        anchors.fill: parent
        visible: root.menuOpen
        z: 50

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.55)
            MouseArea {
                anchors.fill: parent
                onClicked: root.menuOpen = false
            }
        }

        Rectangle {
            id: ctxCard
            x: root.menuX
            y: root.menuY
            width: 196
            height: ctxCol.implicitHeight + 16
            radius: Theme.radiusMd
            color: Theme.panel
            border.width: 1
            border.color: Theme.line
            scale: root.menuOpen ? 1.0 : 0.90
            opacity: root.menuOpen ? 1.0 : 0.0
            transformOrigin: Item.Bottom
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

            // Блокируем прохождение тапов сквозь карточку в фон
            MouseArea { anchors.fill: parent }

            Column {
                id: ctxCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 4

                Text {
                    width: parent.width
                    leftPadding: 10
                    rightPadding: 10
                    topPadding: 2
                    bottomPadding: 4
                    elide: Text.ElideRight
                    text: root.menuTitle.toUpperCase()
                    font.family: Theme.term
                    font.pixelSize: 10
                    font.letterSpacing: 1
                    color: Theme.muted
                }

                Rectangle {
                    width: parent.width
                    height: 39
                    radius: Theme.radiusSm
                    color: settingsMa.pressed ? Theme.surfacePressed : Theme.surface
                    border.width: 1
                    border.color: settingsMa.pressed ? Theme.amberEdge : Theme.line
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        spacing: 10
                        DotIcon { anchors.verticalCenter: parent.verticalCenter; name: "tune"; p: 1.5; color: Theme.text; accent: Theme.amber }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Lang.t("НАСТРОЙКИ", "SETTINGS")
                            font.family: Theme.term
                            font.pixelSize: 11
                            font.letterSpacing: 1
                            color: Theme.text
                        }
                    }
                    MouseArea {
                        id: settingsMa
                        anchors.fill: parent
                        onClicked: {
                            const pkg = root.menuPkg
                            root.menuOpen = false
                            root.openSandboxConfig(pkg)
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 39
                    radius: Theme.radiusSm
                    color: deleteMa.pressed ? Theme.badBg : Theme.surface
                    border.width: 1
                    border.color: deleteMa.pressed ? Theme.bad : Theme.badEdge
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        spacing: 10
                        DotIcon { anchors.verticalCenter: parent.verticalCenter; name: "delete"; p: 1.5; color: Theme.bad; accent: Theme.bad }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Lang.t("УДАЛИТЬ", "REMOVE")
                            font.family: Theme.term
                            font.pixelSize: 11
                            font.letterSpacing: 1
                            color: Theme.bad
                        }
                    }
                    MouseArea {
                        id: deleteMa
                        anchors.fill: parent
                        onClicked: {
                            const pkg = root.menuPkg
                            root.menuOpen = false
                            naomiSandbox.removeApp(pkg)
                        }
                    }
                }
            }
        }
    }
}