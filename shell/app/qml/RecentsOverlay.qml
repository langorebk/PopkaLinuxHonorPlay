// Менеджер открытых приложений (Recents) в едином стиле Nothing / Naomi:
// карусель карточек, свайп вверх закрывает приложение, кнопки «Сплит» и «Окно» (Split-Screen / Floating Window).
import QtQuick
import Naomi.Ui

Item {
    id: recents
    anchors.fill: parent
    property bool open: false
    property var items: []          // [{ id, title, icon, isSandbox, pkg, active }]
    signal pickApp(string id)
    signal closeAppItem(string id, bool isSandbox, string pkg)
    signal splitApp(string id)
    signal floatApp(string id)
    signal closeAll()
    signal dismissed()

    visible: open || fadeAnim.running
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { id: fadeAnim; duration: 180; easing.type: Easing.OutCubic } }

    // Затемнённый фон
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.94
        MouseArea {
            anchors.fill: parent
            onClicked: recents.dismissed()
        }
    }

    // Заголовок
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.statusBarHeight + 18
        spacing: 4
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
                  ? Lang.t("свайп вверх — закрыть · ", "swipe up to close · ") + recents.items.length
                  : Lang.t("пусто", "empty")
            font.family: Theme.soft
            font.pixelSize: 13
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

    // Горизонтальная карусель карточек
    ListView {
        id: carousel
        visible: recents.items.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 410
        orientation: ListView.Horizontal
        spacing: 18
        leftMargin: Math.max(24, (width - 230) / 2)
        rightMargin: Math.max(24, (width - 230) / 2)
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.DragAndOvershootBounds
        model: recents.items

        delegate: Item {
            id: cardWrap
            required property var modelData
            required property int index
            width: 230
            height: 390
            property real dragY: 0
            property bool closing: false

            y: dragY
            opacity: closing ? 0 : Math.max(0.25, 1 - Math.abs(dragY) / 240)
            scale: cardTap.pressed ? 0.96 : 1.0
            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Behavior on y {
                enabled: !cardDrag.active
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
            Behavior on opacity { NumberAnimation { duration: 160 } }

            Rectangle {
                anchors.fill: parent
                radius: 22
                color: "#111111"
                border.width: 1
                border.color: cardWrap.modelData.active ? Theme.amber : "#2e2e2e"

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

                // Превью области
                Rectangle {
                    x: 14; y: 54
                    width: parent.width - 28
                    height: 266
                    radius: 14
                    color: "#080808"
                    border.width: 1
                    border.color: "#1f1f1f"
                    Column {
                        anchors.centerIn: parent
                        spacing: 12
                        DotIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: cardWrap.modelData.icon || "shield"
                            p: 3.4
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
                        onClicked: recents.pickApp(cardWrap.modelData.id)
                    }
                }

                // Нижние кнопки: Сплит-экран и Плавающее окно
                Row {
                    x: 14
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 14
                    width: parent.width - 28
                    spacing: 8

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: splitMa.pressed ? "#26231b" : "#1a1a1a"
                        border.width: 1
                        border.color: splitMa.pressed ? Theme.amber : "#2d2d2d"
                        Text {
                            anchors.centerIn: parent
                            text: Lang.t("СПЛИТ", "SPLIT")
                            font.family: Theme.term
                            font.pixelSize: 10
                            font.letterSpacing: 1
                            color: Theme.text
                        }
                        MouseArea {
                            id: splitMa
                            anchors.fill: parent
                            onClicked: recents.splitApp(cardWrap.modelData.id)
                        }
                    }

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 38
                        radius: 12
                        color: floatMa.pressed ? "#26231b" : "#1a1a1a"
                        border.width: 1
                        border.color: floatMa.pressed ? Theme.amber : "#2d2d2d"
                        Text {
                            anchors.centerIn: parent
                            text: Lang.t("ОКНО", "FLOAT")
                            font.family: Theme.term
                            font.pixelSize: 10
                            font.letterSpacing: 1
                            color: Theme.amber
                        }
                        MouseArea {
                            id: floatMa
                            anchors.fill: parent
                            onClicked: recents.floatApp(cardWrap.modelData.id)
                        }
                    }
                }
            }

            DragHandler {
                id: cardDrag
                target: null
                xAxis.enabled: false
                property real ty0: 0
                property real vy: 0
                onActiveChanged: {
                    if (active) { ty0 = centroid.scenePosition.y; vy = 0; return }
                    if (cardWrap.dragY < -90 || vy < -550) {
                        cardWrap.closing = true
                        cardWrap.dragY = -280
                        recents.closeAppItem(cardWrap.modelData.id, !!cardWrap.modelData.isSandbox, cardWrap.modelData.pkg || "")
                    } else {
                        cardWrap.dragY = 0
                    }
                }
                onTranslationChanged: {
                    if (!active) return
                    vy = centroid.velocity.y
                    cardWrap.dragY = Math.min(20, centroid.scenePosition.y - ty0)
                }
            }
        }
    }

    // Нижняя кнопка «Закрыть всё»
    Rectangle {
        visible: recents.items.length > 0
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
