#include "audio.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QSaveFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QRegularExpression>

#include <utility>


Q_LOGGING_CATEGORY(lcAudio, "naomid.audio")

namespace {

#ifdef NAOMI_DEVICE_COR_L29
const char PULSE_SOCKET[] = "unix:/run/user/32011/pulse/native";
#else
const char PULSE_SOCKET[] = "unix:/run/user/10000/pulse/native";
#endif
const char PULSE_COOKIE[] = "/run/naomid/pulse-cookie";   // копия ключа пользователя (device/naomid.service)
const int STEP = 5;
const char DESK_SINK[] = "naomi.desk";   // выход «Монитор»: пустой (module-null-sink), его монитор снимает оболочка
const char PHONE_SINK[] = "sink.primary_output";   // динамик телефона (PulseAudio-droid; порт — динамик или трубка)
const char SPACEWAR_SINK[] = "naomi.speaker";   // встроенные динамики NP1 через ALSA
// громкость и «без звука» каждого выхода — здесь: PulseAudio их не помнит (module-device-restore у Ubuntu Touch не
// загружен), после перезагрузки или его перезапуска динамик был на 100 %
const char STATE_FILE[] = "/var/lib/naomi/state/audio.json";

QProcessEnvironment pulseEnv()
{
    QProcessEnvironment env;
    env.insert("LC_ALL", "C");
    env.insert("PULSE_SERVER", PULSE_SOCKET);
    env.insert("PULSE_COOKIE", PULSE_COOKIE);
    env.insert("HOME", "/tmp");   // pactl не пишет в домашнюю папку root
    env.insert("PATH", "/usr/sbin:/usr/bin:/sbin:/bin");
    return env;
}

// выход PulseAudio-droid по имени порта; Bluetooth — отдельный выход bluez_*
QString kindOf(const QString &sink, const QString &port)
{
    if (sink == QLatin1String(DESK_SINK))
        return "desk";
    if (sink == QLatin1String(SPACEWAR_SINK))
        return "speaker";
    if (sink.startsWith("bluez_") || port.contains("a2dp") || port.contains("sco"))
        return "bluetooth";
    if (port.contains("speaker"))
        return "speaker";
    if (port.contains("earpiece"))
        return "earpiece";
    if (port.contains("headset") || port.contains("headphone") || port.contains("line"))
        return "headphones";
    if (port.contains("usb"))
        return "usb";
    return "other";
}

} // namespace

Audio::Audio(QObject *parent)
    : BusObject("/org/naomi/Phone/Audio", "org.naomi.Phone.Audio", parent)
{
    set("Volume", 0);
    set("Muted", false);
    set("Output", "other");
    set("OutputName", QString());
    set("Headphones", QString());
    set("DeskVolume", -1);
    set("SoftVolume", false);
    loadSaved();
    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(1000);   // ползунок — одна запись на секунду
    connect(&m_saveTimer, &QTimer::timeout, this, &Audio::save);

    m_retry.setSingleShot(true);
    m_retry.setInterval(5000);
    connect(&m_retry, &QTimer::timeout, this, &Audio::subscribe);
    m_refresh.setSingleShot(true);
    m_refresh.setInterval(150);
    connect(&m_refresh, &QTimer::timeout, this, &Audio::refresh);
    m_apply.setSingleShot(true);
    m_apply.setInterval(40);
    connect(&m_apply, &QTimer::timeout, this, &Audio::applyVolume);

    m_routeWatch.setConnection(bus());
    m_routeWatch.setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(&m_routeWatch, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &who) {
        m_routeWatch.removeWatchedService(who);
        if (!m_routeWatch.watchedServices().isEmpty())
            return;
        qCInfo(lcAudio, "%s ушёл с шины — звук по своему правилу", qPrintable(who));
        m_route.clear();
        route(false);
    });

    if (qEnvironmentVariableIntValue("NAOMI_NO_AUDIO") == 1) {
        qCInfo(lcAudio, "аудио отключено (NAOMI_NO_AUDIO=1)");
        return;
    }

    m_events.setProcessEnvironment(pulseEnv());
    m_events.setProcessChannelMode(QProcess::MergedChannels);
    connect(&m_events, &QProcess::readyRead, this, [this] {
        // «Event 'change' on sink #1»; потоки (sink-input) не нужны — только выходы, сервер, карты
        static const QRegularExpression re("^Event '\\w+' on (sink|server|card) #");
        while (m_events.canReadLine())
            if (re.match(QString::fromUtf8(m_events.readLine())).hasMatch())
                m_refresh.start();
    });
    connect(&m_events, &QProcess::finished, this, [this] {
        qCInfo(lcAudio, "связи с PulseAudio нет, пробую снова через 5 с");
        m_retry.start();
    });
    connect(&m_events, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) {
            qCInfo(lcAudio, "pactl subscribe failed to start, retrying in 5s");
            m_retry.start();
        }
    });
    subscribe();
    // служба перезапустилась при живом столе — его порядок придёт следом (PhoneClient видит службу заново); своим
    // правилом раньше времени звук ушёл бы с «Монитора» на динамик
    QTimer::singleShot(3000, this, [this] {
        if (std::exchange(m_routeReady, true))
            return;
        route(false);
    });
}

