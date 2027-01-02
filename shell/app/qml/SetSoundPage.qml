// «Настройки» → Звук: громкость, «без звука», куда идёт звук, мульти-аудио (несколько наушников).
import QtQuick
import QtCore
import Naomi.Ui

SetPage {
    id: page
    readonly property var audio: naomiPhone.audio
    readonly property int vol: audio && audio.volume !== undefined ? audio.volume : 0
    readonly property bool isMuted: !!(audio && audio.muted)
    readonly property string outName: audio && audio.output ? audio.output : "other"
    Settings {
        id: corAudio
        location: "file:///var/lib/naomi/state/cor_features.conf"
        category: "cor_features"
        property bool multiAudio: false
    }
    title: Lang.t("Звук", "Sound")
    note: (isMuted ? Lang.t("без звука", "muted") : vol + "%")
          + " · " + (corAudio.multiAudio ? Lang.t("мульти-аудио", "multi-audio") : Theme.outputLabel(outName))

    SetFat {
        icon: page.isMuted ? "volume_off" : "volume_up"
        label: Lang.t("Громкость", "Volume")
        note: page.vol + "%"
        value: page.vol / 100
        onMoved: (v) => { if (page.audio) page.audio.call("SetVolume", [Math.max(0, Math.min(100, v * 100))]) }
    }
    Item { width: 1; height: 10 }
    SetSwitchRow {
        title: Lang.t("Без звука", "Mute")
        on: page.isMuted
        onToggled: if (page.audio) page.audio.call("SetMuted", [!page.isMuted])
    }
    SetSwitchRow {   // S09: режим «Не беспокоить»
        title: Lang.t("Не беспокоить", "Do Not Disturb")
        sub: Lang.t("глушит звук и показывает индикатор вверху", "mutes audio and shows status indicator")
        on: Theme.look.dnd
        onToggled: {
            const next = !Theme.look.dnd
            Theme.look.dnd = next
            if (page.audio) page.audio.call("SetMuted", [next])
        }
    }
    SetSwitchRow {
        visible: !!(page.audio && page.audio.output && page.audio.output !== "other")
        title: Lang.t("Мульти-аудио", "Multi-Audio")
        sub: Lang.t("вывод на несколько наушников сразу", "simultaneous output to multiple headsets")
        on: corAudio.multiAudio
        onToggled: corAudio.multiAudio = !corAudio.multiAudio
    }
    SetInfo {
        key: Lang.t("Режим", "Mode")
        value: Lang.t("тихий · Mainline (без звука)", "silent · Mainline (no audio)")
    }
    SetInfo {
        key: Lang.t("Выход", "Output")
        value: corAudio.multiAudio ? Lang.t("все выходы (combine-sink)", "all sinks (combine-sink)") : Theme.outputLabel(page.outName)
    }
}
