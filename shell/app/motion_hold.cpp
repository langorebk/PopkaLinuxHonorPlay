#include "motion_hold.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusServiceWatcher>
#include <QPointer>
#include <QQuickWindow>

MotionHold::MotionHold(QObject *parent)
    : QObject(parent)
{
    m_timer.setInterval(250);
    connect(&m_timer, &QTimer::timeout, this, &MotionHold::tick);
    // служба перезапустилась — у новой нашей просьбы нет
    auto *back = new QDBusServiceWatcher(QStringLiteral("org.naomi.Phone"), QDBusConnection::systemBus(),
                                         QDBusServiceWatcher::WatchForRegistration, this);
    connect(back, &QDBusServiceWatcher::serviceRegistered, this, [this] {
        if (m_held)
            hold(true);
    });
}

void MotionHold::attach(QQuickWindow *window)
{
    QPointer<MotionHold> self(this);
    // поток отрисовки: только счёт; будим поток интерфейса один раз на начало движения
    connect(window, &QQuickWindow::frameSwapped, this, [self] {
        if (!self)
            return;
        self->m_frames.fetch_add(1, std::memory_order_relaxed);
        if (!self->m_moving.exchange(true))
            QMetaObject::invokeMethod(self, [self] {
                if (!self)
                    return;
                self->m_seen = self->m_frames.load();
                self->m_quiet = 0;
                self->hold(true);
                self->m_timer.start();
            }, Qt::QueuedConnection);
    }, Qt::DirectConnection);
}

void MotionHold::tick()
{
    const quint32 now = m_frames.load();
    // движение — хотя бы 4 кадра за четверть секунды; часы и редкие перерисовки не в счёт
    m_quiet = (now - m_seen >= 4) ? 0 : m_quiet + 1;
    m_seen = now;
    if (m_quiet < 2)
        return;
    m_timer.stop();
    hold(false);
    m_moving = false;
}

void MotionHold::hold(bool on)
{
    m_held = on;
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.naomi.Phone"),
                                                    QStringLiteral("/org/naomi/Phone/Perf"),
                                                    QStringLiteral("org.naomi.Phone.Perf"),
                                                    QStringLiteral("HoldAwake"));
    m << on;
    QDBusConnection::systemBus().asyncCall(m);
}