void Audio::subscribe()
{
    m_known.clear();   // новое подключение — PulseAudio мог перезапуститься: громкости выходов вернуть заново
    if (m_events.state() == QProcess::NotRunning)
        m_events.start("pactl", {"subscribe"});
    // module-switch-on-connect (touch.pa) сам переводит звук на каждый новый выход — наушники перебивали выбор стола
    // («Динамики»), пока служба не вернёт. Куда звук — решает только служба (route)
    pactl({"unload-module", "module-switch-on-connect"}, [](const QByteArray &) {
        qCInfo(lcAudio, "module-switch-on-connect выгружен: куда звук, решает служба");
    });
    refresh();
}

void Audio::loadSaved()
{
    QFile f(QString::fromLatin1(STATE_FILE));
    if (f.open(QIODevice::ReadOnly))
        m_saved = QJsonDocument::fromJson(f.readAll()).object();
}

void Audio::save()
{
    QDir().mkpath(QFileInfo(QString::fromLatin1(STATE_FILE)).path());
    QSaveFile f(QString::fromLatin1(STATE_FILE));
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(m_saved).toJson(QJsonDocument::Compact));
        f.commit();
    }
}

void Audio::pactl(const QStringList &args, std::function<void(const QByteArray &)> done, std::function<void()> fail)
{
    auto *p = new QProcess(this);
    p->setProcessEnvironment(pulseEnv());
    auto handled = std::make_shared<bool>(false);
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(5000);
    connect(timer, &QTimer::timeout, p, [p, handled, fail] {
        if (*handled)
            return;
        *handled = true;
        qCWarning(lcAudio, "pactl %s timed out", qPrintable(p->arguments().join(' ')));
        p->kill();
        p->deleteLater();
        if (fail)
            fail();
    });
    connect(p, &QProcess::finished, this, [p, timer, handled, done = std::move(done), fail](int code, QProcess::ExitStatus status) {
        if (*handled)
            return;
        *handled = true;
        timer->stop();
        const QByteArray out = p->readAllStandardOutput();
        const QByteArray err = p->readAllStandardError();
        p->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            qCDebug(lcAudio, "pactl %s: код %d %s", qPrintable(p->arguments().join(' ')), code,
                    err.trimmed().constData());
            if (fail)
                fail();
            return;
        }
        if (done)
            done(out);
    });
    connect(p, &QProcess::errorOccurred, this, [p, timer, handled, fail](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart && !*handled) {
            *handled = true;
            timer->stop();
            qCDebug(lcAudio, "pactl failed to start: %s", qPrintable(p->errorString()));
            p->deleteLater();
            if (fail)
                fail();
        }
    });
    timer->start();
    p->start("pactl", args);
}

