// List of isolated Android apps under Settings -> System -> Sandboxes.
import QtQuick
import Naomi.Ui

SetPage {
    id: page
    signal appRequested(string pkg)
    back: Lang.t("система", "system")
    title: Lang.t("Песочницы", "Sandboxes")
    note: Lang.t("изолированные Android-приложения · default-deny", "isolated Android apps · default-deny")

    readonly property var store: typeof naomiSandbox !== "undefined" ? naomiSandbox : null
    readonly property var appList: (store && store.apps) ? store.apps : []
    readonly property var privStats: {
        let run = 0, net = 0, cam = 0, mic = 0, clip = 0
        for (let i = 0; i < appList.length; ++i) {
            const a = appList[i] || ({})
            const fw = a.firewall || ({})
            const iso = a.isolation || ({})
            if (a.status && a.status.state === "running") run++
            if (fw.allow_internet || fw.allow_lan) net++
            if (iso.allow_camera) cam++
            if (iso.allow_mic) mic++
            if (iso.allow_clipboard) clip++
        }
        return { total: appList.length, run: run, net: net, cam: cam, mic: mic, clip: clip }
    }
    onVisibleChanged: if (visible && store) store.refresh()

    // P03: Privacy Dashboard summary card
    Rectangle {
        width: parent.width
        height: privCol.implicitHeight + 20
        radius: 14
        color: Theme.surface
        border.width: 1
        border.color: Theme.look.strictSandbox ? Theme.amber : Theme.line
        Column {
            id: privCol
            x: 14; y: 10
            width: parent.width - 28
            spacing: 6
            Text {
                text: Lang.t("ПАНЕЛЬ ПРИВАТНОСТИ", "PRIVACY DASHBOARD")
                font.family: Theme.term
                font.pixelSize: 10
                font.letterSpacing: 1
                color: Theme.amber
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: Lang.t("APK: ", "APK: ") + page.privStats.total
                      + " · " + Lang.t("АКТ: ", "RUN: ") + page.privStats.run
                      + " · NET: " + page.privStats.net
                      + " · CAM: " + page.privStats.cam
                      + " · MIC: " + page.privStats.mic
                      + " · CLIP: " + page.privStats.clip
                font.family: Theme.mono
                font.pixelSize: 11
                color: Theme.muted
            }
        }
    }
    Item { width: 1; height: 8 }
    SetSwitchRow {   // P01: strict sandbox default-deny mode
        title: Lang.t("Строгий default-deny", "Strict default-deny")
        sub: Lang.t("блокировать сеть и датчики по умолчанию", "mark strict policy across all sandboxes")
        on: Theme.look.strictSandbox
        onToggled: Theme.look.strictSandbox = !Theme.look.strictSandbox
    }
    Item { width: 1; height: 10 }

    Text {
        visible: page.appList.length === 0
        width: parent.width
        wrapMode: Text.WordWrap
        text: Lang.t("Нет установленных приложений. Добавьте APK командой:\nnaomi-sandbox install /путь/к/app.apk",
                     "No apps installed yet. Register an APK with:\nnaomi-sandbox install /path/to/app.apk")
        font.family: Theme.soft
        font.pixelSize: 15
        color: Theme.muted
    }
    Repeater {
        model: page.appList
        delegate: SetRow {
            required property var modelData
            required property int index
            line: index > 0
            icon: "shield"
            title: modelData.name || modelData.pkg || ""
            value: (modelData.status && modelData.status.state === "running")
                   ? Lang.t("активна", "active")
                   : (modelData.firewall && modelData.firewall.allow_internet ? Lang.t("интернет вкл", "net on") : "default-deny")
            lit: !!(modelData.status && modelData.status.state === "running")
            onOpened: {
                const pkg = modelData && modelData.pkg
                if (pkg) page.appRequested(pkg)
            }
        }
    }
}
