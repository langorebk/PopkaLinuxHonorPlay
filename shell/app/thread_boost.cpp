#include "thread_boost.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFile>
#include <QPointer>
#include <QQuickWindow>
#include <QTimer>

#include <atomic>
#include <csignal>
#include <functional>
#include <sched.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace {

constexpr int kMax = 4;
std::atomic<int> g_tids[kMax];
std::atomic<bool> g_asked{false};
std::atomic<int> g_tidCount{0};

// SIGXCPU: какой-то поток с приоритетом занял процессор слишком надолго — снять приоритет со всех (понижать можно
// без прав). Только то, что разрешено в обработчике сигнала.
void demote(int)
{
    const int saved = errno;
    sched_param none{};
    for (auto &tid : g_tids)
        if (const int t = tid.load())
            syscall(SYS_sched_setscheduler, t, SCHED_OTHER, &none);   // в musl sched_setscheduler — заглушка
    errno = saved;
}

void realtimeAsync(QObject *ctx, int tid, const char *name, std::function<void(bool)> done = {})
{
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.naomi.Phone"),
                                                    QStringLiteral("/org/naomi/Phone/Perf"),
                                                    QStringLiteral("org.naomi.Phone.Perf"),
                                                    QStringLiteral("RealtimeThread"));
    m << tid;
    QDBusPendingCall call = QDBusConnection::systemBus().asyncCall(m, 1000);
    auto *watcher = new QDBusPendingCallWatcher(call, ctx);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, ctx, [watcher, tid, name, done] {
        QDBusPendingReply<bool> reply = *watcher;
        watcher->deleteLater();
        const bool ok = !reply.isError() && reply.value();
        if (!ok) {
            qWarning("naomi.boost: %s (поток %d) — приоритет не дан: %s", name, tid, qPrintable(reply.error().message()));
        } else {
            const int idx = g_tidCount.fetch_add(1);
            if (idx < kMax)
                g_tids[idx] = tid;
            qInfo("naomi.boost: %s (поток %d) — кадр экрану вне очереди", name, tid);
        }
        if (done)
            done(ok);
    });
}

void askAsync(QQuickWindow *window, int renderTid, std::function<void(bool)> onRenderDone)
{
    // служба (naomid) даёт приоритет только тому, кто сам ограничил себе непрерывную работу
    rlimit limit{150000, 200000};   // мкс: сигнал и предел
    if (setrlimit(RLIMIT_RTTIME, &limit) != 0) {
        qWarning("naomi.boost: RLIMIT_RTTIME не задан — без приоритета");
        if (onRenderDone)
            onRenderDone(true);
        return;
    }
    std::signal(SIGXCPU, demote);
    const bool isHwc = qEnvironmentVariable("QT_QPA_EGLFS_INTEGRATION") == QLatin1String("eglfs_naomi");
    realtimeAsync(window, renderTid, "поток отрисовки", [window, isHwc, onRenderDone](bool ok) {
        if (ok && !isHwc) {
            // читатель событий экрана (eglfs_kms) — skip generic QThread scan on eglfs_naomi
            const QDir tasks(QStringLiteral("/proc/self/task"));
            int left = kMax - 1;
            for (const QString &tid : tasks.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                if (left <= 0)
                    break;
                QFile comm(tasks.filePath(tid) + "/comm");
                if (comm.open(QIODevice::ReadOnly) && comm.readAll().trimmed() == "QThread") {
                    --left;
                    realtimeAsync(window, tid.toInt(), "читатель событий экрана");
                }
            }
        }
        if (onRenderDone)
            onRenderDone(ok);
    });
}

} // namespace

void boostDisplayThreads(QQuickWindow *window)
{
    QObject::connect(window, &QQuickWindow::frameSwapped, window, [window] {
        if (g_asked.exchange(true))
            return;
        const int tid = int(syscall(SYS_gettid));
        QMetaObject::invokeMethod(window, [window, tid] {
            askAsync(window, tid, [window, tid](bool ok) {
                if (ok)
                    return;
                QPointer<QDBusServiceWatcher> back = new QDBusServiceWatcher(QStringLiteral("org.naomi.Phone"), QDBusConnection::systemBus(),
                                                     QDBusServiceWatcher::WatchForRegistration, window);
                QObject::connect(back, &QDBusServiceWatcher::serviceRegistered, window, [window, back, tid] {
                    askAsync(window, tid, [back](bool ok2) {
                        if (ok2 && back)
                            back->deleteLater();
                    });
                });
            });
        }, Qt::QueuedConnection);
    }, Qt::DirectConnection);
}

// Главный поток оболочки пересылает касания программе. С обычным местом в очереди процессора его оттесняли потоки
// браузера (им поднят приоритет до nice −8, раздел 12): при листании по новому содержимому каждое восьмое касание
// ждало в оболочке дольше 3 мс (худшее 13) — страница под пальцем шла неровно (docs/SMOOTH.md, раздел 14).
// Здесь главному потоку — nice −10. Это очередь, а не мощность. SCHED_RESET_ON_FORK: программы и потоки, которые
// главный поток запустит, приоритет не наследуют. Право на −10 даёт naomid (Perf.HoldSmooth) чуть позже старта,
// поэтому две попытки. Выключить: NAOMI_NO_MAIN_BOOST=1
void boostMainThread(QObject *owner)
{
    if (qEnvironmentVariableIsSet("NAOMI_NO_MAIN_BOOST"))
        return;
    const int tid = int(syscall(SYS_gettid));
    auto raise = [tid] {
        if (getpriority(PRIO_PROCESS, id_t(tid)) <= -10)
            return;
        sched_param none{};
        syscall(SYS_sched_setscheduler, tid, SCHED_OTHER | SCHED_RESET_ON_FORK, &none);
        if (setpriority(PRIO_PROCESS, id_t(tid), -10) == 0)
            qInfo("naomi.boost: главный поток (поток %d) — касания программе вне очереди (nice -10)", tid);
    };
    QTimer::singleShot(1500, owner, raise);
    QTimer::singleShot(8000, owner, raise);
}
