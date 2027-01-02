#include "wifi.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>

#include <QProcess>

#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QLoggingCategory>

#include <algorithm>
#include <memory>

Q_LOGGING_CATEGORY(lcWifi, "naomid.wifi")

using NmSettings = QMap<QString, QVariantMap>;   // a{sa{sv}} — настройки подключения NetworkManager
Q_DECLARE_METATYPE(NmSettings)

namespace {

const char NM[] = "org.freedesktop.NetworkManager";
const char NM_PATH[] = "/org/freedesktop/NetworkManager";
const char NM_SETTINGS[] = "/org/freedesktop/NetworkManager/Settings";
const char SETTINGS_IFACE[] = "org.freedesktop.NetworkManager.Settings";
const char CONN_IFACE[] = "org.freedesktop.NetworkManager.Settings.Connection";
const char DEV_IFACE[] = "org.freedesktop.NetworkManager.Device";
const char WIFI_IFACE[] = "org.freedesktop.NetworkManager.Device.Wireless";
const char AP_IFACE[] = "org.freedesktop.NetworkManager.AccessPoint";
const char PROPS[] = "org.freedesktop.DBus.Properties";

// состояния устройства NetworkManager (NMDeviceState)
enum : uint { DevUnmanaged = 10, DevPrepare = 40, DevActivated = 100, DevFailed = 120 };
// флаги точки доступа (NM80211ApSecurityFlags, NM80211ApFlags)
enum : uint { Privacy = 0x1, KeyPsk = 0x100, Key8021x = 0x200, KeySae = 0x400, KeyOwe = 0x800 };

QVariant path(const QString &p) { return QVariant::fromValue(QDBusObjectPath(p.isEmpty() ? "/" : p)); }

} // namespace

Wifi::Wifi(QObject *parent)
    : BusObject("/org/naomi/Phone/Wifi", "org.naomi.Phone.Wifi", parent)
{
    qDBusRegisterMetaType<NmSettings>();
    set("Enabled", false);
    set("State", "off");
    set("Ssid", QString());
    set("Strength", 0);
    set("Networks", QVariantList());
    set("Awake", false);

    m_holdWatch.setConnection(bus());
    m_holdWatch.setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(&m_holdWatch, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &who) {
        m_holdWatch.removeWatchedService(who);
        if (m_holders.remove(who)) {
            qCInfo(lcWifi, "радио без сна: %s ушёл с шины — отпускаю", qPrintable(who));
            applyPowerSave();
        }
    });

    m_scanDone.setSingleShot(true);
    m_scanDone.setInterval(500);
    connect(&m_scanDone, &QTimer::timeout, this, &Wifi::loadNetworks);

    // Native Mainline Hi1102 mode when /dev/cor_hi1102 exists (no NetworkManager needed).
    if (QFileInfo::exists(QStringLiteral("/dev/cor_hi1102"))) {
        m_hi1102 = true;
        startHi1102();
        return;
    }

    bus().connect(NM, NM_PATH, PROPS, "PropertiesChanged", this,
                  SLOT(onManagerProps(QString,QVariantMap,QStringList)));
    bus().connect(NM, NM_PATH, NM, "DeviceAdded", this, SLOT(onDevicesChanged()));
    bus().connect(NM, NM_PATH, NM, "DeviceRemoved", this, SLOT(onDevicesChanged()));
    bus().connect(NM, NM_SETTINGS, SETTINGS_IFACE, "NewConnection", this, SLOT(onSettingsChanged()));
    bus().connect(NM, NM_SETTINGS, SETTINGS_IFACE, "ConnectionRemoved", this, SLOT(onSettingsChanged()));
    follow(NM, [this] { start(); });
}

// Имя устройства Wi-Fi: было wlan0, после systemd 263 (2 декабря 2026) стало wld0 — поэтому не по имени, а по
// признаку: у беспроводного устройства в /sys есть папка wireless или phy80211
static QString wifiIface()
{
    const QDir net("/sys/class/net");
    QString fallback;
    for (const QString &name : net.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (name.startsWith(QLatin1String("p2p")))
            continue;
        if (net.exists(name + "/wireless") || net.exists(name + "/phy80211")) {
            if (name.startsWith(QLatin1String("wl")))
                return name;
            if (fallback.isEmpty())
                fallback = name;
        }
    }
    return fallback.isEmpty() ? QStringLiteral("wlan0") : fallback;
}

