#include "system_stats.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QScreen>
#include <QTextStream>
#include <QTimer>
#include <qpa/qplatformscreen.h>

#include <arpa/inet.h>
#include <ifaddrs.h>
#include <netinet/in.h>
#include <sys/utsname.h>
#include <memory>
#include <thread>

namespace {

QString readAll(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromLatin1(f.readAll()) : QString();
}

// вид сети по имени интерфейса: wlan — Wi-Fi, usb/rndis — кабель разработчика, rmnet — мобильная
QString kindOf(const QString &iface)
{
    if (iface.startsWith("wlan") || iface.startsWith("wld"))
        return "wifi";
    if (iface.startsWith("usb") || iface.startsWith("rndis"))
        return "cable";
    if (iface.startsWith("rmnet"))
        return "mobile";
    return {};
}

// значение из файла вида «КЛЮЧ="значение"» (/etc/os-release)
QString osValue(const QString &text, const QString &key)
{
    for (const QString &line : text.split('\n'))
        if (line.startsWith(key + '='))
            return line.mid(key.size() + 1).remove('"').trimmed();
    return {};
}

// датчики тепла ядра: имя (type) → °C; у ядра — тысячные доли градуса
QHash<QString, double> thermalZones()
{
    QHash<QString, double> zones;
    const QDir dir("/sys/class/thermal");
    for (const QString &z : dir.entryList({"thermal_zone*"}, QDir::Dirs)) {
        const QString type = readAll(dir.filePath(z + "/type")).trimmed();
        if (type.isEmpty())
            continue;
        bool ok = false;
        double t = readAll(dir.filePath(z + "/temp")).trimmed().toDouble(&ok);
        if (ok) {
            if (qAbs(t) >= 200.0)
                t /= 1000.0;
            zones.insert(type, qMax(zones.value(type, -1000.0), t));
        }
    }
    return zones;
}

// батарея — первый источник питания типа Battery (у Nothing Phone 1 — qcom-battmgr-bat)
QVariantMap battery()
{
    QVariantMap b{{"present", false}};
    const QDir dir("/sys/class/power_supply");
    for (const QString &name : dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString at = dir.filePath(name) + '/';
        if (readAll(at + "type").trimmed() != "Battery")
            continue;
        const QString status = readAll(at + "status").trimmed();
        b["present"] = true;
        b["percent"] = readAll(at + "capacity").trimmed().toInt();
        b["status"] = status == "Charging" ? "charging" : status == "Discharging" ? "discharging"
                    : status == "Full" ? "full" : "idle";
#ifdef NAOMI_DEVICE_COR_L29
        b["currentMa"] = qRound(readAll(at + "current_now").trimmed().toDouble());   // Kirin 970: уже в мА
#else
        b["currentMa"] = qRound(readAll(at + "current_now").trimmed().toDouble() / 1000.0);   // у ядра — мкА; + заряд, − разряд
#endif
        b["volts"] = readAll(at + "voltage_now").trimmed().toDouble() / 1e6;                         // мкВ
        b["tempC"] = readAll(at + "temp").trimmed().toDouble() / 10.0;                               // десятые °C
        b["cycles"] = readAll(at + "cycle_count").trimmed().toInt();
        break;
    }
    return b;
}

} // namespace

