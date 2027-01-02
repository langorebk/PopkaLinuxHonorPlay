// «Настройки» → Wi-Fi: включить, сети рядом, подключиться (пароль — своей клавиатурой), отключиться,
// забыть. Данные и действия — служба naomid (naomiPhone.wifi, docs/NAOMID.md). Пока страница на экране,
// она раз в 30 с просит службу искать сети: список живой, только пока его смотрят.
// Касание: подключённая — действия; сохранённая или открытая — подключиться; закрытая — пароль.
// Долгое нажатие на сохранённую — действия (забыть). Пароль и действия — в листе снизу, над клавиатурой,
// а не в строке списка: список пересобирается после каждого скана и унёс бы поле с набранным паролем.
import QtQuick
import Naomi.Ui

Item {
    id: root
    property bool active                // страница на экране
    property bool inUse                 // раздел открыт или открывается / закрывается (строки списка держатся)
    property real keyboardHeight: 0     // сколько снизу закрывает клавиатура, точки
    signal backRequested()

    readonly property var wifi: naomiPhone.wifi
    property string sheetSsid: ""
    property string sheetMode: ""       // "" — листа нет; password; actions
    readonly property var sheetNet: (wifi && wifi.networks ? wifi.networks.find(n => n.ssid === sheetSsid) : null) ?? ({})
    property string note: ""            // последняя неудача словом
    property string noteSsid: ""

    function back() {
        if (sheetMode === "")
            return false
        closeSheet()
        return true
    }
    function openSheet(ssid, mode) {
        sheetSsid = ssid
        sheetMode = mode
        if (mode === "password") {
            password.text = ""
            show.on = false
            Qt.callLater(() => { if (root && root.active && root.sheetMode === "password") { password.forceActiveFocus(); Qt.inputMethod.show() } })
        } else {
            Qt.inputMethod.hide()
        }
    }
    function closeSheet() {
        sheetMode = ""
        password.text = ""
        Qt.inputMethod.hide()
        if (root.active)
            root.forceActiveFocus()
    }
    function connectTo(ssid, pass) {
        if (!wifi || !ssid) return
        note = ""
        wifi.call("Connect", [ssid, pass])
        closeSheet()
    }
    function tap(n) {
        if (n.active)
            openSheet(n.ssid, "actions")
        else if (n.known || !n.secure)
            connectTo(n.ssid, "")
        else
            openSheet(n.ssid, "password")
    }
    function hold(n) {
        if (n.known || n.active)
            openSheet(n.ssid, "actions")
    }
    function failText(reason) {
        return ({ password: Lang.t("пароль не подошёл", "wrong password"), notfound: Lang.t("сети нет рядом", "network not nearby"), unsupported: Lang.t("такую защиту не умею", "unsupported security"),
                  timeout: Lang.t("сеть не ответила", "network did not respond"), error: Lang.t("не вышло", "failed") })[reason] ?? String(reason ?? "")
    }

    Timer {
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: root.active && naomiPower.displayOn && !!(root.wifi && root.wifi.enabled)
        onTriggered: if (root.wifi) root.wifi.call("Scan")
    }
    Connections {
        target: root.wifi
        function onBusSignal(name, args) {
            if (name !== "Failed" || !args || args.length < 2)
                return
            root.noteSsid = String(args[0] ?? "")
            root.note = root.failText(args[1])
            if (args[1] === "password" && root.active)
                root.openSheet(root.noteSsid, "password")
        }
    }
    onActiveChanged: if (!active && sheetMode !== "") closeSheet()
    Connections {
        target: root.wifi
        function onEnabledChanged() {
            if (!(root.wifi && root.wifi.enabled) && root.sheetMode !== "")
                root.closeSheet()
        }
    }

    Rectangle { anchors.fill: parent; color: Theme.canvas }

    SetHead {
        id: head
        x: Theme.pageMargin
        y: Theme.statusBarHeight + Theme.headTop
        width: root.width - 2 * Theme.pageMargin
        back: Lang.t("сеть", "network")
        title: "Wi-Fi"
        note: root.note !== "" ? (root.noteSsid !== "" ? root.noteSsid + " · " : "") + root.note
              : (root.wifi && root.wifi.state === "connected") ? root.wifi.ssid : (root.wifi ? Theme.wifiLabel(root.wifi) : "")
        noteColor: root.note !== "" ? Theme.bad : Theme.muted
        onBackRequested: root.backRequested()
    }
    // Выключатель и список прижаты к низу — под палец. Страница стоит на месте; прокручивается только сам список,
    // и только когда сетей больше, чем помещается (Naomi.Ui Scroll)
    Item {
        id: block
        readonly property real room: Math.max(0, root.height - (head.y + head.height + 20) - 34)
        x: Theme.pageMargin
        width: root.width - 2 * Theme.pageMargin
        height: Math.min(room, power.height + (root.wifi && root.wifi.enabled ? nets.height : 0))
        y: root.height - 34 - height
        SetSwitchRow {
            id: power
            title: "Wi-Fi"
            sub: !(root.wifi && root.wifi.enabled) ? Lang.t("выключен", "off") : (root.wifi.networks && root.wifi.networks.length > 0) ? Lang.t("сетей рядом: ", "networks nearby: ") + root.wifi.networks.length : Lang.t("ищу сети…", "searching…")
            on: !!(root.wifi && root.wifi.enabled)
            onToggled: if (root.wifi) root.wifi.call("SetEnabled", [!root.wifi.enabled])
        }
        Scroll {
            y: power.height
            width: parent.width
            height: Math.max(0, parent.height - power.height)
            clip: true
            contentHeight: (root.wifi && root.wifi.enabled) ? nets.height : 0
            Column {
                id: nets
                width: parent.width
                visible: !!(root.wifi && root.wifi.enabled)
                Repeater {
                    // Строки живут постоянно и только меняют данные: модель — число сетей, строка берёт свою сеть по
                    // номеру. Раньше моделью был сам список, собиравшийся при открытии раздела: 18 строк — это
                    // 40–70 мс в потоке интерфейса, замирание в начале перехода и на каждом обновлении списка
                    // (замер 2 декабря 2026, docs/SMOOTH.md)
                    model: (root.wifi && root.wifi.networks) ? root.wifi.networks.length : 0
                    delegate: Item {
                        id: row
                        required property int index
                        readonly property var modelData: (root.wifi && root.wifi.networks ? root.wifi.networks[index] : null)
                                                         ?? ({ ssid: "", strength: 0, active: false, known: false, secure: false })
                        readonly property bool connecting: modelData.active && root.wifi && root.wifi.state === "connecting"
                        width: parent.width
                        height: 58
                        Rectangle { width: parent.width; height: 1; color: Theme.surfaceHigh }
                        Bars {
                            anchors.verticalCenter: parent.verticalCenter
                            scale: 1.4
                            transformOrigin: Item.Left
                            level: Theme.signalLevel(row.modelData.strength)
                            color: row.modelData.active ? Theme.amber : Theme.text
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 34
                            anchors.right: status.left
                            anchors.rightMargin: 12
                            elide: Text.ElideRight
                            text: row.modelData.ssid
                            font.family: Theme.soft
                            font.variableAxes: Theme.softAxes
                            font.pixelSize: 19
                            color: row.modelData.active ? Theme.amber : Theme.text
                        }
                        Caps {
                            id: status
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 11
                            text: row.modelData.active ? (row.connecting ? Lang.t("подключаюсь", "connecting") : Lang.t("подключено", "connected"))
                                : row.modelData.known ? Lang.t("сохранена", "saved") : row.modelData.secure ? Lang.t("пароль", "password") : Lang.t("открытая", "open")
                            color: row.modelData.active ? Theme.amber : Theme.dim
                        }
                        TapHandler {
                            onTapped: root.tap(row.modelData)
                            onLongPressed: root.hold(row.modelData)
                        }
                    }
                }
            }
        }
    }

    // лист снизу: пароль к сети или действия с ней; стоит над клавиатурой. Нижние скруглённые углы
    // уходят на 20 точек под клавиатуру или за край экрана; без клавиатуры снизу — место жесту «домой».
    Rectangle {
        id: sheet
        readonly property real pad: root.keyboardHeight > 0 ? 18 : 40
        visible: root.sheetMode !== ""
        width: parent.width
        height: sheetBody.height + 20 + pad + 20
        y: parent.height - root.keyboardHeight - height + 20
        color: Theme.surface
        radius: 28
        MouseArea { anchors.fill: parent }   // касания листа не уходят в список под ним

        Column {
            id: sheetBody
            x: Theme.pageMargin + 8
            y: 20
            width: parent.width - 2 * (Theme.pageMargin + 8)
            spacing: 14
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: (root.sheetMode === "password" ? Lang.t("пароль · ", "password · ") : "") + root.sheetSsid
                color: Theme.text
                font.family: Theme.soft
                font.variableAxes: Theme.softAxes
                font.pixelSize: 20
                font.weight: Font.Medium
            }
            Rectangle {
                visible: root.sheetMode === "password"
                width: parent.width
                height: 54
                radius: 16
                color: Theme.surfaceHigh
                border.width: 1
                border.color: password.activeFocus ? Theme.amberEdge : "transparent"
                TextInput {
                    id: password
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: show.width + 28
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    font.family: Theme.soft
                    font.variableAxes: Theme.softAxes
                    font.pixelSize: 18
                    color: Theme.text
                    selectionColor: Theme.amberEdge
                    echoMode: show.on ? TextInput.Normal : TextInput.Password
                    passwordMaskDelay: 600
                    // клавиатура: латиница, без заглавных сами по себе, без подсказок (keyboard_context)
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                                      | Qt.ImhLatinOnly
                    onAccepted: if (text.length >= 8) root.connectTo(root.sheetSsid, text)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: password.text === ""
                        text: Lang.t("не меньше 8 знаков", "at least 8 characters")
                        font.family: Theme.soft
                        font.variableAxes: Theme.softAxes
                        font.pixelSize: 15
                        color: Theme.dim
                    }
                }
                Caps {
                    id: show
                    property bool on: false
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: on ? Lang.t("скрыть", "hide") : Lang.t("показать", "show")
                    font.pixelSize: 11
                    TapHandler { margin: 12; onTapped: show.on = !show.on }
                }
            }
            Row {
                spacing: 8
                SetButton { text: Lang.t("отмена", "cancel"); onClicked: root.closeSheet() }
                SetButton {   // WPA: пароль от 8 знаков — короче NetworkManager не примет
                    visible: root.sheetMode === "password"
                    text: Lang.t("подключить", "connect")
                    accent: true
                    enabled: password.text.length >= 8
                    onClicked: root.connectTo(root.sheetSsid, password.text)
                }
                SetButton {
                    visible: root.sheetMode === "actions" && !!root.sheetNet.ssid && !root.sheetNet.active
                    text: Lang.t("подключить", "connect")
                    accent: true
                    onClicked: root.connectTo(root.sheetSsid, "")
                }
                SetButton {
                    visible: root.sheetMode === "actions" && root.sheetNet.active === true
                    text: Lang.t("отключить", "disconnect")
                    onClicked: { if (root.wifi) root.wifi.call("Disconnect"); root.closeSheet() }
                }
                SetButton {
                    visible: root.sheetMode === "actions" && root.sheetNet.known === true
                    text: Lang.t("забыть", "forget")
                    onClicked: { if (root.wifi) root.wifi.call("Forget", [root.sheetSsid]); root.closeSheet() }
                }
            }
        }
    }
}