void Wifi::start()
{
    callAsync(NM, NM_PATH, PROPS, "Get", {NM, "WirelessEnabled"}, [this](const QDBusMessage &r) {
        if (r.type() != QDBusMessage::ReplyMessage)
            return;
        m_radio = plain(r.arguments().value(0)).toBool();
        updateState();
    });
    callAsync(NM, NM_PATH, NM, "GetDeviceByIpIface", {wifiIface()}, [this](const QDBusMessage &r) {
        if (r.type() != QDBusMessage::ReplyMessage) {   // ещё нет (загрузка) или пропал — ждём DeviceAdded
            qCInfo(lcWifi, "в NetworkManager пока нет устройства Wi-Fi");
            // при загрузке устройство успевает сменить имя между нашим взглядом в /sys и ответом — спросить ещё
            if (m_retries++ < 10)
                QTimer::singleShot(3000, this, &Wifi::start);
            if (!m_dev.isEmpty()) {
                bus().disconnect(NM, m_dev, PROPS, "PropertiesChanged", this,
                                 SLOT(onDeviceProps(QString,QVariantMap,QStringList)));
                bus().disconnect(NM, m_dev, DEV_IFACE, "StateChanged", this, SLOT(onDeviceState(uint,uint,uint)));
                m_dev.clear();
                watchAp({});
            }
            m_devState = 0;
            updateState();
            return;
        }
        const QString dev = plain(r.arguments().value(0)).toString();
        m_retries = 0;
        if (dev.isEmpty())
            return;
        if (dev != m_dev) {
            if (!m_dev.isEmpty()) {   // NetworkManager перезапустился: у устройства новый путь
                bus().disconnect(NM, m_dev, PROPS, "PropertiesChanged", this,
                                 SLOT(onDeviceProps(QString,QVariantMap,QStringList)));
                bus().disconnect(NM, m_dev, DEV_IFACE, "StateChanged", this, SLOT(onDeviceState(uint,uint,uint)));
            }
            m_dev = dev;
            bus().connect(NM, m_dev, PROPS, "PropertiesChanged", this,
                          SLOT(onDeviceProps(QString,QVariantMap,QStringList)));
            bus().connect(NM, m_dev, DEV_IFACE, "StateChanged", this, SLOT(onDeviceState(uint,uint,uint)));
        }
        loadDevice();
        loadNetworks();
    });
    loadKnown();
}

void Wifi::loadDevice()
{
    if (m_dev.isEmpty())
        return;
    callAsync(NM, m_dev, PROPS, "Get", {DEV_IFACE, "State"}, [this](const QDBusMessage &r) {
        if (r.type() != QDBusMessage::ReplyMessage)
            return;
        m_devState = plain(r.arguments().value(0)).toUInt();
        updateState();
    });
    callAsync(NM, m_dev, PROPS, "Get", {WIFI_IFACE, "ActiveAccessPoint"}, [this](const QDBusMessage &r) {
        if (r.type() == QDBusMessage::ReplyMessage)
            watchAp(plain(r.arguments().value(0)).toString());
    });
}

// сохранённые подключения Wi-Fi: имя сети → пути (их немного, читаем каждое)
void Wifi::loadKnown()
{
    const quint64 gen = ++m_knownGen;
    callAsync(NM, NM_SETTINGS, SETTINGS_IFACE, "ListConnections", {}, [this, gen](const QDBusMessage &r) {
        if (gen != m_knownGen || r.type() != QDBusMessage::ReplyMessage)
            return;
        const QVariantList paths = plain(r.arguments().value(0)).toList();
        auto known = std::make_shared<QHash<QString, QStringList>>();
        auto left = std::make_shared<int>(paths.size());
        if (paths.isEmpty()) {
            m_known.clear();
            publishNetworks();
        }
        for (const QVariant &p : paths) {
            const QString conn = p.toString();
            callAsync(NM, conn, CONN_IFACE, "GetSettings", {}, [this, gen, conn, known, left](const QDBusMessage &r) {
                if (gen != m_knownGen)
                    return;
                if (r.type() == QDBusMessage::ReplyMessage) {
                    const QVariantMap s = plainMap(r.arguments().value(0));
                    if (s.value("connection").toMap().value("type") == "802-11-wireless") {
                        const QByteArray ssid = s.value("802-11-wireless").toMap().value("ssid").toByteArray();
                        (*known)[QString::fromUtf8(ssid)] << conn;
                    }
                }
                if (--*left == 0 && gen == m_knownGen) {
                    m_known = *known;
                    publishNetworks();
                }
            });
        }
    });
}