static QJsonArray parseSinksText(const QByteArray &raw)
{
    QJsonArray out;
    QJsonObject cur;
    QJsonObject props;
    QJsonObject volume;
    bool inProps = false;
    auto flush = [&] {
        if (cur.contains("name")) {
            if (!props.isEmpty())
                cur.insert("properties", props);
            if (!volume.isEmpty())
                cur.insert("volume", volume);
            out.append(cur);
        }
        cur = QJsonObject();
        props = QJsonObject();
        volume = QJsonObject();
        inProps = false;
    };
    const QString text = QString::fromUtf8(raw);
    for (const QString &rawLine : text.split('\n')) {
        const QString line = rawLine.trimmed();
        if (line.startsWith(QLatin1String("Sink #"))) {
            flush();
            continue;
        }
        if (inProps) {
            if (line.isEmpty() || (!rawLine.startsWith("\t\t") && !rawLine.startsWith("    "))) {
                inProps = false;
            } else {
                const int eq = line.indexOf('=');
                if (eq > 0) {
                    const QString k = line.left(eq).trimmed();
                    QString v = line.mid(eq + 1).trimmed();
                    if (v.size() >= 2 && v.front() == '"' && v.back() == '"')
                        v = v.mid(1, v.size() - 2);
                    props.insert(k, v);
                }
                continue;
            }
        }
        if (line.startsWith(QLatin1String("State:")))
            cur.insert("state", line.mid(6).trimmed());
        else if (line.startsWith(QLatin1String("Name:")))
            cur.insert("name", line.mid(5).trimmed());
        else if (line.startsWith(QLatin1String("Description:")))
            cur.insert("description", line.mid(12).trimmed());
        else if (line.startsWith(QLatin1String("Owner Module:"))) {
            bool ok = false;
            const int mod = line.mid(13).trimmed().toInt(&ok);
            if (ok && mod > 0)
                cur.insert("owner_module", mod);
        } else if (line.startsWith(QLatin1String("Mute:")))
            cur.insert("mute", line.mid(5).trimmed() == QLatin1String("yes"));
        else if (line.startsWith(QLatin1String("Sample Specification:")))
            cur.insert("sample_specification", line.mid(21).trimmed());
        else if (line.startsWith(QLatin1String("Active Port:")))
            cur.insert("active_port", line.mid(12).trimmed());
        else if (line.startsWith(QLatin1String("Flags:"))) {
            QJsonArray flags;
            for (const QString &f : line.mid(6).trimmed().split(QRegularExpression("\\s+"), Qt::SkipEmptyParts))
                flags.append(f);
            cur.insert("flags", flags);
        } else if (line.startsWith(QLatin1String("Volume:"))) {
            static const QRegularExpression re("([\\w-]+):\\s*\\d+\\s*/\\s*(\\d+%)");
            auto it = re.globalMatch(line.mid(7));
            while (it.hasNext()) {
                const auto m = it.next();
                volume.insert(m.captured(1), QJsonObject{{"value_percent", m.captured(2)}});
            }
        } else if (line == QLatin1String("Properties:")) {
            inProps = true;
        }
    }
    flush();
    return out;
}

void Audio::fetchDefaultSink(std::function<void(const QString &)> done)
{
    auto runText = [this, done] {
        pactl({"info"}, [done](const QByteArray &info) {
            for (const QString &line : QString::fromUtf8(info).split('\n')) {
                if (line.startsWith(QLatin1String("Default Sink:"))) {
                    done(line.mid(13).trimmed());
                    return;
                }
            }
            done(QString());
        });
    };
    if (!m_pactlJson) {
        runText();
        return;
    }
    auto *p = new QProcess(this);
    p->setProcessEnvironment(pulseEnv());
    auto handled = std::make_shared<bool>(false);
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(5000);
    connect(timer, &QTimer::timeout, p, [p, handled, done] {
        if (*handled)
            return;
        *handled = true;
        qCWarning(lcAudio, "pactl info timed out");
        p->kill();
        p->deleteLater();
        done(QString());
    });
    connect(p, &QProcess::finished, this, [this, p, timer, handled, done, runText](int code, QProcess::ExitStatus status) {
        if (*handled)
            return;
        *handled = true;
        timer->stop();
        const QByteArray out = p->readAllStandardOutput();
        const QByteArray err = p->readAllStandardError();
        p->deleteLater();
        if (status == QProcess::NormalExit && code == 0) {
            done(QJsonDocument::fromJson(out).object().value("default_sink_name").toString());
            return;
        }
        if (err.contains("invalid option")) {
            qCInfo(lcAudio, "pactl без -f json — перехожу на текстовый разбор");
            m_pactlJson = false;
            runText();
            return;
        }
        done(QString());
    });
    connect(p, &QProcess::errorOccurred, this, [p, timer, handled, done](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart && !*handled) {
            *handled = true;
            timer->stop();
            p->deleteLater();
            done(QString());
        }
    });
    timer->start();
    p->start("pactl", {"-f", "json", "info"});
}

