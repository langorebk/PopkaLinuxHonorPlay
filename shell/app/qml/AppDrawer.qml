// Меню всех приложений Android (App Drawer) в едином стиле Nothing / Naomi (токены Theme + DotIcon).
// Открывается свайпом вверх с рабочего стола; закрывается свайпом вниз вверху списка или жестом «назад» от края.
import QtQuick
import Naomi.Ui

Item {
    id: drawer
    anchors.fill: parent
    property bool open: false
    property bool pulling: false
    property real progress: open ? 1 : 0
    property string query: ""

    signal launchApp(string id)
    signal openSandboxConfig(string pkg)
    signal dismissed()

    onOpenChanged: {
        if (!pulling)
            progress = open ? 1 : 0
        if (!open) {
            query = ""
            searchInput.focus = false
            Qt.inputMethod.hide()
        }
    }

    Behavior on progress {
        enabled: !drawer.pulling && !handleCloseDrag.active
        NumberAnimation { duration: drawer.open ? Theme.openMs : Theme.closeMs; easing.type: Theme.easing }
    }

    visible: progress > 0.005 || open || pulling

    readonly property var allApps: {
        const list = [
            { app: "web",      title: Lang.t("Браузер", "Browser"),     icon: "web",      isSandbox: false, active: false },
            { app: "files",    title: Lang.t("Файлы", "Files"),         icon: "files",    isSandbox: false, active: false },
            { app: "gallery",  title: Lang.t("Галерея", "Gallery"),     icon: "gallery",  isSandbox: false, active: false },
            { app: "settings", title: Lang.t("Настройки", "Settings"),  icon: "settings", isSandbox: false, active: false },
            { app: "camera",   title: Lang.t("Камера", "Camera"),       icon: "camera",   isSandbox: false, active: false }
        ]
        const sbxs = (typeof naomiSandbox !== "undefined" && naomiSandbox && naomiSandbox.apps) ? naomiSandbox.apps : []
        for (let i = 0; i < sbxs.length; ++i) {
            const s = sbxs[i]
            if (!s || !s.pkg) continue
            list.push({
                app: "sandbox:" + s.pkg,
                pkg: s.pkg,
                isSandbox: true,
                active: !!(s.status && s.status.state === "running"),
                title: s.name || s.pkg,
                icon: s.icon || "shield"
            })
        }
        const q = drawer.query.trim().toLowerCase()
        if (!q) return list
        return list.filter(a => (a.title || "").toLowerCase().indexOf(q) >= 0 || (a.pkg || "").toLowerCase().indexOf(q) >= 0)
    }

    // Фон
    Rectangle {
        anchors.fill: parent
        color: Theme.canvas
        opacity: 0.96 * drawer.progress
        MouseArea { anchors.fill: parent; enabled: drawer.progress > 0.05 }
    }

    // Содержимое шторки
    Item {
        id: sheet
        anchors.fill: parent
        opacity: drawer.progress
        transform: Translate { y: (1 - drawer.progress) * sheet.height * 0.25 }

        // Верхняя зона захвата для закрытия свайпом вниз (не крадёт скролл вверх у списка)
        Item {
            id: handleArea
            x: 0
            y: Theme.statusBarHeight
            width: parent.width
            height: 24

            Rectangle {
                anchors.centerIn: parent
                width: 44; height: 4; radius: 2
                color: Theme.lineStrong
            }
            DragHandler {
                id: handleCloseDrag
                target: null
                enabled: drawer.open
                xAxis.enabled: false
                dragThreshold: 10
                property real ty0: 0
                property real dy: 0
                property real vy: 0
                onActiveChanged: {
                    if (active) {
                        ty0 = centroid.scenePressPosition.y
                        dy = 0; vy = 0
                        return
                    }
                    if (dy > 75 || vy > 350) {
                        drawer.open = false
                        drawer.progress = 0
                        drawer.dismissed()
                    } else {
                        drawer.progress = 1
                    }
                    dy = 0
                }
                onTranslationChanged: {
                    if (!active) return
                    dy = Math.max(0, centroid.scenePosition.y - ty0)
                    vy = centroid.velocity.y
                    drawer.progress = Math.max(0, Math.min(1, 1 - dy / 260))
                }
            }
        }

        // Поле поиска приложений
        Rectangle {
            id: searchBox
            x: Theme.pageMargin
            y: handleArea.y + handleArea.height + 6
            width: Math.max(0, parent.width - 2 * Theme.pageMargin)
            height: 44
            radius: Theme.radiusMd
            color: Theme.surface
            border.width: 1
            border.color: searchInput.activeFocus ? Theme.amberEdge : Theme.line

            DotIcon {
                id: searchIco
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                p: 1.4
                color: searchInput.activeFocus ? Theme.amber : Theme.muted
                accent: Theme.amber
            }

            TextInput {
                id: searchInput
                x: 42
                width: Math.max(0, parent.width - 80)
                height: parent.height
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                text: drawer.query
                onTextEdited: drawer.query = text
                font.family: Theme.soft
                font.variableAxes: Theme.softAxes
                font.pixelSize: 15
                color: Theme.text
                selectionColor: Theme.amberFill
                selectedTextColor: Theme.text

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: searchInput.text === ""
                    text: Lang.t("Поиск приложений", "Search apps")
                    font.family: Theme.soft
                    font.variableAxes: Theme.softAxes
                    font.pixelSize: 15
                    color: Theme.dim
                }
            }

            Item {
                visible: drawer.query !== ""
                anchors.right: parent.right
                anchors.rightMargin: 6
                width: 34; height: 34
                anchors.verticalCenter: parent.verticalCenter
                DotIcon {
                    anchors.centerIn: parent
                    name: "close"
                    p: 1.2
                    color: Theme.muted
                    accent: Theme.amber
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { drawer.query = ""; searchInput.text = "" }
                }
            }
        }

        // Заголовок / счётчик
        Text {
            id: sectionLbl
            x: Theme.pageMargin + 4
            y: searchBox.y + searchBox.height + 16
            text: Lang.t("ВСЕ ПРИЛОЖЕНИЯ", "ALL APPS") + " · " + drawer.allApps.length
            font.family: Theme.term
            font.pixelSize: 10
            font.letterSpacing: 1.4
            color: Theme.dim
        }

        // Сетка всех приложений 4 колонки
        GridView {
            id: appGrid
            x: Theme.pageMargin
            y: sectionLbl.y + sectionLbl.implicitHeight + 14
            width: Math.max(0, parent.width - 2 * Theme.pageMargin)
            height: Math.max(0, parent.height - y - 40)
            clip: true
            cellWidth: Math.max(1, Math.floor(width / 4))
            cellHeight: 108
            boundsBehavior: Flickable.StopAtBounds
            model: drawer.allApps

            delegate: Item {
                id: tile
                required property var modelData
                width: appGrid.cellWidth
                height: appGrid.cellHeight
                opacity: 1 - 0.45 * tileFlash.level
                TapFlash { id: tileFlash }

                Rectangle {
                    id: badge
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 4
                    width: 64; height: 64; radius: 32
                    color: Theme.surface
                    border.width: tile.modelData.isSandbox ? 1.5 : 1
                    border.color: tile.modelData.isSandbox
                                  ? (tile.modelData.active ? Theme.good : Theme.amberEdge)
                                  : Theme.line

                    DotIcon {
                        anchors.centerIn: parent
                        name: tile.modelData.icon || "shield"
                        p: 2.2
                        color: tile.modelData.active ? Theme.good : Theme.text
                        accent: tile.modelData.active ? Theme.good : Theme.amber
                    }

                    Rectangle {
                        visible: !!tile.modelData.isSandbox
                        width: 10; height: 10; radius: 5
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 2
                        color: tile.modelData.active ? Theme.good : Theme.amber
                        border.width: 1.5
                        border.color: Theme.canvas
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: badge.y + badge.height + 10
                    width: Math.max(0, tile.width - 8)
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: (tile.modelData.title || "").toUpperCase()
                    font.family: Theme.term
                    font.pixelSize: 10
                    font.letterSpacing: 0.6
                    color: Theme.muted
                }

                TapHandler {
                    gesturePolicy: TapHandler.DragThreshold
                    onTapped: {
                        tileFlash.go()
                        drawer.open = false
                        drawer.launchApp(tile.modelData.app)
                    }
                    onLongPressed: {
                        if (tile.modelData.isSandbox && tile.modelData.pkg) {
                            tileFlash.go()
                            drawer.open = false
                            drawer.openSandboxConfig(tile.modelData.pkg)
                        }
                    }
                }
            }
        }

        // Пустое состояние поиска
        Text {
            visible: drawer.allApps.length === 0
            anchors.centerIn: appGrid
            text: Lang.t("Ничего не найдено", "No matching apps")
            font.family: Theme.soft
            font.pixelSize: 15
            color: Theme.dim
        }

        // Закрытие свайпом вниз через естественный overshoot appGrid у самого верха (не мешает прокрутке списка)
        Connections {
            target: appGrid
            function onDragEnded() {
                if (drawer.open && appGrid.contentY < -72) {
                    drawer.open = false
                    drawer.progress = 0
                    drawer.dismissed()
                }
            }
        }
    }
}