// точки доступа wlan0 со свойствами — одним вызовом ObjectManager (их вокруг бывает под сотню)
void Wifi::loadNetworks()
{
    if (m_dev.isEmpty())
        return;
    callAsync(NM, "/org/freedesktop", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", {},
              [this](const QDBusMessage &r) {
                  if (r.type() != QDBusMessage::ReplyMessage)
                      return;
                  const QVariantMap objects = plain(r.arguments().value(0)).toMap();
                  const QVariantMap dev = objects.value(m_dev).toMap().value(WIFI_IFACE).toMap();
                  QHash<QString, Ap> aps;
                  for (const QVariant &p : dev.value("AccessPoints").toList()) {
                      const QVariantMap ap = objects.value(p.toString()).toMap().value(AP_IFACE).toMap();
                      const QString ssid = QString::fromUtf8(ap.value("Ssid").toByteArray());
                      if (ssid.isEmpty())
                          continue;
                      const uint keys = ap.value("WpaFlags").toUInt() | ap.value("RsnFlags").toUInt();
                      Ap a;
                      a.strength = ap.value("Strength").toInt();
                      a.secure = keys || (ap.value("Flags").toUInt() & Privacy);
                      // поддерживаем открытые, WPA/WPA2-PSK и WPA3-SAE; WEP, 802.1X и OWE — нет
                      a.unsupported = (keys & (Key8021x | KeyOwe)) || (a.secure && !keys);
                      a.sae = (keys & KeySae) && !(keys & KeyPsk);
                      if (!aps.contains(ssid) || aps[ssid].strength < a.strength)
                          aps[ssid] = a;
                  }
                  m_aps = aps;
                  publishNetworks();
              });
}

void Wifi::publishNetworks()
{
    const QString current = state() == "connected" || state() == "connecting" ? ssid() : QString();
    QVariantList list;
    for (auto it = m_aps.cbegin(); it != m_aps.cend(); ++it) {
        // у подключённой — сила её точки (как в строке состояния), у остальных — самой сильной точки с этим именем
        const bool active = it.key() == current;
        list << QVariantMap{{"ssid", it.key()}, {"strength", active ? strength() : it->strength},
                            {"secure", it->secure}, {"known", m_known.contains(it.key())}, {"active", active}};
    }
    std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        for (const char *key : {"active", "known"})
            if (x.value(key) != y.value(key))
                return x.value(key).toBool();
        if (x.value("strength") != y.value("strength"))
            return x.value("strength").toInt() > y.value("strength").toInt();
        return x.value("ssid").toString() < y.value("ssid").toString();
    });
    set("Networks", list);
}

void Wifi::watchAp(const QString &ap)
{
    const QString next = ap == "/" ? QString() : ap;
    if (next == m_ap)
        return;
    if (!m_ap.isEmpty())
        bus().disconnect(NM, m_ap, PROPS, "PropertiesChanged", this, SLOT(onApProps(QString,QVariantMap,QStringList)));
    m_ap = next;
    if (m_ap.isEmpty())
        return;
    bus().connect(NM, m_ap, PROPS, "PropertiesChanged", this, SLOT(onApProps(QString,QVariantMap,QStringList)));
    callAsync(NM, m_ap, PROPS, "GetAll", {AP_IFACE}, [this, ap = m_ap](const QDBusMessage &r) {
        if (ap != m_ap || r.type() != QDBusMessage::ReplyMessage)
            return;
        const QVariantMap p = plainMap(r.arguments().value(0));
        set("Ssid", QString::fromUtf8(p.value("Ssid").toByteArray()));
        setLevel("Strength", p.value("Strength").toInt());
        publishNetworks();
    });
}

void Wifi::updateState()
{
    QString s = "disconnected";
    if (!m_radio || m_devState <= DevUnmanaged)
        s = "off";
    else if (m_devState == DevActivated)
        s = "connected";
    else if (m_devState >= DevPrepare && m_devState < DevActivated)
        s = "connecting";
    set("Enabled", m_radio);
    set("State", s);
    if (s == "off" || s == "disconnected") {
        set("Ssid", QString());
        set("Strength", 0);
    } else if (ssid().isEmpty() && !m_pendingSsid.isEmpty()) {
        set("Ssid", m_pendingSsid);
    }
    publishNetworks();
}

void Wifi::onManagerProps(const QString &, const QVariantMap &changed, const QStringList &)
{
    if (!changed.contains("WirelessEnabled"))
        return;
    m_radio = plain(changed.value("WirelessEnabled")).toBool();
    updateState();
}

void Wifi::onDeviceProps(const QString &, const QVariantMap &changed, const QStringList &)
{
    if (changed.contains("ActiveAccessPoint"))
        watchAp(plain(changed.value("ActiveAccessPoint")).toString());
    if ((changed.contains("LastScan") || changed.contains("AccessPoints")) && listWanted())
        m_scanDone.start();
}