void Audio::fetchSinks(std::function<void(const QJsonArray &)> done, std::function<void()> fail)
{
    auto runText = [this, done, fail] {
        pactl({"list", "sinks"}, [done](const QByteArray &raw) { done(parseSinksText(raw)); }, fail);
    };
    if (!m_pactlJson) {
        runText();
        return;
    }
    auto *p = new QProcess(this);
    p->setProcessEnvironment(pulseEnv());
    auto handled = std::make_shared<bool>(false);
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(5000);
    connect(timer, &QTimer::timeout, p, [p, handled, done, fail] {
        if (*handled)
            return;
        *handled = true;
        qCWarning(lcAudio, "pactl list sinks timed out");
        p->kill();
        p->deleteLater();
        if (fail)
            fail();
        else
            done(QJsonArray());
    });
    connect(p, &QProcess::finished, this, [this, p, timer, handled, done, fail, runText](int code, QProcess::ExitStatus status) {
        if (*handled)
            return;
        *handled = true;
        timer->stop();
        const QByteArray out = p->readAllStandardOutput();
        const QByteArray err = p->readAllStandardError();
        p->deleteLater();
        if (status == QProcess::NormalExit && code == 0) {
            done(QJsonDocument::fromJson(out).array());
            return;
        }
        if (err.contains("invalid option")) {
            qCInfo(lcAudio, "pactl без -f json — перехожу на текстовый разбор");
            m_pactlJson = false;
            runText();
            return;
        }
        if (fail)
            fail();
        else
            done(QJsonArray());
    });
    connect(p, &QProcess::errorOccurred, this, [p, timer, handled, done, fail](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart && !*handled) {
            *handled = true;
            timer->stop();
            p->deleteLater();
            if (fail)
                fail();
            else
                done(QJsonArray());
        }
    });
    timer->start();
    p->start("pactl", {"-f", "json", "list", "sinks"});
}

