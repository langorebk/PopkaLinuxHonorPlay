#include "system.h"

#include <QDir>
#include <QFile>
#include <QLoggingCategory>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

#include <atomic>
#include <linux/reboot.h>
#include <sys/syscall.h>
#include <unistd.h>

Q_LOGGING_CATEGORY(lcSystem, "naomid.system")

namespace {
std::atomic<bool> g_powerBusy{false};

bool dispatchNonSystemd(const QString &systemctlArg, const char *fallbackCmd)
{
    const QString helper = QStringLiteral("/usr/local/bin/naomi-poweroff");
    if (QFile::exists(helper)) {
        if (QProcess::startDetached(QStringLiteral("setsid"), {helper, systemctlArg}, QStringLiteral("/"))) {
            qCInfo(lcSystem, "power action '%s' dispatched via naomi-poweroff", qPrintable(systemctlArg));
            return true;
        }
        if (QProcess::startDetached(helper, {systemctlArg}, QStringLiteral("/"))) {
            qCInfo(lcSystem, "power action '%s' dispatched via naomi-poweroff", qPrintable(systemctlArg));
            return true;
        }
    }
    ::sync();
    if (systemctlArg == QLatin1String("bootloader")) {
        if (::syscall(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2,
                      LINUX_REBOOT_CMD_RESTART2, "bootloader") == 0)
            return true;
        qCWarning(lcSystem, "SYS_reboot(bootloader) failed — refusing normal reboot fallback");
        return false;
    }
    const QString bb = QStandardPaths::findExecutable(QStringLiteral("busybox"));
    if (!bb.isEmpty() && QProcess::startDetached(bb, {QString::fromLatin1(fallbackCmd), QStringLiteral("-f")}, QStringLiteral("/"))) {
        qCInfo(lcSystem, "power action '%s' dispatched via busybox %s -f", qPrintable(systemctlArg), fallbackCmd);
        return true;
    }
    return false;
}

bool tryPower(const QString &systemctlArg, const QStringList &sysArgs, const char *fallbackCmd)
{
    bool expected = false;
    if (!g_powerBusy.compare_exchange_strong(expected, true))
        return false;
    if (QDir(QStringLiteral("/run/systemd/system")).exists()) {
        const QString sc = QStandardPaths::findExecutable(QStringLiteral("systemctl"));
        if (!sc.isEmpty()) {
            auto *proc = new QProcess();
            auto done = std::make_shared<bool>(false);
            auto *timer = new QTimer(proc);
            timer->setSingleShot(true);
            timer->setInterval(8000);
            auto fallback = [proc, done, timer, systemctlArg, fallbackCmd] {
                if (*done)
                    return;
                *done = true;
                timer->stop();
                proc->kill();
                proc->deleteLater();
                if (!dispatchNonSystemd(systemctlArg, fallbackCmd))
                    g_powerBusy = false;
            };
            QObject::connect(timer, &QTimer::timeout, proc, [systemctlArg, fallback] {
                qCWarning(lcSystem, "systemctl '%s' timed out, trying fallback", qPrintable(systemctlArg));
                fallback();
            });
            QObject::connect(proc, &QProcess::finished, proc, [proc, done, timer, systemctlArg, fallback](int code, QProcess::ExitStatus st) {
                if (*done)
                    return;
                if (st == QProcess::NormalExit && code == 0) {
                    *done = true;
                    timer->stop();
                    proc->deleteLater();
                    QTimer::singleShot(15000, [] { g_powerBusy = false; });
                    return;
                }
                qCWarning(lcSystem, "systemctl '%s' exited %d, trying fallback", qPrintable(systemctlArg), code);
                fallback();
            });
            QObject::connect(proc, &QProcess::errorOccurred, proc, [systemctlArg, fallback](QProcess::ProcessError e) {
                if (e == QProcess::FailedToStart) {
                    qCWarning(lcSystem, "systemctl '%s' failed to start, trying fallback", qPrintable(systemctlArg));
                    fallback();
                }
            });
            timer->start();
            proc->start(sc, sysArgs);
            return true;
        }
    }
    if (dispatchNonSystemd(systemctlArg, fallbackCmd))
        return true;
    g_powerBusy = false;
    qCWarning(lcSystem, "power action '%s' failed: no working systemctl/reboot", qPrintable(systemctlArg));
    return false;
}
} // namespace

System::System(QObject *parent)
    : BusObject("/org/naomi/Phone/System", "org.naomi.Phone.System", parent)
{
}

void System::Reboot()
{
    qCInfo(lcSystem, "перезагрузка телефона — просьба с шины");
    tryPower(QStringLiteral("reboot"), {QStringLiteral("reboot")}, "reboot");
}

void System::RebootBootloader()
{
    qCInfo(lcSystem, "перезагрузка в загрузчик (FASTBOOT MODE) — просьба с шины");
    tryPower(QStringLiteral("bootloader"), {QStringLiteral("reboot"), QStringLiteral("--reboot-argument=bootloader")}, "reboot");
}

void System::PowerOff()
{
    qCInfo(lcSystem, "выключение телефона — просьба с шины");
    tryPower(QStringLiteral("poweroff"), {QStringLiteral("poweroff")}, "poweroff");
}