void Wifi::onDeviceState(uint newState, uint, uint reason)
{
    m_devState = newState;
    updateState();
    if (newState == DevActivated && !m_holders.isEmpty())
        applyPowerSave();   // драйвер при каждом подключении возвращает сбережение — выключить снова
    if (m_pendingSsid.isEmpty())
        return;
    if (newState == DevActivated) {
        qCInfo(lcWifi, "подключено: %s", qPrintable(m_pendingSsid));
        m_pendingSsid.clear();
        m_pendingNew.clear();
    } else if (newState == DevFailed) {
        // NMDeviceStateReason: 7 — нет секретов (пароль не подошёл, спросить некому), 8 — отказ
        // при рукопожатии, 11 — истекло время
        const QString why = reason == 7 || reason == 8 ? "password" : reason == 11 ? "timeout" : "error";
        if (why == "password" && !m_pendingNew.isEmpty())
            callAsync(NM, m_pendingNew, CONN_IFACE, "Delete", {});   // не хранить неверный пароль
        qCInfo(lcWifi, "не подключиться к %s: %s (причина NetworkManager %u)", qPrintable(m_pendingSsid),
               qPrintable(why), reason);
        fail(m_pendingSsid, why);
    }
}

void Wifi::onApProps(const QString &, const QVariantMap &changed, const QStringList &)
{
    if (!changed.contains("Strength"))
        return;
    setLevel("Strength", plain(changed.value("Strength")).toInt());
    publishNetworks();
}

void Wifi::onSettingsChanged()
{
    loadKnown();
}

void Wifi::onDevicesChanged()
{
    start();
}

void Wifi::fail(const QString ssid, const QString &reason)
{
    // ssid — копией: зовут и с самим m_pendingSsid, который тут же стирается (по ссылке сигнал уходил с пустым
    // именем — экран и окно Wi-Fi не знали, к какой сети не подошёл пароль)
    if (ssid == m_pendingSsid) {
        m_pendingSsid.clear();
        m_pendingNew.clear();
    }
    emit Failed(ssid, reason);
}

void Wifi::SetEnabled(bool on)
{
    if (m_hi1102) {
        if (on) {
            m_radio = true;
            set("Enabled", true);
            if (state() == "off")
                set("State", "disconnected");
            ensureHi1102Fw(true);
        } else {
            m_radio = false;
            stopHi1102Sta(false);
            if (m_hi1102Scan) {
                m_hi1102Scan->kill();
            }
            m_aps.clear();
            set("Enabled", false);
            set("State", "off");
            set("Ssid", QString());
            set("Strength", 0);
            publishNetworks();
        }
        return;
    }
    callAsync(NM, NM_PATH, PROPS, "Set", {NM, "WirelessEnabled", QVariant::fromValue(QDBusVariant(on))});
}

void Wifi::Scan()
{
    if (m_hi1102) {
        if (!m_radio)
            return;
        m_listWanted.start();
        publishNetworks();
        if (m_hi1102Wland && state() == "connected")
            return; // Keep active SDIO link uninterrupted while connected.
        if (!m_hi1102FwReady && !QFileInfo::exists(QStringLiteral("/run/hi1102_fw_ready"))
            && !QFileInfo::exists(QStringLiteral("/sys/class/bluetooth/hci0"))) {
            ensureHi1102Fw(true);
            return;
        }
        m_hi1102FwReady = true;
        startHi1102Scan();
        return;
    }
    if (m_dev.isEmpty())
        return;
    m_listWanted.start();
    loadNetworks();   // то, что NetworkManager уже знает, — сразу, свежий скан догонит
    // «рано, только что сканировали» — не ошибка: список и так свежий
    callAsync(NM, m_dev, WIFI_IFACE, "RequestScan", {QVariant::fromValue(QVariantMap())});
}

