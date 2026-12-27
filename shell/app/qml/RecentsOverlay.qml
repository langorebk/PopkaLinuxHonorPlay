// Менеджер открытых приложений (Recents) в стиле Nothing / Naomi:
// • Интерактивно выезжает за пальцем при свайпе нижней полоски вверх (progress 0→1).
// • Карточки без кнопок «Сплит» / «Окно»:
//     - начинаешь тянуть карточку → сверху появляются две зоны:
//         слева вверху  → СПЛИТ (Split-Screen)
//         справа вверху → ОКНО (Floating Window)
//     - бросить вверх по центру → закрыть приложение.
import QtQuick
import Naomi.Ui

Item {
    id: recents
    anchors.fill: parent
    property bool open: false
    property bool pulling: false
    property real progress: open ? 1 : 0
    property var items: []          // [{ id, title, icon, isSandbox, pkg, active }]

    // Состояние перетаскивания карточки (зоны видны ТОЛЬКО во время перетаскивания)
    property bool draggingCard: false
    property string dropTarget: ""  // "" | "split" | "float"

    signal pickApp(string id)
    signal closeAppItem(string id, bool isSandbox, string pkg)
    signal splitApp(string id)
    signal floatApp(string id)
    signal closeAll()
    signal dismissed()
    signal zoneEntered(string kind)

    onOpenChanged: {
        if (!pulling)
            progress = open ? 1 : 0
        if (!open) {
            draggingCard = false
            dropTarget = ""
        }
    }
    onDropTargetChanged: {
        if (dropTarget !== "")
            zoneEntered(dropTarget)
    }

    Behavior on progress {
        enabled: !recents.pulling
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    visible: progress > 0.005 || open || pulling

    // Затемнённый фон — плавно за пальцем
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.94 * recents.progress
        MouseArea {
            anchors.fill: parent
            enabled: recents.open && !recents.draggingCard
            onClicked: recents.dismissed()
        }
    }

    // Две верхние зоны сброса: появляются ТОЛЬКО когда тянешь саму карточку
    Item {
        id: dropZones
        z: 10
        x: 16
        y: Theme.statusBarHeight + 10
        width: parent.width - 32
        height: 92
        opacity: recents.draggingCard ? 1 : 0
        scale: recents.draggingCard ? 1 : 0.92
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // Слева вверху — СПЛИТ
        Rectangle {
            id: splitZone
            readonly property bool hot: recents.dropTarget === "split"
            x: 0; y: 0
            width: (parent.width - 12) / 2
            height: parent.height
            radius: 20
            color: hot ? "#241e12" : "#121212"
            border.width: hot ? 1.5 : 1
            border.color: hot ? Theme.amber : "#343434"
            scale: hot ? 1.04 : 1.0
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            Column {
                anchors.centerIn: parent
                spacing: 8
                // Пиктограмма двух половин экрана
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 3
                    Rectangle {
                        width: 24; height: 10; radius: 3
                        color: "transparent"
                        border.width: 1.5
                        border.color: splitZone.hot ? Theme.amber : Theme.text
                    }
                    Rectangle {
                        width: 24; height: 10; radius: 3
                        color: splitZone.hot ? Theme.amber : "transparent"
                        border.width: 1.5
                        border.color: splitZone.hot ? Theme.amber : Theme.muted
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Lang.t("СПЛИТ", "SPLIT")
                    font.family: Theme.term
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    color: splitZone.hot ? Theme.amber : Theme.text
                }
            }
        }

        // Справа вверху — ОКНО (Floating Window)
        Rectangle {
            id: floatZone
            readonly property bool hot: recents.dropTarget === "float"
            x: (parent.width + 12) / 2; y: 0
            width: (parent.width - 12) / 2
            height: parent.height
            radius: 20
            color: hot ? "#241e12" : "#121212"
            border.width: hot ? 1.5 : 1
            border.color: hot ? Theme.amber : "#343434"
            scale: hot ? 1.04 : 1.0
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            Column {
                anchors.centerIn: parent
                spacing: 8
                // Пиктограмма плавающего окна
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 26; height: 23
                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: "transparent"
                        border.width: 1.2
                        border.color: floatZone.hot ? Theme.amberEdge : Theme.dim
                    }
                    Rectangle {
                        x: 6; y: 5
                        width: 16; height: 13; radius: 3
                        color: floatZone.hot ? Theme.amber : "#1c1c1c"
                        border.width: 1.5
                        border.color: floatZone.hot ? Theme.amber : Theme.text
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Lang.t("ОКНО", "FLOAT")
                    font.family: Theme.term
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                    color: floatZone.hot ? Theme.amber : Theme.text
                }
            }
        }
    }

    // Основное содержимое (выезжает снизу вверх плавно за пальцем)
    Item {
        id: contentLayer
        anchors.fill: parent
        opacity: recents.progress
        scale: 0.94 + 0.06 * recents.progress
        transform: Translate {
            y: (1 - recents.progress) * 56
        }

        // Заголовок (прячется, когда активны верхние зоны сброса)
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.statusBarHeight + 18
            spacing: 4
            opacity: recents.draggingCard ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Lang.t("ОТКРЫТЫЕ ПРИЛОЖЕНИЯ", "RECENT APPS")
                font.family: Theme.term
                font.pixelSize: 11
                font.letterSpacing: 1.5
                color: Theme.muted
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: recents.items.length > 0
                      ? Lang.t("вверх — закрыть · тяни к углам — сплит / окно", "up: close · drag top corners: split / float")
                      : Lang.t("пусто", "empty")
                font.family: Theme.soft
                font.pixelSize: 12
                color: Theme.dim
            }
        }

        // Пустое состояние
        Column {
            anchors.centerIn: parent
            visible: recents.items.length === 0
            spacing: 12
            DotIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "grid_view"
                p: 3.0
                color: Theme.dim
                accent: Theme.dim
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Lang.t("Нет открытых приложений", "No recent apps")
                font.family: Theme.soft
                font.pixelSize: 16
                color: Theme.muted
            }
        }

        // Горизонтальная карусель карточек (чистые рамки без кнопок «Сплит»/«Окно», плавное пролистывание)
        ListView {
            id: carousel
            visible: recents.items.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2
            height: 450
            orientation: ListView.Horizontal
            spacing: 14
            leftMargin: Math.max(20, (width - 236) / 2)
            rightMargin: Math.max(20, (width - 236) / 2)
            snapMode: ListView.SnapToItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: Math.max(20, (width - 236) / 2)
            preferredHighlightEnd: Math.max(20, (width + 236) / 2)
            highlightMoveDuration: 220
            boundsBehavior: Flickable.DragAndOvershootBounds
            flickDeceleration: 1800
            interactive: !recents.draggingCard
            model: recents.items

            delegate: Item {
                id: cardWrap
                required property var modelData
                required property int index
                width: 236
                height: 416
                property real dragX: 0
                property real dragY: 0
                property bool closing: false
                property bool isDragged: false
                readonly property real lift: Math.min(1, Math.max(0, -dragY / 260))

                z: isDragged ? 20 : 1
                transform: Translate { x: cardWrap.dragX; y: cardWrap.dragY }
                opacity: closing ? 0 : (isDragged && recents.dropTarget !== "" ? 0.88 : Math.max(0.32, 1 - Math.abs(dragY) / 340))
                scale: closing ? 0.82
                       : isDragged ? (1 - 0.16 * lift)
                       : (cardTap.pressed ? 0.96 : 1.0)

                Behavior on scale {
                    enabled: !cardWrap.isDragged
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }
                Behavior on dragX {
                    enabled: !cardWrap.isDragged
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }
                Behavior on dragY {
                    enabled: !cardWrap.isDragged
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }
                Behavior on opacity { NumberAnimation { duration: 160 } }

                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: "#111111"
                    border.width: cardWrap.isDragged ? 1.5 : 1
                    border.color: cardWrap.isDragged && recents.dropTarget !== ""
                                  ? Theme.amber
                                  : (cardWrap.modelData.active ? Theme.amber : "#2e2e2e")

                    // Шапка карточки
                    Row {
                        x: 16; y: 14
                        width: parent.width - 32
                        spacing: 10
                        DotIcon {
                            name: cardWrap.modelData.icon || "shield"
                            p: 1.6
                            color: cardWrap.modelData.active ? Theme.amber : Theme.text
                            accent: Theme.amber
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: parent.width - 56
                            elide: Text.ElideRight
                            text: cardWrap.modelData.title
                            font.family: Theme.soft
                            font.pixelSize: 16
                            font.weight: Font.Medium
                            color: Theme.text
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        DotIcon {
                            name: "delete"
                            p: 1.2
                            color: "#d96b6b"
                            accent: "#d96b6b"
                            anchors.verticalCenter: parent.verticalCenter
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -10
                                onClicked: recents.closeAppItem(cardWrap.modelData.id, !!cardWrap.modelData.isSandbox, cardWrap.modelData.pkg || "")
                            }
                        }
                    }

                    // Превью области (занимает всю рамку карточки)
                    Rectangle {
                        x: 14; y: 54
                        width: parent.width - 28
                        height: parent.height - 68
                        radius: 16
                        color: "#080808"
                        border.width: 1
                        border.color: "#1f1f1f"
                        Column {
                            anchors.centerIn: parent
                            spacing: 14
                            DotIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: cardWrap.modelData.icon || "shield"
                                p: 3.8
                                color: cardWrap.modelData.active ? Theme.amber : Theme.muted
                                accent: Theme.amber
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: cardWrap.modelData.isSandbox
                                      ? Lang.t("ИЗОЛИРОВАНО · DROP", "ISOLATED · DROP")
                                      : Lang.t("ОБОЛОЧКА", "SHELL")
                                font.family: Theme.term
                                font.pixelSize: 10
                                font.letterSpacing: 1
                                color: Theme.dim
                            }
                        }
                        MouseArea {
                            id: cardTap
                            anchors.fill: parent
                            enabled: !cardWrap.isDragged
                            onClicked: recents.pickApp(cardWrap.modelData.id)
                        }
                    }
                }

                // Жест перетаскивания рамки карточки:
                // xAxis выключен для DragHandler, чтобы горизонтальный скролл карусели не конфликтовал,
                // а как только тянешь вверх — считываем ОБЕ координаты (scenePosition.x и .y)!
                DragHandler {
                    id: cardDrag
                    target: null
                    xAxis.enabled: false
                    dragThreshold: 14
                    property real tx0: 0
                    property real ty0: 0
                    property real vy: 0

                    onActiveChanged: {
                        if (active) {
                            tx0 = centroid.scenePosition.x
                            ty0 = centroid.scenePosition.y
                            vy = 0
                            cardWrap.isDragged = true
                            return
                        }
                        const zone = recents.dropTarget
                        const dyFinal = cardWrap.dragY
                        const id = cardWrap.modelData.id
                        const isSbx = !!cardWrap.modelData.isSandbox
                        const pkg = cardWrap.modelData.pkg || ""
                        cardWrap.isDragged = false
                        recents.draggingCard = false
                        recents.dropTarget = ""

                        if (zone === "split") {
                            cardWrap.closing = true
                            recents.splitApp(id)
                        } else if (zone === "float") {
                            cardWrap.closing = true
                            recents.floatApp(id)
                        } else if (dyFinal < -105 || vy < -550) {
                            cardWrap.closing = true
                            cardWrap.dragY = -320
                            recents.closeAppItem(id, isSbx, pkg)
                        } else {
                            cardWrap.dragX = 0
                            cardWrap.dragY = 0
                        }
                    }

                    onTranslationChanged: {
                        if (!active) return
                        const sx = centroid.scenePosition.x
                        const sy = centroid.scenePosition.y
                        const dx = sx - tx0
                        const dy = sy - ty0
                        vy = centroid.velocity.y

                        // Верхние зоны появляются только когда действительно потянули рамку вверх
                        if (!recents.draggingCard && dy < -18 && Math.abs(dy) > Math.abs(dx) * 0.9)
                            recents.draggingCard = true

                        if (recents.draggingCard) {
                            cardWrap.dragX = dx
                            cardWrap.dragY = Math.min(28, dy)
                            const zoneLine = Theme.statusBarHeight + 135
                            if (sy < zoneLine && sx < recents.width * 0.38) {
                                recents.dropTarget = "split"
                            } else if (sy < zoneLine && sx > recents.width * 0.62) {
                                recents.dropTarget = "float"
                            } else {
                                recents.dropTarget = ""
                            }
                        }
                    }
                }
            }
        }

        // Индикатор страниц карусели открытых приложений
        Row {
            visible: recents.items.length > 1 && !recents.draggingCard
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 104
            spacing: 7
            Repeater {
                model: recents.items.length
                delegate: Rectangle {
                    required property int index
                    readonly property bool active: carousel.currentIndex === index
                    width: active ? 18 : 6
                    height: 6
                    radius: 3
                    color: active ? Theme.amber : "#3c3c3c"
                    Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 150 } }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        onClicked: carousel.currentIndex = index
                    }
                }
            }
        }

        // Нижняя подсказка при перетаскивании карточки / кнопка «Закрыть всё»
        Text {
            visible: recents.draggingCard && recents.items.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 56
            text: recents.dropTarget === "split"
                  ? Lang.t("Отпустите — открыть в Сплит-экране", "Release to open in Split-Screen")
                  : recents.dropTarget === "float"
                  ? Lang.t("Отпустите — открыть в Окне", "Release to open in Floating Window")
                  : Lang.t("Вверх по центру — закрыть приложение", "Release at center top to close")
            font.family: Theme.term
            font.pixelSize: 10
            font.letterSpacing: 1
            color: recents.dropTarget !== "" ? Theme.amber : Theme.muted
        }

        Rectangle {
            visible: recents.items.length > 0 && !recents.draggingCard
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 44
            width: 168
            height: 44
            radius: 22
            color: clearMa.pressed ? "#2b1616" : "#141414"
            border.width: 1
            border.color: clearMa.pressed ? "#d96b6b" : "#2e2e2e"
            Text {
                anchors.centerIn: parent
                text: Lang.t("ЗАКРЫТЬ ВСЁ", "CLOSE ALL")
                font.family: Theme.term
                font.pixelSize: 11
                font.letterSpacing: 1.2
                color: "#d96b6b"
            }
            MouseArea {
                id: clearMa
                anchors.fill: parent
                onClicked: recents.closeAll()
            }
        }
    }
}