// Сети — у служб системы, отдельными процессами: ответ nmcli и mmcli ждать в потоке интерфейса нельзя (десятки мс).
// Wi-Fi: строка подключённой сети «*:имя:сила»; сотовая: «ключ : значение» по модему (-K)
void SystemStats::askNetworks()
{
    if (m_asking)
        return;
    // Skip NetworkManager/ModemManager CLI forks on Mainline Hi1102 devices when those daemons are absent.
    if (QFileInfo::exists(QStringLiteral("/dev/cor_hi1102"))
        && !QFileInfo::exists(QStringLiteral("/run/NetworkManager/NetworkManager.pid")))
        return;
    m_asking = true;
    auto pending = std::make_shared<int>(2);
    auto doneOne = [this, pending] {
        if (--(*pending) <= 0)
            m_asking = false;
    };
    auto *nm = new QProcess(this);
    auto nmHandled = std::make_shared<bool>(false);
    auto *nmTimer = new QTimer(nm);
    nmTimer->setSingleShot(true);
    nmTimer->setInterval(5000);
    connect(nmTimer, &QTimer::timeout, nm, [nm] { nm->kill(); });
    connect(nm, &QProcess::finished, this, [this, nm, nmTimer, nmHandled, doneOne] {
        nmTimer->stop();
        if (!*nmHandled) {
            *nmHandled = true;
            QVariantMap wifi{{"ssid", QString()}, {"signal", 0}};
            for (const QString &line : QString::fromUtf8(nm->readAllStandardOutput()).split('\n'))
                if (line.startsWith("*:")) {
                    const int last = line.lastIndexOf(':');
                    wifi["ssid"] = line.mid(2, last - 2).replace("\\:", ":");
                    wifi["signal"] = line.mid(last + 1).toInt();
                }
            m_wifi = wifi;
            doneOne();
        }
        nm->deleteLater();
    });
    connect(nm, &QProcess::errorOccurred, this, [nm, nmTimer, nmHandled, doneOne](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart || *nmHandled)
            return;
        *nmHandled = true;
        nmTimer->stop();
        doneOne();
        nm->deleteLater();
    });
    nmTimer->start();
    nm->start("nmcli", {"-t", "-f", "IN-USE,SSID,SIGNAL", "device", "wifi", "list", "--rescan", "no"});

    auto *mm = new QProcess(this);
    auto mmHandled = std::make_shared<bool>(false);
    auto *mmTimer = new QTimer(mm);
    mmTimer->setSingleShot(true);
    mmTimer->setInterval(5000);
    connect(mmTimer, &QTimer::timeout, mm, [mm] { mm->kill(); });
    connect(mm, &QProcess::finished, this, [this, mm, mmTimer, mmHandled, doneOne] {
        mmTimer->stop();
        if (!*mmHandled) {
            *mmHandled = true;
            QHash<QString, QString> kv;
            for (const QString &line : QString::fromUtf8(mm->readAllStandardOutput()).split('\n')) {
                const int colon = line.indexOf(':');
                if (colon > 0)
                    kv.insert(line.left(colon).trimmed(), line.mid(colon + 1).trimmed());
            }
            const QString state = kv.value("modem.generic.state");
            const QString failed = kv.value("modem.generic.state-failed-reason");
            QVariantMap cell;
            cell["state"] = kv.isEmpty() ? "unknown"
                          : failed == "sim-missing" ? "nosim"
                          : state == "registered" || state == "connected" || state == "connecting" ? "registered"
                          : state == "searching" || state == "enabled" ? "searching"
                          : state == "disabled" || state == "locked" || state == "failed" ? "off" : "unknown";
            const QString op = kv.value("modem.3gpp.operator-name");
            cell["operator"] = op == "--" ? QString() : op;
            cell["signal"] = kv.value("modem.generic.signal-quality.value").toInt();
            m_cell = cell;
            doneOne();
        }
        mm->deleteLater();
    });
    connect(mm, &QProcess::errorOccurred, this, [mm, mmTimer, mmHandled, doneOne](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart || *mmHandled)
            return;
        *mmHandled = true;
        mmTimer->stop();
        doneOne();
        mm->deleteLater();
    });
    mmTimer->start();
    mm->start("mmcli", {"-m", "any", "-K"});
}

SystemStats::SystemStats(QObject *parent)
    : QObject(parent)
    , m_state(std::make_shared<SampleState>())
    , m_guard(std::make_shared<CallbackGuard>())
{
    m_guard->target = this;
}

SystemStats::~SystemStats()
{
    std::lock_guard<std::mutex> lock(m_guard->mutex);
    m_guard->target = nullptr;
}