void Wifi::Connect(const QString &ssid, const QString &password)
{
    if (m_hi1102) {
        if (!m_radio) {
            fail(ssid, "error");
            return;
        }
        if (!m_aps.contains(ssid)) {
            fail(ssid, "notfound");
            return;
        }
        const Ap ap = m_aps.value(ssid);
        const QString psk = !password.isEmpty() ? password : m_hi1102Saved.value(ssid);
        if (ap.secure && psk.isEmpty()) {
            fail(ssid, "password");
            return;
        }
        if (ap.bssid.isEmpty() || ap.bssid.contains('?')) {
            fail(ssid, "notfound");
            return;
        }
        if (m_hi1102Scan) {
            m_hi1102Scan->kill();
        }
        stopHi1102Sta(true);
        m_pendingSsid = ssid;
        m_hi1102PendingPsk = psk;
        m_hi1102ActiveSsid = ssid;
        m_hi1102LinkUp = false;
        set("State", "connecting");
        set("Ssid", ssid);
        setLevel("Strength", ap.strength);
        publishNetworks();

        QStringList args = {
            QStringLiteral("--ssid=") + ssid,
            QStringLiteral("--bssid=") + ap.bssid,
            QStringLiteral("--ch=") + QString::number(ap.channel > 0 ? ap.channel : 6),
            QStringLiteral("--tx-gap-ms=30")
        };
        if (ap.secure) {
            QFile pf(QStringLiteral("/run/naomi-wifi.psk"));
            if (!pf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
                fail(ssid, "error");
                return;
            }
            pf.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
            pf.write(psk.toUtf8());
            pf.close();
            args << QStringLiteral("--psk-file=/run/naomi-wifi.psk");
        }
        auto *p = new QProcess(this);
        m_hi1102Wland = p;
        p->setProcessChannelMode(QProcess::MergedChannels);
        auto *timer = new QTimer(p);
        timer->setSingleShot(true);
        timer->setInterval(30000);
        connect(timer, &QTimer::timeout, p, [this, p, ssid] {
            if (m_hi1102Wland == p && !m_hi1102LinkUp) {
                qCWarning(lcWifi, "hi1102 connect timed out");
                stopHi1102Sta(m_radio);
                fail(ssid, "timeout");
            }
        });
        connect(p, &QProcess::readyReadStandardOutput, this, [this, p] {
            const QString chunk = QString::fromUtf8(p->readAllStandardOutput());
            if (!m_hi1102LinkUp && chunk.contains(QLatin1String("LINK_UP"))) {
                m_hi1102LinkUp = true;
                removeHi1102PskFile();
                startHi1102Dhcp();
            }
        });
        connect(p, &QProcess::finished, this, [this, p, timer, ssid](int, QProcess::ExitStatus) {
            timer->stop();
            removeHi1102PskFile();
            if (m_hi1102Wland == p)
                m_hi1102Wland = nullptr;
            p->deleteLater();
            const bool wasPending = (m_pendingSsid == ssid);
            m_hi1102LinkUp = false;
            m_hi1102ActiveSsid.clear();
            if (m_radio)
                set("State", "disconnected");
            else
                set("State", "off");
            set("Ssid", QString());
            set("Strength", 0);
            publishNetworks();
            if (wasPending)
                fail(ssid, "password");
        });
        connect(p, &QProcess::errorOccurred, this, [this, p, timer, ssid](QProcess::ProcessError e) {
            if (e != QProcess::FailedToStart)
                return;
            timer->stop();
            removeHi1102PskFile();
            if (m_hi1102Wland == p)
                m_hi1102Wland = nullptr;
            p->deleteLater();
            set("State", m_radio ? "disconnected" : "off");
            set("Ssid", QString());
            publishNetworks();
            fail(ssid, "error");
        });
        timer->start();
        qCInfo(lcWifi, "hi1102: connecting (secure=%d, ch=%d)", ap.secure ? 1 : 0, ap.channel);
        p->start(QStringLiteral("/usr/local/bin/cor-hi1102-wland"), args);
        return;
    }
    // точку доступа выбирает NetworkManager (самую сильную с этим именем): наш список может быть несвежим
    const QStringList known = m_known.value(ssid);
    const Ap ap = m_aps.value(ssid);
    if (m_dev.isEmpty() || (known.isEmpty() && !m_aps.contains(ssid))) {
        fail(ssid, "notfound");
        return;
    }
    m_pendingSsid = ssid;
    m_pendingNew.clear();
    qCInfo(lcWifi, "подключаюсь к %s (%s)", qPrintable(ssid),
           !known.isEmpty() && password.isEmpty() ? "сохранённая" : "новый пароль");
    if (!known.isEmpty() && password.isEmpty()) {
        callAsync(NM, NM_PATH, NM, "ActivateConnection", {path(known.first()), path(m_dev), path({})},
                  [this, ssid](const QDBusMessage &r) {
                      if (r.type() == QDBusMessage::ErrorMessage)
                          fail(ssid, "error");
                  });
        return;
    }
    if (ap.unsupported) {
        fail(ssid, "unsupported");
        return;
    }
    if (ap.secure && password.isEmpty()) {
        fail(ssid, "password");
        return;
    }
    const QStringList oldConns = known;
    NmSettings s;
    s["connection"] = QVariantMap{{"id", ssid}, {"type", "802-11-wireless"}};
    s["802-11-wireless"] = QVariantMap{{"ssid", ssid.toUtf8()}, {"mode", "infrastructure"}};
    if (ap.secure || !password.isEmpty())
        s["802-11-wireless-security"] = QVariantMap{{"key-mgmt", ap.sae ? "sae" : "wpa-psk"}, {"psk", password}};
    callAsync(NM, NM_PATH, NM, "AddAndActivateConnection", {QVariant::fromValue(s), path(m_dev), path({})},
              [this, ssid, oldConns](const QDBusMessage &r) {
                  if (r.type() == QDBusMessage::ErrorMessage) {
                      fail(ssid, "error");
                      return;
                  }
                  const QString added = plain(r.arguments().value(0)).toString();
                  if (m_pendingSsid == ssid)
                      m_pendingNew = added;
                  for (const QString &old : oldConns) {
                      if (old != added)
                          callAsync(NM, old, CONN_IFACE, "Delete", {});
                  }
              });
}

