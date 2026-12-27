#include "system.h"

#include <QDir>
#include <QLoggingCategory>
#include <QProcess>
#include <QStandardPaths>

#include <atomic>
#include <unistd.h>

Q_LOGGING_CATEGORY(lcSystem, "naomid.system")

namespace {
std::atomic<bool> g_powerBusy{false};

bool tryPower(const QString &systemctlArg, const QStringList &sysArgs, const char *fallbackCmd)
{
    bool expected = false;
    if (!g_powerBusy.compare_exchange_strong(expected, true))
        return false;
    if (QDir(QStringLiteral("/run/systemd/system")).exists()) {
        const QString sc = QStandardPaths::findExecutable(QStringLiteral("systemctl"));
        if (!sc.isEmpty()) {
            auto *proc = new QProcess();
            QObject::connect(proc, &QProcess::finished, [proc, systemctlArg, fallbackCmd](int code, QProcess::ExitStatus st) {
                proc->deleteLater();
                if (st == QProcess::NormalExit && code == 0)
                    return;
                qCWarning(lcSystem, "systemctl '%s' exited %d, trying busybox fallback", qPrintable(systemctlArg), code);
                ::sync();
                const QString bb = QStandardPaths::findExecutable(QStringLiteral("busybox"));
                if (!bb.isEmpty() && QProcess::startDetached(bb, {QString::fromLatin1(fallbackCmd), QStringLiteral("-f")}, QStringLiteral("/")))
                    return;
                g_powerBusy = false;
            });
            QObject::connect(proc, &QProcess::errorOccurred, [proc](QProcess::ProcessError e) {
                if (e == QProcess::FailedToStart) {
                    proc->deleteLater();
                    g_powerBusy = false;
                }
            });
            proc->start(sc, sysArgs);
            return true;
        }
    }
    // Non-systemd Halium chroot fallback: sync filesystems cleanly first
    ::sync();
    const QString bb = QStandardPaths::findExecutable(QStringLiteral("busybox"));
    if (!bb.isEmpty() && QProcess::startDetached(bb, {QString::fromLatin1(fallbackCmd), QStringLiteral("-f")}, QStringLiteral("/"))) {
        qCInfo(lcSystem, "power action '%s' dispatched via busybox %s -f", qPrintable(systemctlArg), fallbackCmd);
        return true;
    }
    g_powerBusy = false;
    qCWarning(lcSystem, "power action '%s' failed: no working systemctl/busybox", qPrintable(systemctlArg));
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