void Audio::refresh()
{
    static quint64 s_refreshGen = 0;
    const quint64 gen = ++s_refreshGen;
    fetchDefaultSink([this, gen](const QString &def) {
        if (gen != s_refreshGen)
            return;
        fetchSinks([this, gen, def](const QJsonArray &sinks) {
            if (gen != s_refreshGen)
                return;
            QSet<QString> names;
            QHash<QString, QString> bluez;   // выходы наушников Bluetooth → имя устройства
            QString fresh;                   // только что подключившиеся
            int desk = -1;
            m_playing = false;
            for (const QJsonValue &v : sinks) {
                const QJsonObject s = v.toObject();
                const QString name = s.value("name").toString();
                names << name;
                if (name == def)
                    m_playing = s.value("state").toString() == QLatin1String("RUNNING");
                if (name.startsWith("bluez_")) {
                    // имя не латиницей pactl -f json отдаёт как «(null)»
                    const QString desc = s.value("description").toString();
                    bluez.insert(name, desc.isEmpty() || desc == QLatin1String("(null)") ? QStringLiteral("Bluetooth") : desc);
                    if (!m_sinks.contains(name))
                        fresh = name;
                }
                int percent = 0;
                const QJsonObject channels = s.value("volume").toObject();
                for (const QString &ch : channels.keys()) {
                    const QString vp = channels.value(ch).toObject().value("value_percent").toString();
                    if (vp.endsWith('%'))
                        percent = qMax(percent, QStringView(vp).chopped(1).toInt());
                }
                if (name.startsWith(QLatin1String(DESK_SINK) + '.')) {   // «naomi.desk.2» — от гонки создания: прочь
                    const int mod = s.value("owner_module").toInt(-1);
                    if (mod > 0) {
                        qCInfo(lcAudio, "лишний выход %s — убираю", qPrintable(name));
                        pactl({"unload-module", QString::number(mod)});
                    }
                    continue;
                }
                SinkState &st = m_state[name];
                st.volume = percent;
                st.muted = s.value("mute").toBool();
                if (percent > 0)
                    st.audible = percent;
                st.soft = !s.value("flags").toArray().contains(QStringLiteral("HW_VOLUME_CTRL"));
                // Память громкости: выход впервые за это подключение (включили, PulseAudio перезапустился, наушники
                // подключились) — вернуть запомненное; иначе — запомнить, если поменялось
                if (!name.startsWith("sink.fake")) {
                    const QJsonObject saved = m_saved.value(name).toObject();
                    if (!m_known.contains(name)) {
                        m_known.insert(name);
                        if (!saved.isEmpty() && (saved.value("volume").toInt() != percent
                                                 || saved.value("muted").toBool() != st.muted)) {
                            qCInfo(lcAudio, "%s: громкость %d%%%s — как была", qPrintable(name),
                                   saved.value("volume").toInt(), saved.value("muted").toBool() ? ", без звука" : "");
                            pactl({"set-sink-volume", name, QString::number(saved.value("volume").toInt()) + "%"});
                            pactl({"set-sink-mute", name, saved.value("muted").toBool() ? "1" : "0"});
                            continue;   // числа — со следующего перечитывания, уже свои
                        }
                    }
                    if (saved.value("volume").toInt(-1) != percent || saved.value("muted").toBool() != st.muted) {
                        m_saved.insert(name, QJsonObject{{"volume", percent}, {"muted", st.muted}});
                        m_saveTimer.start();
                    }
                }
                if (name == QLatin1String(DESK_SINK))
                    desk = qMin(percent, 100);
                if (name != def)
                    continue;
                if (m_target < 0 && !m_apply.isActive())   // свою склейку не перебиваем старым значением
                    set("Volume", qMin(percent, 100));
                set("Muted", s.value("mute").toBool());
                set("SoftVolume", st.soft);
                const QString kind = kindOf(name, s.value("active_port").toString());
                set("Output", kind);
                set("OutputName", kind == "desk"        ? QStringLiteral("Монитор")
                                  : bluez.contains(name) ? bluez.value(name)
                                                         : s.value("description").toString());
            }
            set("DeskVolume", desk);
            // наушники: подключившиеся последними; пропали — другие, если есть
            if (!fresh.isEmpty())
                qCInfo(lcAudio, "наушники Bluetooth на связи: %s", qPrintable(fresh));
            if (!fresh.isEmpty() || !bluez.contains(m_btSink))
                m_btSink = !fresh.isEmpty() ? fresh : bluez.isEmpty() ? QString() : bluez.keys().constFirst();
            set("Headphones", bluez.value(m_btSink));
            m_default = def;
            m_sinks = names;
            if (names.contains(QLatin1String(SPACEWAR_SINK))) {
                m_phoneSink = QLatin1String(SPACEWAR_SINK);
            } else if (names.contains(QLatin1String(PHONE_SINK))) {
                m_phoneSink = QLatin1String(PHONE_SINK);
            } else {
                m_phoneSink.clear();
                for (const QString &name : names) {
                    if (name.startsWith(QLatin1String("alsa_output.platform-sound."))) {
                        m_phoneSink = name;
                        break;
                    }
                }
            }
            // звук — куда велит порядок: наушники подключились или пропали, «Монитор» пропал (PulseAudio
            // перезапустился — создать заново, с прежней громкостью), выход сменил кто-то другой
            if (!m_deskGoing && m_routeReady)
                route(false);
        });
    });
}