void Wifi::Disconnect()
{
    if (m_hi1102) {
        stopHi1102Sta(m_radio);
        set("State", m_radio ? "disconnected" : "off");
        set("Ssid", QString());
        set("Strength", 0);
        publishNetworks();
        return;
    }
    if (!m_dev.isEmpty())
        callAsync(NM, m_dev, DEV_IFACE, "Disconnect", {});
}

void Wifi::Forget(const QString &ssid)
{
    if (m_hi1102) {
        if (m_hi1102Saved.remove(ssid) > 0) {
            m_known.remove(ssid);
            saveHi1102Saved();
        }
        if (m_hi1102ActiveSsid == ssid)
            Disconnect();
        else
            publishNetworks();
        return;
    }
    for (const QString &conn : m_known.value(ssid))
        callAsync(NM, conn, CONN_IFACE, "Delete", {});
}

void Wifi::HoldAwake(bool on)
{
    const QString who = calledFromDBus() ? message().service() : QStringLiteral("naomid");
    if (on) {
        m_holders.insert(who);
        if (calledFromDBus() && !m_holdWatch.watchedServices().contains(who))
            m_holdWatch.addWatchedService(who);
    } else {
        m_holders.remove(who);
        m_holdWatch.removeWatchedService(who);
    }
    if (m_hi1102) {
        set("Awake", !m_holders.isEmpty());
        return;
    }
    applyPowerSave();
}

// Сбережение — через nl80211 (iw), как его ставит драйвер: настройка подключения в NetworkManager
// (802-11-wireless.powersave) применяется только с переподключением. Проверено 13 ноября 2026: пинг с
// телефона до роутера со сбережением — в среднем 18,5 мс (до 52), без него — 4 мс (до 9).
void Wifi::applyPowerSave()
{
    const bool awake = !m_holders.isEmpty();
    QString iw = QStandardPaths::findExecutable(QStringLiteral("iw"));
    if (iw.isEmpty()) {
        for (const char *candidate : {"/usr/sbin/iw", "/sbin/iw", "/usr/bin/iw"}) {
            if (QFileInfo(QLatin1String(candidate)).isExecutable()) {
                iw = QLatin1String(candidate);
                break;
            }
        }
    }
    if (iw.isEmpty()) {
        static bool warned = false;
        if (!warned) {
            warned = true;
            qCInfo(lcWifi, "iw не найден — пропуск переключения power_save");
        }
        return;
    }
    if (m_iw) {
        m_iwPending = true;
        return;
    }
    auto *p = new QProcess(this);
    m_iw = p;
    m_iwPending = false;
    auto handled = std::make_shared<bool>(false);
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(5000);
    auto finish = [this, p, handled, timer] {
        timer->stop();
        if (m_iw == p)
            m_iw = nullptr;
        p->deleteLater();
        if (m_iwPending) {
            m_iwPending = false;
            applyPowerSave();
        }
    };
    connect(timer, &QTimer::timeout, p, [p, handled, awake, finish] {
        if (*handled)
            return;
        *handled = true;
        qCWarning(lcWifi, "iw power_save %s timed out", awake ? "off" : "on");
        p->kill();
        finish();
    });
    connect(p, &QProcess::finished, this, [this, p, handled, awake, finish](int code, QProcess::ExitStatus status) {
        if (*handled)
            return;
        *handled = true;
        const QByteArray err = p->readAllStandardError();
        if (status != QProcess::NormalExit || code != 0) {
            qCWarning(lcWifi, "iw power_save %s: %s", awake ? "off" : "on", err.trimmed().constData());
        } else {
            if (awake != prop("Awake").toBool())
                qCInfo(lcWifi, "радио без сна: %s", awake ? "да" : "нет");
            set("Awake", awake);
        }
        finish();
    });
    connect(p, &QProcess::errorOccurred, this, [handled, finish](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart && !*handled) {
            *handled = true;
            finish();
        }
    });
    timer->start();
    p->start(iw, {"dev", wifiIface(), "set", "power_save", awake ? "off" : "on"});
}

// ---------- Native Mainline Hi1102 backend (zero NetworkManager) ----------

namespace {
const char HI1102_WIFI_STATE_FILE[] = "/var/lib/naomi/state/wifi.json";
const char HI1102_PSK_FILE[] = "/run/naomi-wifi.psk";
const char HI1102_FW_STAMP[] = "/run/hi1102_fw_ready";
} // namespace

void Wifi::startHi1102()
{
    loadHi1102Saved();
    m_hi1102FwReady = QFileInfo::exists(QLatin1String(HI1102_FW_STAMP))
                      || QFileInfo::exists(QStringLiteral("/sys/class/bluetooth/hci0"));
    m_radio = true;
    set("Enabled", true);
    set("State", "disconnected");
    set("Ssid", QString());
    set("Strength", 0);
    set("Awake", false);
    publishNetworks();
    qCInfo(lcWifi, "hi1102 mainline backend active (fw_ready=%d, saved=%lld)",
           m_hi1102FwReady ? 1 : 0, qlonglong(m_hi1102Saved.size()));
    QTimer::singleShot(2500, this, [this] {
        if (m_radio && !m_hi1102Wland)
            Scan();
    });
}