void SystemStats::refresh()
{
    if (m_sampling.exchange(true))
        return;
    // экран — у Qt, сети — ответы nmcli и mmcli: берём в потоке интерфейса, остальное читает фоновый поток
    QVariantMap screen;
    // Пиксели — у драйвера экрана: размер QScreen в точках округлён (393 × 873 точки при плотности 2,75 —
    // 1081 × 2401 пиксель)
    if (const QScreen *scr = QGuiApplication::primaryScreen()) {
        const QSize px = scr->handle() ? scr->handle()->geometry().size() : scr->size() * scr->devicePixelRatio();
        screen = QVariantMap{{"width", px.width()}, {"height", px.height()}, {"hz", scr->refreshRate()}};
    }
    askNetworks();   // ответ — к следующему замеру
    auto state = m_state;
    auto guard = m_guard;
    std::thread([state, guard, screen, wifi = m_wifi, cell = m_cell] {
        const QVariantMap data = sampleState(*state, screen, wifi, cell);
        std::lock_guard<std::mutex> lock(guard->mutex);
        if (!guard->target)
            return;
        SystemStats *target = guard->target;
        QMetaObject::invokeMethod(target, [target, guard, data] {
            {
                std::lock_guard<std::mutex> inner(guard->mutex);
                if (!guard->target)
                    return;
            }
            target->m_sampling = false;
            emit target->sampled(data);
        }, Qt::QueuedConnection);
    }).detach();
}