void Audio::SetVolume(double percent)
{
    m_target = qBound(0, qRound(percent), 100);
    set("Volume", m_target);   // сразу — интерфейс не ждёт PulseAudio
    if (!m_apply.isActive())
        m_apply.start();
}

void Audio::applyVolume()
{
    if (m_target < 0)
        return;
    const int target = m_target;
    m_target = -1;
    pactl({"set-sink-volume", "@DEFAULT_SINK@", QString::number(target) + "%"});
}

void Audio::VolumeUp()
{
    if (muted())
        SetMuted(false);
    SetVolume((m_target >= 0 ? m_target : volume()) + STEP);
}

void Audio::VolumeDown()
{
    SetVolume((m_target >= 0 ? m_target : volume()) - STEP);
}

void Audio::VolumeKeyDark(double direction)
{
    if (!m_playing) {
        qCInfo(lcAudio, "кнопка громкости при тёмном экране: звук не идёт — не трогаю");
        return;
    }
    if (direction > 0)
        VolumeUp();
    else if (direction < 0)
        VolumeDown();
}

void Audio::SetMuted(bool on)
{
    set("Muted", on);
    pactl({"set-sink-mute", "@DEFAULT_SINK@", on ? "1" : "0"});
}

// Порядок выходов — от стола (оболочки); позвавший ушёл с шины — своё правило (m_routeWatch)
void Audio::SetRoute(const QStringList &order, double deskVolume, bool audible)
{
    const QString who = calledFromDBus() ? message().service() : QString();
    m_routeReady = true;
    m_route = order;
    m_deskVolume = deskVolume;
    if (!who.isEmpty()) {
        if (order.isEmpty())
            m_routeWatch.removeWatchedService(who);
        else if (!m_routeWatch.watchedServices().contains(who))
            m_routeWatch.addWatchedService(who);
    }
    qCInfo(lcAudio, "порядок выходов: %s", order.isEmpty() ? "своё правило" : qPrintable(order.join(" → ")));
    route(audible);
}

// первый доступный выход по порядку; без порядка — наушники, если на связи, иначе динамик
QString Audio::wantedSink() const
{
    const QStringList order = m_route.isEmpty() ? QStringList{"bluetooth", "phone"} : m_route;
    for (const QString &kind : order) {
        if (kind == QLatin1String("desk"))
            return DESK_SINK;
        if (kind == QLatin1String("bluetooth") && !m_btSink.isEmpty())
            return m_btSink;
        if (kind == QLatin1String("phone") && !m_phoneSink.isEmpty())
            return m_phoneSink;
    }
    return m_phoneSink;
}

// Звук — на нужный выход (по последнему перечитыванию). Потоки, что идут «по умолчанию» (браузер, Android), PulseAudio
// 16 переводит сам вслед за выходом по умолчанию
void Audio::route(bool audible)
{
    const QString want = wantedSink();
    if (want.isEmpty())
        return;
    if (want == QLatin1String(DESK_SINK) && m_default != want) {
        goDesk(audible);
        return;
    }
    if (m_default == want) {
        if (audible)
            makeAudible(want, [] {});
        return;
    }
    if (!m_sinks.contains(want) && !m_sinks.isEmpty())
        return;   // выхода нет (динамик ещё не поднялся) — до следующего перечитывания
    auto go = [this, want] {
        pactl({"set-default-sink", want}, [want](const QByteArray &) {
            qCInfo(lcAudio, "звук — на %s", qPrintable(want));
        });
    };
    if (audible)
        makeAudible(want, go);
    else
        go();
}

