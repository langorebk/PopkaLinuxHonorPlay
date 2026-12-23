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

    readonly property var baseApps: [
        { app: "camera",   title: Lang.t("Камера", "Camera"),      sub: "",            icon: "photo_camera" },
        { app: "gallery",  title: Lang.t("Галерея", "Gallery"),    sub: "",            icon: "photo_library" },
        { app: "web",      title: Lang.t("Браузер", "Browser"),    sub: "",            icon: "language" },
        { app: "settings", title: Lang.t("Настройки", "Settings"), sub: "",            icon: "settings" }
    ]
    readonly property var apps: {
        const list = baseApps.slice()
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

    // время, погода и шесть часов вперёд — под полосой камеры (дата и место — в самой полосе, StatusBar)
    WeatherPanel {
        visible: root.screen === null
        now: root.now
        transform: Translate { x: root.shiftX; y: root.shiftY }
    }

    // кнопки программ — ряд из четырёх кругов внизу: значок точками (DotIcon), подпись капсом шрифтом погоды под
    // кругом. Макет №5 «Ряд кругов» (shots/home-dock-variants; выбор владельца 7 декабря 2026). Поля слева и справа —
    // Theme.margin, как у погоды над ними; круги — без размытия под собой (тёмная заливка): размытие стоило бы кадров.
    Item {
        id: dock
        visible: root.screen === null
        // по четыре в ряд: первые четыре — нижний ряд, следующие — ряд над ним, слева направо
        readonly property real d: 70
        readonly property real gap: (width - 2 * Theme.margin - 4 * d) / 3
        readonly property real rowH: d + 12 + 14         // круг и подпись
        readonly property real rowGap: 22
        readonly property int rows: Math.ceil(root.apps.length / 4)
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom; anchors.bottomMargin: 36
        height: rows * rowH + (rows - 1) * rowGap
        transform: Translate { x: root.shiftX; y: root.shiftY }
        Repeater {
            model: root.apps
            Item {
                id: btn
                required property var modelData
                required property int index
                x: Theme.margin + (index % 4) * (dock.d + dock.gap)
                y: dock.height - dock.rowH - Math.floor(index / 4) * (dock.rowH + dock.rowGap)
                width: dock.d; height: dock.rowH
                opacity: 1 - 0.45 * flash.level
                TapFlash { id: flash }
                Rectangle {
                    width: dock.d; height: dock.d; radius: dock.d / 2
                    color: Qt.rgba(0.055, 0.055, 0.055, 0.62 + 0.25 * flash.level)
                    border.width: btn.modelData.isSandbox ? 1.5 : 1
                    border.color: btn.modelData.isSandbox ? (btn.modelData.active ? "#63b682" : Theme.amber) : "#2e2e2e"
                    DotIcon {
                        anchors.centerIn: parent
                        name: btn.modelData.isSandbox ? (btn.modelData.icon || "shield") : btn.modelData.app
                        p: 2.4
                        color: btn.modelData.active ? Theme.good : Theme.text
                        accent: btn.modelData.active ? Theme.good : Theme.amber
                    }
                    Rectangle {
                        visible: !!btn.modelData.isSandbox
                        width: 10; height: 10; radius: 5
                        anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: 3
                        color: btn.modelData.active ? "#63b682" : Theme.amber
                        border.width: 1.5; border.color: "#000000"
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: dock.d + 16
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    y: dock.d + 12
                    text: btn.modelData.title.toUpperCase()
                    font.family: Theme.term; font.pixelSize: 10; font.letterSpacing: 1
                    color: Theme.muted
                }
                TapHandler {
                    onTapped: {
                        if (root.menuOpen) {
                            root.menuOpen = false
                            return
                        }
                        flash.go()
                        root.open(btn.modelData.app)
                    }
                    onLongPressed: {
                        if (btn.modelData.isSandbox) {
                            flash.go()
                            const p = btn.mapToItem(root, btn.width / 2, 0)
                            root.menuPkg = btn.modelData.pkg
                            root.menuTitle = btn.modelData.title || btn.modelData.pkg
                            root.menuX = Math.max(Theme.margin, Math.min(root.width - Theme.margin - 196, p.x - 98))
                            root.menuY = Math.max(Theme.statusBarHeight + 16, p.y - 140)
                            root.menuOpen = true
                        }
                    }
                }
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
            radius: 16
            color: Theme.surface
            border.width: 1
            border.color: Theme.surfaceHigh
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
                    radius: 10
                    color: settingsMa.pressed ? "#222222" : "#151515"
                    border.width: 1
                    border.color: settingsMa.pressed ? Theme.amber : "#262626"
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
                    radius: 10
                    color: deleteMa.pressed ? "#2b1616" : "#171111"
                    border.width: 1
                    border.color: deleteMa.pressed ? "#d96b6b" : "#3a2222"
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        spacing: 10
                        DotIcon { anchors.verticalCenter: parent.verticalCenter; name: "delete"; p: 1.5; color: "#d96b6b"; accent: "#d96b6b" }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Lang.t("УДАЛИТЬ", "REMOVE")
                            font.family: Theme.term
                            font.pixelSize: 11
                            font.letterSpacing: 1
                            color: "#d96b6b"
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