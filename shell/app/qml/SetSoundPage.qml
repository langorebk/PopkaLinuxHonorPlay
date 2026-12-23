// «Настройки» → Звук: громкость, «без звука», куда идёт звук, мульти-аудио (несколько наушников).
import QtQuick
import QtCore
import Naomi.Ui

SetPage {
    id: page
    readonly property var audio: naomiPhone.audio
    Settings {
        id: corAudio
        location: "file:///var/lib/naomi/state/cor_features.conf"
        category: "cor_features"
        property bool multiAudio: false
    }
    title: Lang.t("Звук", "Sound")
    note: (audio.muted ? Lang.t("без звука", "muted") : audio.volume + "%")
          + " · " + (corAudio.multiAudio ? Lang.t("мульти-аудио", "multi-audio") : Theme.outputLabel(audio.output))

    SetFat {
        icon: page.audio.muted ? "volume_off" : "volume_up"
        label: Lang.t("Громкость", "Volume")
        note: page.audio.volume + "%"
        value: page.audio.volume / 100
        onMoved: (v) => page.audio.call("SetVolume", [v * 100])
    }
    Item { width: 1; height: 10 }
    SetSwitchRow {
        title: Lang.t("Без звука", "Mute")
        on: page.audio.muted
        onToggled: page.audio.call("SetMuted", [!page.audio.muted])
    }
    SetSwitchRow {
        title: Lang.t("Мульти-аудио", "Multi-Audio")
        sub: Lang.t("вывод на несколько наушников сразу", "simultaneous output to multiple headsets")
        on: corAudio.multiAudio
        onToggled: corAudio.multiAudio = !corAudio.multiAudio
    }
    SetInfo {
        key: Lang.t("Выход", "Output")
        value: corAudio.multiAudio ? Lang.t("все выходы (combine-sink)", "all sinks (combine-sink)") : Theme.outputLabel(page.audio.output)
    }
}