void Wifi::loadHi1102Saved()
{
    m_hi1102Saved.clear();
    m_known.clear();
    QFile f(QString::fromLatin1(HI1102_WIFI_STATE_FILE));
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject obj = QJsonDocument::fromJson(f.readAll()).object();
    for (auto it = obj.constBegin(); it != obj.constEnd(); ++it) {
        m_hi1102Saved.insert(it.key(), it.value().toString());
        m_known.insert(it.key(), {QStringLiteral("hi1102")});
    }
}

void Wifi::saveHi1102Saved()
{
    const QString path = QLatin1String(HI1102_WIFI_STATE_FILE);
    QDir().mkpath(QFileInfo(path).path());
    QJsonObject obj;
    for (auto it = m_hi1102Saved.cbegin(); it != m_hi1102Saved.cend(); ++it)
        obj.insert(it.key(), it.value());
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly)) {
        f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Compact));
        f.commit();
        QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    }
}

void Wifi::removeHi1102PskFile()
{
    QFile::remove(QLatin1String(HI1102_PSK_FILE));
}

void Wifi::ensureHi1102Fw(bool scanAfter)
{
    if (m_hi1102FwReady || QFileInfo::exists(QLatin1String(HI1102_FW_STAMP))
        || QFileInfo::exists(QStringLiteral("/sys/class/bluetooth/hci0"))) {
        m_hi1102FwReady = true;
        if (scanAfter && m_radio)
            startHi1102Scan();
        return;
    }
    if (m_hi1102Fw)
        return;
    auto *p = new QProcess(this);
    m_hi1102Fw = p;
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(15000);
    connect(timer, &QTimer::timeout, p, [p] { p->kill(); });
    connect(p, &QProcess::finished, this, [this, p, timer, scanAfter](int code, QProcess::ExitStatus st) {
        timer->stop();
        if (m_hi1102Fw == p)
            m_hi1102Fw = nullptr;
        p->deleteLater();
        if (st == QProcess::NormalExit && code == 0) {
            m_hi1102FwReady = true;
            QFile stamp(QString::fromLatin1(HI1102_FW_STAMP));
            if (stamp.open(QIODevice::WriteOnly))
                stamp.write("1\n");
            qCInfo(lcWifi, "hi1102 firmware ready");
            if (scanAfter && m_radio)
                startHi1102Scan();
        } else {
            qCWarning(lcWifi, "hi1102 firmware boot failed (code=%d)", code);
        }
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, timer](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        timer->stop();
        if (m_hi1102Fw == p)
            m_hi1102Fw = nullptr;
        p->deleteLater();
    });
    timer->start();
    p->start(QStringLiteral("/usr/local/bin/cor-hi1102-fw"),
             {QStringLiteral("--mode=boot"), QStringLiteral("--keep-bfgx"),
              QStringLiteral("/mnt/v_ro/firmware/bfgx_and_wifi_cfg")});
}

void Wifi::startHi1102Scan()
{
    if (m_hi1102Scan || !m_radio || m_hi1102Wland)
        return;
    auto *p = new QProcess(this);
    m_hi1102Scan = p;
    p->setProcessChannelMode(QProcess::MergedChannels);
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(20000);
    connect(timer, &QTimer::timeout, p, [p] { p->kill(); });
    connect(p, &QProcess::finished, this, [this, p, timer](int code, QProcess::ExitStatus st) {
        timer->stop();
        const QString out = QString::fromUtf8(p->readAllStandardOutput());
        if (m_hi1102Scan == p)
            m_hi1102Scan = nullptr;
        p->deleteLater();
        if (!m_radio)
            return;
        static const QRegularExpression reAp(
            QStringLiteral("^\\s*\\[AP\\]\\s+(?:2G|5G)\\s+ch=\\s*(\\d+)\\s+(-?\\d+)dBm\\s+(\\S+)\\s+([0-9a-fA-F:]{17})\\s+'(.*)'\\s*$"));
        QHash<QString, Ap> aps;
        for (const QString &line : out.split('\n')) {
            const auto m = reAp.match(line);
            if (!m.hasMatch())
                continue;
            const QString ssid = m.captured(5).trimmed();
            if (ssid.isEmpty())
                continue;
            const int ch = m.captured(1).toInt();
            const int dbm = m.captured(2).toInt();
            const QString sec = m.captured(3).toUpper();
            const QString bssid = m.captured(4).toLower();
            Ap a;
            a.channel = ch;
            a.bssid = bssid;
            a.strength = qBound(5, (dbm + 95) * 100 / 55, 100);
            a.secure = (sec != QLatin1String("OPEN"));
            a.unsupported = (sec == QLatin1String("WEP"));
            a.sae = sec.contains(QLatin1String("SAE"));
            if (!aps.contains(ssid) || aps[ssid].strength < a.strength)
                aps.insert(ssid, a);
        }
        if (!aps.isEmpty()) {
            m_aps = aps;
            publishNetworks();
        }
        qCInfo(lcWifi, "hi1102 scan finished (status=%d, code=%d, aps=%lld)",
               int(st), code, qlonglong(aps.size()));
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, timer](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        timer->stop();
        if (m_hi1102Scan == p)
            m_hi1102Scan = nullptr;
        p->deleteLater();
    });
    timer->start();
    p->start(QStringLiteral("/usr/local/bin/cor-hi1102-wifi"), {QStringLiteral("--mode=scan-5g-active")});
}

