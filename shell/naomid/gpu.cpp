#include "gpu.h"
#include "device_profile.h"

#include <QDir>
#include <QFile>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(lcGpu, "naomid.gpu")

namespace {

QString detectGpuDir(const DeviceProfile *profile)
{
    if (profile && !profile->gpuDevfreqPath().isEmpty() && QDir(profile->gpuDevfreqPath()).exists())
        return profile->gpuDevfreqPath().endsWith('/') ? profile->gpuDevfreqPath() : profile->gpuDevfreqPath() + '/';
    for (const char *cand : {"/sys/class/devfreq/3d00000.gpu/", "/sys/class/devfreq/gpufreq/"}) {
        if (QDir(QLatin1String(cand)).exists())
            return QLatin1String(cand);
    }
    return {};
}

// самая низкая и самая высокая ступени
QPair<qint64, qint64> range(const QString &dir)
{
    if (dir.isEmpty())
        return {-1, -1};
    QFile f(dir + QLatin1String("available_frequencies"));
    qint64 lo = -1, hi = -1;
    if (f.open(QIODevice::ReadOnly))
        for (const QByteArray &v : f.readAll().simplified().split(' ')) {
            const qint64 hz = v.toLongLong();
            if (hz > 0) {
                lo = lo < 0 ? hz : qMin(lo, hz);
                hi = qMax(hi, hz);
            }
        }
    return {lo, hi};
}

} // namespace

Gpu::Gpu(const DeviceProfile *profile, QObject *parent)
    : BusObject("/org/naomi/Phone/Gpu", "org.naomi.Phone.Gpu", parent)
{
    m_dir = detectGpuDir(profile);
    if (profile && profile->gpuFastHz() > 0)
        m_fastHz = profile->gpuFastHz();
    set("Fast", false);
    // «свой» уровень — не то, что стоит сейчас (служба могла упасть, держа границу), а самый низкий
    const auto r = range(m_dir);
    m_lowest = r.first;
    m_highest = r.second;
    m_watch.setConnection(bus());
    m_watch.setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(&m_watch, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &who) {
        m_watch.removeWatchedService(who);
        if (m_holders.remove(who)) {
            qCInfo(lcGpu, "видеочип: %s ушёл с шины — отпускаю", qPrintable(who));
            apply();
        }
    });
    apply();
}

Gpu::~Gpu()
{
    m_holders.clear();
    m_top = false;
    apply();
}

void Gpu::HoldFast(bool on)
{
    const QString who = calledFromDBus() ? message().service() : QStringLiteral("naomid");
    if (on) {
        m_holders.insert(who);
        if (calledFromDBus() && !who.isEmpty() && !m_watch.watchedServices().contains(who))
            m_watch.addWatchedService(who);
    } else {
        m_holders.remove(who);
        if (!who.isEmpty() && m_watch.watchedServices().contains(who))
            m_watch.removeWatchedService(who);
    }
    apply();
}

void Gpu::holdTop(bool on)
{
    if (on == m_top)
        return;
    m_top = on;
    apply();
}

void Gpu::apply()
{
    const bool fast = m_top || !m_holders.isEmpty();
    if (m_lowest < 0 || m_dir.isEmpty())
        return;
    const qint64 hz = m_top ? m_highest : fast ? qMin(m_fastHz, m_highest) : m_lowest;
    QFile f(m_dir + QLatin1String("min_freq"));
    const QByteArray data = QByteArray::number(hz);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Unbuffered) || f.write(data) != data.size()) {
        qCWarning(lcGpu, "видеочип: min_freq %lld не записан: %s", hz, qPrintable(f.errorString()));
        return;
    }
    if (fast != prop("Fast").toBool() || m_top != m_topSet)
        qCInfo(lcGpu, "видеочип: не ниже %lld МГц%s", hz / 1000000, fast ? "" : " (своё)");
    m_topSet = m_top;
    set("Fast", fast);
}