// Выход «Монитор» создаётся раз (module-null-sink: 48 кГц стерео — как играет Chromium, без пересчёта) и живёт до
// перезапуска PulseAudio: «без звука» и громкость у него свои. Есть — сделать основным; нет (включили, PulseAudio
// перезапускался) — создать во float; остался прежний s16 — заново во float с той же громкостью
void Audio::goDesk(bool audible)
{
    if (m_deskGoing) {   // уже идёт (стол просит дважды подряд): второй выход не создавать — «naomi.desk.2»
        m_deskAudible |= audible;
        return;
    }
    m_deskGoing = true;
    m_deskAudible = audible;
    auto resetDesk = [this] { m_deskGoing = false; };
    auto toDesk = [this, resetDesk] {
        if (wantedSink() != QLatin1String(DESK_SINK)) {   // пока переключались, порядок сменился
            m_deskGoing = false;
            route(std::exchange(m_deskAudible, false));
            return;
        }
        auto go = [this, resetDesk] {
            pactl({"set-default-sink", DESK_SINK}, [this](const QByteArray &) {
                m_deskGoing = false;
                qCInfo(lcAudio, "звук — на «Монитор»");
            }, resetDesk);
        };
        if (std::exchange(m_deskAudible, false))   // переключил человек
            makeAudible(DESK_SINK, go);
        else
            go();
    };
    fetchSinks([this, toDesk, resetDesk](const QJsonArray &sinks) {
        // громкость нового «Монитора» — запомненная naomid, иначе та, что помнит оболочка, иначе 50 %
        const QJsonObject saved = m_saved.value(DESK_SINK).toObject();
        int start = !saved.isEmpty() ? saved.value("volume").toInt()
                                     : m_deskVolume >= 0 ? qBound(0, qRound(m_deskVolume), 100) : 50;
        auto create = [this, toDesk, resetDesk](int start) {
            // float: мешает и ставит громкость без потери разрядов (в s16 громкость 40 % оставляла от звука ~11 бит).
            // «Колонки» (device.form_factor=speaker, приоритет PulseAudio 9500 против 9000 у динамика телефона):
            // наушники пропали — PulseAudio сам, до службы, берёт «Монитор» (было — 170 мс звука из динамика телефона,
            // пока служба не вернёт на монитор; замер 20 ноября 2026)
            pactl({"load-module", "module-null-sink", QStringLiteral("sink_name=%1").arg(DESK_SINK), "rate=48000",
                   "channels=2", "format=float32le",
                   "sink_properties=\"device.description=Монитор device.class=sound device.form_factor=speaker\""},
                  [this, toDesk, resetDesk, start](const QByteArray &) {
                      qCInfo(lcAudio, "выход «Монитор» создан (float), громкость %d%%", start);
                      pactl({"set-sink-volume", DESK_SINK, QString::number(start) + "%"},
                            [toDesk](const QByteArray &) { toDesk(); }, resetDesk);
                  }, resetDesk);
        };
        for (const QJsonValue &v : sinks) {
            const QJsonObject o = v.toObject();
            if (o.value("name").toString() != QLatin1String(DESK_SINK))
                continue;
            if (!o.value("sample_specification").toString().startsWith("float32le")
                || o.value("properties").toObject().value("device.form_factor").toString() != QLatin1String("speaker")) {
                // прежний (s16 или не «колонки») — заново с той же громкостью
                start = m_state.value(DESK_SINK).volume;
                const int mod = o.value("owner_module").toInt(-1);
                if (mod >= 0)
                    pactl({"unload-module", QString::number(mod)},
                          [create, start](const QByteArray &) { create(start); }, resetDesk);
                else
                    toDesk();
                return;
            }
            toDesk();
            return;
        }
        // выхода нет (включили, PulseAudio перезапускался): громкость — раньше, чем выход станет основным: иначе на
        // миг читается 100 %
        create(start);
    }, resetDesk);
}

// Переключил человек — выход не должен молчать: громкость 0 — его прошлая ненулевая (или 50 %), «без звука» — снять
void Audio::makeAudible(const QString &sink, std::function<void()> then)
{
    const SinkState st = m_state.value(sink);
    if (st.volume == 0) {
        const int to = st.audible > 0 ? st.audible : 50;
        qCInfo(lcAudio, "%s молчал (0%%) — громкость %d%%", qPrintable(sink), to);
        pactl({"set-sink-volume", sink, QString::number(to) + "%"});
    }
    if (st.muted) {
        qCInfo(lcAudio, "%s был без звука — звук включён", qPrintable(sink));
        pactl({"set-sink-mute", sink, "0"});
    }
    then();
}
