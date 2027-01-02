#include "cable.h"

#include <QFile>
#include <QLoggingCategory>
#include <QProcess>
#include <QSocketNotifier>

#include <memory>

#include <linux/netlink.h>
#include <linux/rtnetlink.h>
#include <sys/socket.h>
#include <unistd.h>

Q_LOGGING_CATEGORY(lcCable, "naomid.cable")

namespace {

const char IFACE[] = "usb0";                              // сеть по кабелю (device/naomi-usb, функция ncm.usb0)
const char GATEWAY[] = "/run/naomi-usb/gateway";          // адрес приставки, пока у неё аренда
const char OFF[] = "/run/naomi-usb/internet-off";         // интернет по кабелю выключен
const char TOOL[] = "/usr/local/sbin/naomi-usb";

QByteArray readFile(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed() : QByteArray();
}

// маршрут в интернет через кабель: строка usb0 с нулевыми назначением и маской в /proc/net/route (главная таблица)
bool defaultViaCable()
{
    const QList<QByteArray> lines = readFile("/proc/net/route").split('\n');
    for (const QByteArray &line : lines) {
        const QList<QByteArray> f = line.simplified().split(' ');
        if (f.size() >= 8 && f[0] == IFACE && f[1] == "00000000" && f[7] == "00000000")
            return true;
    }
    return false;
}

} // namespace

Cable::Cable(QObject *parent)
    : BusObject("/org/naomi/Phone/Cable", "org.naomi.Phone.Cable", parent)
{
    set("Dock", false);
    set("Enabled", true);
    set("Active", false);

    m_settle.setSingleShot(true);
    m_settle.setInterval(100);
    connect(&m_settle, &QTimer::timeout, this, &Cable::update);

    const bool hasCableHw = QFile::exists(QStringLiteral("/sys/class/net/%1").arg(IFACE))
                            || QFile::exists(QStringLiteral("/etc/naomi/dock"))
                            || QFile::exists(QLatin1String(TOOL));
    if (!hasCableHw) {
        qCInfo(lcCable, "usb0 dock not present — skipping netlink watcher");
        return;
    }

    m_netlink = socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC | SOCK_NONBLOCK, NETLINK_ROUTE);
    sockaddr_nl addr = {};
    addr.nl_family = AF_NETLINK;
    addr.nl_groups = RTMGRP_LINK | RTMGRP_IPV4_ROUTE;
    if (m_netlink < 0 || bind(m_netlink, reinterpret_cast<sockaddr *>(&addr), sizeof addr) < 0) {
        qCWarning(lcCable, "netlink не открыть — состояние кабеля только при вызовах");
        if (m_netlink >= 0)
            close(m_netlink);
        m_netlink = -1;
    } else {
        m_notifier = new QSocketNotifier(m_netlink, QSocketNotifier::Read, this);
        connect(m_notifier, &QSocketNotifier::activated, this, [this] {
            char buf[8192];
            for (;;) {
                const ssize_t n = recv(m_netlink, buf, sizeof buf, 0);
                if (n > 0)
                    continue;
                if (n < 0 && errno == EINTR)
                    continue;
                if (n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK)) {
                    if (m_notifier)
                        m_notifier->setEnabled(false);
                }
                break;
            }
            m_settle.start();
        });
    }
    update();
}

Cable::~Cable()
{
    if (m_notifier) {
        m_notifier->setEnabled(false);
        delete m_notifier;
        m_notifier = nullptr;
    }
    if (m_netlink >= 0) {
        close(m_netlink);
        m_netlink = -1;
    }
}

void Cable::update()
{
    const bool carrier = readFile(QStringLiteral("/sys/class/net/%1/carrier").arg(IFACE)) == "1";
    const bool dock = carrier && !readFile(GATEWAY).isEmpty();
    const bool enabled = !QFile::exists(OFF);
    const bool active = carrier && defaultViaCable();
    if (active != this->active())
        qCInfo(lcCable, "интернет — %s", active ? "по кабелю, через приставку" : "не по кабелю");
    set("Dock", dock);
    set("Enabled", enabled);
    set("Active", active);
}

void Cable::SetEnabled(bool on)
{
    if (m_proc) {
        m_pendingEnabled = on;
        return;
    }
    auto *p = new QProcess(this);
    m_proc = p;
    auto *timer = new QTimer(p);
    timer->setSingleShot(true);
    timer->setInterval(10000);
    connect(timer, &QTimer::timeout, p, [p] { p->kill(); });
    auto done = std::make_shared<bool>(false);
    auto finish = [this, p, timer, done] {
        timer->stop();
        if (m_proc == p)
            m_proc = nullptr;
        p->deleteLater();
        update();
        if (m_pendingEnabled.has_value()) {
            const bool next = *m_pendingEnabled;
            m_pendingEnabled.reset();
            SetEnabled(next);
        }
    };
    connect(p, &QProcess::finished, this, [done, finish] {
        if (*done)
            return;
        *done = true;
        finish();
    });
    connect(p, &QProcess::errorOccurred, this, [p, done, finish](QProcess::ProcessError err) {
        if (err == QProcess::FailedToStart && !*done) {
            *done = true;
            qCWarning(lcCable, "%s не запустился: %s", TOOL, qPrintable(p->errorString()));
            finish();
        }
    });
    timer->start();
    p->start(TOOL, {"internet", on ? "on" : "off"});
}
