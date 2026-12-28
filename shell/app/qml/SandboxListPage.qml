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
    onVisibleChanged: if (visible && store) store.refresh()

    Text {
        visible: !store || !store.apps || store.apps.length === 0
        width: parent.width
        wrapMode: Text.WordWrap
        text: Lang.t("Нет установленных приложений. Добавьте APK командой:\nnaomi-sandbox install /путь/к/app.apk",
                     "No apps installed yet. Register an APK with:\nnaomi-sandbox install /path/to/app.apk")
        font.family: Theme.soft
        font.pixelSize: 15
        color: Theme.muted
    }
    Repeater {
        model: store ? store.apps : []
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