void Wifi::stopHi1102Sta(bool keepRadioOn)
{
    Q_UNUSED(keepRadioOn);
    removeHi1102PskFile();
    m_hi1102PendingPsk.clear();
    m_hi1102LinkUp = false;
    if (m_hi1102Dhcp) {
        QProcess *d = m_hi1102Dhcp;
        m_hi1102Dhcp = nullptr;
        d->kill();
        d->waitForFinished(1000);
        d->deleteLater();
    }
    if (m_hi1102Wland) {
        QProcess *w = m_hi1102Wland;
        m_hi1102Wland = nullptr;
        w->terminate();
        if (!w->waitForFinished(1500))
            w->kill();
        w->deleteLater();
    }
    if (QFileInfo::exists(QStringLiteral("/sys/class/net/wlan0"))) {
        QProcess::execute(QStringLiteral("ip"), {QStringLiteral("addr"), QStringLiteral("flush"), QStringLiteral("dev"), QStringLiteral("wlan0")});
    }
}

void Wifi::startHi1102Dhcp()
{
    if (m_hi1102Dhcp) {
        m_hi1102Dhcp->kill();
        m_hi1102Dhcp->deleteLater();
        m_hi1102Dhcp = nullptr;
    }
    QProcess::execute(QStringLiteral("ip"), {QStringLiteral("link"), QStringLiteral("set"), QStringLiteral("wlan0"), QStringLiteral("up")});
    const QString bb = QFileInfo::exists(QStringLiteral("/usr/local/bin/busybox-net"))
                           ? QStringLiteral("/usr/local/bin/busybox-net")
                           : QStringLiteral("/bin/udhcpc");
    QStringList args;
    if (bb.endsWith(QLatin1String("busybox-net")))
        args << QStringLiteral("udhcpc");
    args << QStringLiteral("-i") << QStringLiteral("wlan0")
         << QStringLiteral("-q") << QStringLiteral("-n");
    if (QFileInfo::exists(QStringLiteral("/usr/local/bin/naomi-udhcpc.script")))
        args << QStringLiteral("-s") << QStringLiteral("/usr/local/bin/naomi-udhcpc.script");

    auto *p = new QProcess(this);
    m_hi1102Dhcp = p;
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(15000);
    connect(timer, &QTimer::timeout, p, [p] { p->kill(); });
    const QString ssid = m_pendingSsid.isEmpty() ? m_hi1102ActiveSsid : m_pendingSsid;
    connect(p, &QProcess::finished, this, [this, p, timer, ssid](int code, QProcess::ExitStatus st) {
        timer->stop();
        if (m_hi1102Dhcp == p)
            m_hi1102Dhcp = nullptr;
        p->deleteLater();
        if (st == QProcess::NormalExit && code == 0 && m_hi1102Wland) {
            if (!ssid.isEmpty() && !m_hi1102PendingPsk.isEmpty()) {
                m_hi1102Saved.insert(ssid, m_hi1102PendingPsk);
                m_known.insert(ssid, {QStringLiteral("hi1102")});
                saveHi1102Saved();
            }
            m_hi1102PendingPsk.clear();
            m_pendingSsid.clear();
            set("State", "connected");
            set("Ssid", ssid);
            publishNetworks();
            qCInfo(lcWifi, "hi1102: connected with DHCP lease");
        } else {
            qCWarning(lcWifi, "hi1102: dhcp failed (code=%d)", code);
            stopHi1102Sta(m_radio);
            set("State", m_radio ? "disconnected" : "off");
            set("Ssid", QString());
            publishNetworks();
            fail(ssid, "timeout");
        }
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, timer, ssid](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        timer->stop();
        if (m_hi1102Dhcp == p)
            m_hi1102Dhcp = nullptr;
        p->deleteLater();
        fail(ssid, "error");
    });
    timer->start();
    p->start(bb, args);
}
