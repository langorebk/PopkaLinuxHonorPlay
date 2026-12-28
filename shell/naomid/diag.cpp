#include "diag.h"

#include <QDBusConnectionInterface>
#include <QDir>
#include <QFile>
#include <QFileInfo>

#include <fcntl.h>
#include <unistd.h>

namespace {

const QString kInstance = QFileInfo::exists(QStringLiteral("/sys/kernel/tracing"))
    ? QStringLiteral("/sys/kernel/tracing/instances/naomi")
    : QStringLiteral("/sys/kernel/debug/tracing/instances/naomi");
const QString kOutDir = QStringLiteral("/run/naomi-diag");

// что записываем: смена потоков на ядрах, пробуждения, частоты и сон ядер, прерывания, кадры экрана, нагрев, очередь видеочипа
const char *const kEvents[] = {
    "sched/sched_switch", "sched/sched_wakeup", "sched/sched_wakeup_new", "sched/sched_migrate_task",
    "power/cpu_frequency", "power/cpu_idle", "power/devfreq_frequency",
    "irq/irq_handler_entry", "irq/irq_handler_exit", "irq/softirq_entry", "irq/softirq_exit",
    "drm/drm_vblank_event", "thermal/thermal_temperature", "thermal/cdev_update",
    // очередь видеочипа: кто дал задание, когда оно пошло в работу и когда готово (имена событий менялись между
    // версиями ядра — включается то, что есть)
    "drm_msm_gpu/msm_gpu_submit", "drm_msm_gpu/msm_gpu_submit_flush", "drm_msm_gpu/msm_gpu_submit_retired",
    "gpu_scheduler/drm_sched_job", "gpu_scheduler/drm_run_job", "gpu_scheduler/drm_sched_process_job",
    "gpu_scheduler/drm_sched_job_queue", "gpu_scheduler/drm_sched_job_run", "gpu_scheduler/drm_sched_job_done",
};

bool put(const QString &path, const QByteArray &value)
{
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Unbuffered))
        return false;
    return file.write(value) == value.size();
}

} // namespace

Diag::Diag(QObject *parent)
    : BusObject("/org/naomi/Phone/Diag", "org.naomi.Phone.Diag", parent)
{
    set("Recording", false);
    cleanup();   // служба могла упасть посреди записи
    m_limit.setSingleShot(true);
    connect(&m_limit, &QTimer::timeout, this, [this] { halt(); });
}

Diag::~Diag()
{
    cleanup();
}

bool Diag::Start(int seconds)
{
    if (recording() || seconds < 1 || seconds > 60)
        return false;
    cleanup();
    if (!QDir().mkpath(kInstance)) {
        qWarning("naomid: запись ядра: не создать %s", qPrintable(kInstance));
        return false;
    }
    put(kInstance + "/trace_clock", "mono");          // те же часы, что у счёта кадров оболочки
    put(kInstance + "/buffer_size_kb", "8192");       // на каждое ядро процессора
    put(kInstance + "/options/record-tgid", "1");
    int enabled = 0;
    for (const char *event : kEvents)
        enabled += put(kInstance + "/events/" + QLatin1String(event) + "/enable", "1");
    if (!enabled || !put(kInstance + "/tracing_on", "1")) {
        cleanup();
        return false;
    }
    auto *iface = bus().interface();
    m_uid = (calledFromDBus() && iface) ? iface->serviceUid(message().service()).value() : 0;
    m_limit.start(seconds * 1000);
    set("Recording", true);
    qInfo("naomid: запись ядра начата на %d с (событий включено: %d)", seconds, enabled);
    return true;
}

void Diag::halt()
{
    if (!recording())
        return;
    put(kInstance + "/tracing_on", "0");
    m_limit.stop();
    set("Recording", false);
}

QString Diag::Stop()
{
    if (!QFile::exists(kInstance + "/trace"))
        return {};
    halt();
    QDir().mkpath(kOutDir);
    const QString path = kOutDir + "/trace.txt";
    QFile::remove(path);
    QFile in(kInstance + "/trace"), out;
    const int fd = ::open(QFile::encodeName(path).constData(), O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600);
    if (fd >= 0 && ::fchown(fd, m_uid, 0) != 0)
        qWarning("naomid: запись ядра: не передать файл зовущему");
    bool ok = fd >= 0 && in.open(QIODevice::ReadOnly)
              && out.open(fd, QIODevice::WriteOnly, QFileDevice::AutoCloseHandle);
    if (fd >= 0 && !out.isOpen())
        ::close(fd);
    while (ok) {
        const QByteArray chunk = in.read(1 << 20);
        if (chunk.isEmpty())
            break;
        ok = out.write(chunk) == chunk.size();
    }
    in.close();
    out.close();
    cleanup();
    if (!ok) {
        QFile::remove(path);
        return {};
    }
    qInfo("naomid: запись ядра сохранена: %s (%lld КБ)", qPrintable(path), QFileInfo(path).size() / 1024);
    return path;
}

void Diag::cleanup()
{
    if (!QFile::exists(kInstance))
        return;
    put(kInstance + "/tracing_on", "0");
    m_limit.stop();
    set("Recording", false);
    rmdir(qPrintable(kInstance));   // вместе с экземпляром ядро выключает его события
}