QVariantMap SystemStats::sampleState(SampleState &st, const QVariantMap &screen, const QVariantMap &wifi, const QVariantMap &cell)
{
    QVariantMap out;

    // что это за телефон и система — не меняется, читается один раз
    if (st.staticInfo.isEmpty()) {
#ifdef NAOMI_DEVICE_COR_L29
        st.staticInfo["model"] = QStringLiteral("Honor Play");
        st.staticInfo["soc"] = QStringLiteral("COR-L29 · HiSilicon Kirin 970");
#else
        st.staticInfo["model"] = readAll("/sys/firmware/devicetree/base/model").remove(QChar(0)).trimmed();
        st.staticInfo["soc"] = (readAll("/sys/devices/soc0/family").trimmed() + ' '
                                + readAll("/sys/devices/soc0/machine").trimmed()).trimmed();
#endif
        st.staticInfo["os"] = osValue(readAll("/etc/os-release"), "PRETTY_NAME");
        if (st.staticInfo["os"].toString().isEmpty())
            st.staticInfo["os"] = QStringLiteral("Debian / Naomi Mainline 6.12");
        utsname u{};
        st.staticInfo["kernel"] = uname(&u) == 0 ? QString::fromLatin1(u.release) : QString();
    }
    out = st.staticInfo;
    if (QFileInfo::exists(QStringLiteral("/sys/kernel/cor_sensorhub/regs")))
        out["sensorhub"] = QStringLiteral("IOMCU live (ao_ipc)");

    out["battery"] = battery();
    // тепло: процессор — самое горячее ядро (cpuN-thermal), корпус — датчик под экраном (sdm-skin-thermal)
    double cpuC = -1, skinC = -1;
    const QHash<QString, double> zones = thermalZones();
    for (auto it = zones.cbegin(); it != zones.cend(); ++it) {
#ifdef NAOMI_DEVICE_COR_L29
        if (it.key() == "soc_thermal" || it.key() == "cluster0" || it.key() == "cluster1")
            cpuC = qMax(cpuC, it.value());
        else if (it.key() == "shell_frame")
            skinC = it.value();
#else
        if (QRegularExpression("^cpu\\d+-thermal$").match(it.key()).hasMatch())
            cpuC = qMax(cpuC, it.value());
        else if (it.key() == "sdm-skin-thermal")
            skinC = it.value();
#endif
    }
    out["cpuC"] = cpuC;
    out["skinC"] = skinC;

    out["screen"] = screen;
    out["wifi"] = wifi;
    out["cell"] = cell;

    // память: занято = всего − доступно (MemAvailable — то, что ядро отдаст без подкачки)
    quint64 total = 0, avail = 0;
    for (const QString &line : readAll("/proc/meminfo").split('\n')) {
        const QStringList f = line.split(QRegularExpression("\\s+"), Qt::SkipEmptyParts);
        if (f.size() >= 2 && f[0] == "MemTotal:")
            total = f[1].toULongLong() * 1024;
        else if (f.size() >= 2 && f[0] == "MemAvailable:")
            avail = f[1].toULongLong() * 1024;
    }
    out["memTotal"] = double(total);
    out["memUsed"] = double(total > avail ? total - avail : 0);

    // процессор: доля не-простоя (всё, кроме idle и iowait) за время с прошлого замера
    const QStringList cpu = readAll("/proc/stat").section('\n', 0, 0).split(' ', Qt::SkipEmptyParts);
    quint64 all = 0, idle = 0;
    for (int i = 1; i < cpu.size(); ++i) {
        const quint64 v = cpu[i].toULongLong();
        all += v;
        if (i == 4 || i == 5)
            idle += v;
    }
    const quint64 busy = all >= idle ? all - idle : 0;
    const double load = (st.cpuAll && all > st.cpuAll && busy >= st.cpuBusy)
                      ? qBound(0.0, 100.0 * double(busy - st.cpuBusy) / double(all - st.cpuAll), 100.0)
                      : -1.0;
    out["cpuLoad"] = load;
    st.cpuBusy = busy;
    st.cpuAll = all;
    static int s_cores = 0;
    if (s_cores == 0) {
        static const QRegularExpression reCore("^cpu\\d+ ");
        for (const QString &line : readAll("/proc/stat").split('\n'))
            s_cores += reCore.match(line).hasMatch();
    }
    out["cores"] = s_cores;

    // частоты: кластер — каталог policyN (у Nothing Phone 1: 0 — четыре малых ядра, 4 — три больших, 7 — главное)
    QVariantList freqs;
    const QDir pol("/sys/devices/system/cpu/cpufreq");
    QStringList names = pol.entryList({"policy*"}, QDir::Dirs);
    std::sort(names.begin(), names.end(), [](const QString &a, const QString &b) { return a.mid(6).toInt() < b.mid(6).toInt(); });
    for (const QString &p : names)
        freqs << readAll(pol.filePath(p + "/scaling_cur_freq")).trimmed().toDouble() / 1e6;
    out["freqs"] = freqs;

    // видеочип: текущая частота (devfreq, устройство …gpu), МГц
    double gpuMhz = 0;
    const QDir devfreq("/sys/class/devfreq");
    for (const QString &d : devfreq.entryList({"*gpu*"}, QDir::Dirs))
        gpuMhz = readAll(devfreq.filePath(d + "/cur_freq")).trimmed().toDouble() / 1e6;
    out["gpuMhz"] = gpuMhz;

    // адреса IPv4 по интерфейсам
    QVariantList nets;
    ifaddrs *list = nullptr;
    if (getifaddrs(&list) == 0) {
        for (ifaddrs *a = list; a; a = a->ifa_next) {
            if (!a->ifa_addr || a->ifa_addr->sa_family != AF_INET)
                continue;
            const QString iface = QString::fromLatin1(a->ifa_name);
            const QString kind = kindOf(iface);
            if (kind.isEmpty())
                continue;
            char buf[INET_ADDRSTRLEN] = {};
            inet_ntop(AF_INET, &reinterpret_cast<sockaddr_in *>(a->ifa_addr)->sin_addr, buf, sizeof buf);
            nets << QVariantMap{{"kind", kind}, {"iface", iface}, {"ip", QString::fromLatin1(buf)}};
        }
        freeifaddrs(list);
    }
    out["nets"] = nets;

    // трафик: байты всех внешних интерфейсов (Wi-Fi, кабель, мобильная) за время с прошлого замера
    quint64 rx = 0, tx = 0;
    for (const QString &line : readAll("/proc/net/dev").split('\n')) {
        const int colon = line.indexOf(':');
        if (colon < 0)
            continue;
        const QString iface = line.left(colon).trimmed();
        if (kindOf(iface).isEmpty() || iface.startsWith("r_"))
            continue;
        const QStringList f = line.mid(colon + 1).split(' ', Qt::SkipEmptyParts);
        if (f.size() >= 9) {
            rx += f[0].toULongLong();
            tx += f[8].toULongLong();
        }
    }
    const qint64 ms = st.since.isValid() ? st.since.restart() : (st.since.start(), 0);
    out["rxRate"] = ms > 0 && rx >= st.rx ? (rx - st.rx) * 1000.0 / ms : -1.0;
    out["txRate"] = ms > 0 && tx >= st.tx ? (tx - st.tx) * 1000.0 / ms : -1.0;
    st.rx = rx;
    st.tx = tx;
    return out;
}
