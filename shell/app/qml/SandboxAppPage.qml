// Per-app isolated Android sandbox & default-deny firewall control screen.
import QtQuick
import Naomi.Ui

SetPage {
    id: page
    property string pkg: ""
    property real keyboardHeight: 0
    readonly property var info: {
        void naomiSandbox.apps
        return naomiSandbox.appInfo(pkg) || ({})
    }
    readonly property var fw: info.firewall ?? ({})
    readonly property var iso: info.isolation ?? ({})
    readonly property var st: info.status ?? ({})
    readonly property var rules: fw.allow_rules ?? []
    readonly property bool active: st.state === "running"
    property var fwLive: ({})
    property var testResult: null
    property string noteText: ""

    title: info.name || pkg || Lang.t("Песочница", "Sandbox")
    note: active
          ? Lang.t("изолирована · default-deny активен", "isolated · default-deny active")
          : Lang.t("остановлена · default-deny готов", "stopped · default-deny armed")
    noteColor: active ? Theme.good : Theme.amber

    onPkgChanged: {
        restartTimer.stop()
        fwLive = ({})
        testResult = null
        noteText = (st.state === "running" && st.note) ? st.note : ""
        if (pkg !== "")
            naomiSandbox.requestFirewallStatus(pkg)
    }
    onVisibleChanged: {
        if (visible && pkg !== "") {
            naomiSandbox.refresh()
            naomiSandbox.requestFirewallStatus(pkg)
        } else if (!visible) {
            restartTimer.stop()
            if (typeof ruleField !== "undefined" && ruleField) ruleField.focus = false
            Qt.inputMethod.hide()
        }
    }

    Connections {
        target: naomiSandbox
        function onFirewallStatusReady(p, data) {
            if (p === page.pkg)
                page.fwLive = data || ({})
        }
        function onSelfTestReady(p, data) {
            if (p === page.pkg)
                page.testResult = data
        }
        function onActionDone(p, action, ok, msg) {
            if (p !== page.pkg)
                return
            if (msg !== "")
                page.noteText = msg
            naomiSandbox.requestFirewallStatus(page.pkg)
        }
    }

    // Status / launch controls
    Timer {
        id: restartTimer
        interval: 600
        onTriggered: if (page.pkg !== "") naomiSandbox.launch(page.pkg)
    }
    Component.onDestruction: restartTimer.stop()

    Row {
        width: parent.width
        spacing: 8
        SetButton {
            width: (parent.width - 8) * 0.62
            accent: !page.active
            text: page.active ? Lang.t("Остановить", "Stop sandbox") : Lang.t("Запустить", "Launch")
            onClicked: page.active ? naomiSandbox.stop(page.pkg) : naomiSandbox.launch(page.pkg)
        }
        SetButton {   // M10: Restart / fresh instance
            width: (parent.width - 8) * 0.38
            text: Lang.t("Перезапуск", "Restart")
            onClicked: {
                if (page.pkg === "") return
                if (page.active) {
                    naomiSandbox.stop(page.pkg)
                    restartTimer.restart()
                } else {
                    naomiSandbox.launch(page.pkg)
                }
            }
        }
    }
    Text {
        visible: Theme.look.strictSandbox
        width: parent.width
        topPadding: 6
        text: Lang.t("режим strict default-deny активен", "strict default-deny policy active")
        font.family: Theme.term
        font.pixelSize: 10
        color: Theme.amber
    }
    Item { width: 1; height: 8 }
    Row {
        width: parent.width
        spacing: 8
        SetButton {
            width: (parent.width - 8) / 2
            text: Lang.t("Тест изоляции", "Run self-test")
            onClicked: naomiSandbox.runSelfTest(page.pkg)
        }
        SetButton {
            width: (parent.width - 8) / 2
            text: Lang.t("Сбросить данные", "Wipe data")
            onClicked: naomiSandbox.resetData(page.pkg)
        }
    }
    Text {
        visible: page.noteText !== ""
        width: parent.width
        topPadding: 10
        wrapMode: Text.WordWrap
        text: page.noteText
        font.family: Theme.soft
        font.variableAxes: Theme.softAxes
        font.pixelSize: 13
        color: Theme.muted
    }
    Item { width: 1; height: 14 }

    // Self-test verdict banner
    Rectangle {
        visible: page.testResult !== null
        width: parent.width
        height: visible ? testCol.height + 20 : 0
        radius: 14
        color: Theme.surface
        border.width: 1
        border.color: page.testResult && page.testResult.passed ? Theme.good : Theme.bad
        Column {
            id: testCol
            x: 14; y: 10
            width: parent.width - 28
            spacing: 4
            Text {
                text: page.testResult && page.testResult.passed
                      ? Lang.t("Изоляция подтверждена ядром", "Kernel isolation verified")
                      : Lang.t("Проверка не пройдена", "Self-test failed")
                font.family: Theme.soft
                font.pixelSize: 15
                font.weight: Font.Medium
                color: page.testResult && page.testResult.passed ? Theme.good : Theme.bad
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: Theme.mono
                font.pixelSize: 11
                color: Theme.muted
                text: {
                    const pr = page.testResult ? (page.testResult.probe ?? ({})) : ({})
                    return "LAN: " + (pr.lan_blocked ?? "?")
                         + " · X-SBX: " + (pr.cross_sandbox_blocked ?? "?")
                         + " · NET: " + (pr.internet_default ?? "?")
                         + "\nPID: " + (pr.pid ?? "?")
                         + " · HOST: " + (pr.hostname || "?")
                         + " · /root: " + (pr.host_root_entries ?? "?")
                }
            }
        }
    }
    Item { visible: page.testResult !== null; width: 1; height: 14 }

    // Identity summary
    Caps { text: Lang.t("Изолированный профиль", "Isolated profile"); font.pixelSize: 11; color: Theme.dim }
    Item { width: 1; height: 4 }
    SetInfo { key: Lang.t("Пакет", "Package"); value: page.pkg }
    SetInfo { key: "UID / NetNS"; value: (page.info.uid ?? "—") + " · nsb" }
    SetInfo { key: "ANDROID_ID"; value: page.info.android_id || "—" }
    SetInfo { key: "Hostname"; value: page.info.hostname || "—" }
    Item { width: 1; height: 18 }

    // Firewall section (default-deny)
    Caps { text: Lang.t("Фаервол (default-deny)", "Firewall (default-deny)"); font.pixelSize: 11; color: Theme.dim }
    Item { width: 1; height: 4 }
    SetSwitchRow {
        title: Lang.t("Интернет", "Internet")
        sub: Lang.t("по умолчанию весь трафик заблокирован", "all traffic blocked by default")
        on: Boolean(page.fw.allow_internet)
        onToggled: naomiSandbox.setFlag(page.pkg, "allow_internet", !Boolean(page.fw.allow_internet))
    }
    SetSwitchRow {
        title: Lang.t("Локальная сеть (LAN)", "Local network (LAN)")
        sub: "192.168/16 · 10/8 · 172.16/12"
        on: Boolean(page.fw.allow_lan)
        onToggled: naomiSandbox.setFlag(page.pkg, "allow_lan", !Boolean(page.fw.allow_lan))
    }
    SetSwitchRow {
        title: "DNS"
        sub: "1.1.1.1:53 · 8.8.8.8:53"
        on: Boolean(page.fw.allow_dns)
        onToggled: naomiSandbox.setFlag(page.pkg, "allow_dns", !Boolean(page.fw.allow_dns))
    }
    Item { width: 1; height: 10 }

    // Allowlist rules
    Repeater {
        model: page.rules
        delegate: Item {
            required property string modelData
            width: parent.width
            height: 44
            Rectangle { width: parent.width; height: 1; color: Theme.surfaceHigh }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 48
                elide: Text.ElideRight
                text: modelData
                font.family: Theme.mono
                font.pixelSize: 13
                color: Theme.amber
            }
            Item {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 44; height: 44
                SetIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 18
                    color: Theme.muted
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: naomiSandbox.removeRule(page.pkg, modelData)
                }
            }
        }
    }
    Item { width: 1; height: 8 }
    Row {
        width: parent.width
        spacing: 8
        Rectangle {
            width: parent.width - 88
            height: 46
            radius: 12
            color: Theme.surfaceHigh
            TextInput {
                id: ruleField
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                font.family: Theme.mono
                font.pixelSize: 13
                color: Theme.text
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                onAccepted: {
                    const v = text.trim()
                    if (v !== "") naomiSandbox.addRule(page.pkg, v)
                    text = ""
                }
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: ruleField.text === ""
                text: Lang.t("домен или IP:порт", "domain or IP:port")
                font.family: Theme.soft
                font.pixelSize: 13
                color: Theme.dim
            }
            TapHandler { onTapped: { ruleField.forceActiveFocus(); Qt.inputMethod.show() } }
        }
        SetButton {
            width: 80
            text: "+"
            accent: true
            onClicked: {
                const v = ruleField.text.trim()
                if (v !== "") naomiSandbox.addRule(page.pkg, v)
                ruleField.text = ""
                Qt.inputMethod.hide()
            }
        }
    }
    Item { width: 1; height: 18 }

    // System & data isolation switches
    Caps { text: Lang.t("Изоляция данных и железа", "Data & hardware isolation"); font.pixelSize: 11; color: Theme.dim }
    Item { width: 1; height: 4 }
    SetSwitchRow {
        title: Lang.t("Отдельное хранилище", "Private storage")
        sub: Lang.t("свои /data и /sdcard, скрыты хост и чужие APK", "isolated /data & /sdcard, host hidden")
        on: Boolean(page.iso.private_storage)
        onToggled: naomiSandbox.setFlag(page.pkg, "private_storage", !Boolean(page.iso.private_storage))
    }
    SetSwitchRow {
        title: Lang.t("Подмена системных ID", "Spoof system IDs")
        sub: Lang.t("уникальные ANDROID_ID, hostname, serial", "unique ANDROID_ID, hostname, serial")
        on: Boolean(page.iso.spoof_ids)
        onToggled: naomiSandbox.setFlag(page.pkg, "spoof_ids", !Boolean(page.iso.spoof_ids))
    }
    SetSwitchRow {
        title: Lang.t("Камера", "Camera")
        on: Boolean(page.iso.allow_camera)
        onToggled: naomiSandbox.setFlag(page.pkg, "allow_camera", !Boolean(page.iso.allow_camera))
    }
    SetSwitchRow {
        title: Lang.t("Микрофон", "Microphone")
        on: Boolean(page.iso.allow_mic)
        onToggled: naomiSandbox.setFlag(page.pkg, "allow_mic", !Boolean(page.iso.allow_mic))
    }
    SetSwitchRow {
        title: Lang.t("Буфер обмена", "Clipboard")
        on: Boolean(page.iso.allow_clipboard)
        onToggled: naomiSandbox.setFlag(page.pkg, "allow_clipboard", !Boolean(page.iso.allow_clipboard))
    }
    SetSwitchRow {   // S06: заглушить уведомления приложения
        readonly property var mutedList: (Theme.look.mutedApps || "").split(",").filter(Boolean)
        readonly property bool isMuted: page.pkg !== "" && mutedList.indexOf(page.pkg) >= 0
        title: Lang.t("Без уведомлений", "Mute notifications")
        sub: Lang.t("тихий режим для этого приложения", "silence alerts for this app")
        on: isMuted
        onToggled: {
            if (page.pkg === "") return
            const list = (Theme.look.mutedApps || "").split(",").filter(Boolean)
            const idx = list.indexOf(page.pkg)
            if (idx >= 0) list.splice(idx, 1)
            else list.push(page.pkg)
            Theme.look.mutedApps = list.join(",")
        }
    }
    Item { width: 1; height: 16 }

    // Live iptables dump
    Caps { text: Lang.t("Активные правила iptables", "Active iptables rules"); font.pixelSize: 11; color: Theme.dim }
    Item { width: 1; height: 6 }
    Rectangle {
        width: parent.width
        height: fwTxt.implicitHeight + 16
        radius: 12
        color: Theme.surface
        Text {
            id: fwTxt
            x: 10; y: 8
            width: parent.width - 20
            wrapMode: Text.WrapAnywhere
            font.family: Theme.mono
            font.pixelSize: 9
            color: Theme.muted
            text: page.fwLive.rules || Lang.t("namespace не активен", "namespace inactive")
        }
    }
    Item { width: 1; height: Math.max(20, page.keyboardHeight) }
}
