// «Настройки» → Сеть: Wi-Fi и Bluetooth (выключатель и переход к своему экрану), модем сотовой связи.
import QtQuick
import Naomi.Ui

SetPage {
    id: page
    signal wifiRequested()
    signal bluetoothRequested()
    readonly property var wifi: naomiPhone.wifi
    readonly property var bt: naomiPhone.bluetooth
    readonly property var cell: naomiPhone.cell
    readonly property var btDev: (bt && bt.devices) ? bt.devices.find(d => d.connected) : null
    readonly property bool inNet: !!(cell && (cell.state === "registered" || cell.state === "roaming"))
    title: Lang.t("Сеть", "Network")
    note: !wifi ? "" : wifi.state === "connected" ? wifi.ssid : "wi-fi: " + Theme.wifiLabel(wifi)

    SetSwitchRow {
        title: "Wi-Fi"
        nav: true
        sub: !page.wifi ? "" : page.wifi.state === "connected" ? page.wifi.ssid : Theme.wifiLabel(page.wifi)
        on: Boolean(page.wifi && page.wifi.enabled)
        onToggled: if (page.wifi) page.wifi.call("SetEnabled", [!Boolean(page.wifi.enabled)])
        onOpened: page.wifiRequested()
    }
    SetSwitchRow {
        title: "Bluetooth"
        nav: true
        sub: !(page.bt && page.bt.powered) ? Lang.t("выключен", "off") : page.btDev ? page.btDev.name : Lang.t("включён", "on")
        on: Boolean(page.bt && page.bt.powered)
        onToggled: if (page.bt) page.bt.call("SetPowered", [!Boolean(page.bt.powered)])
        onOpened: page.bluetoothRequested()
    }
    SetSwitchRow {   // выключен — не ищет сеть и не мешает Wi-Fi
        title: Lang.t("Модем", "Modem")
        sub: !(page.cell && page.cell.enabled) ? Lang.t("выключен", "off") : page.inNet ? (page.cell.operator || Lang.t("в сети", "online")) : Theme.cellLabel(page.cell ? page.cell.state : "")
        on: Boolean(page.cell && page.cell.enabled)
        onToggled: if (page.cell) page.cell.call("SetEnabled", [!Boolean(page.cell.enabled)])
    }
}
