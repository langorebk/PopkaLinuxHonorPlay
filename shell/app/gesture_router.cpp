#include "gesture_router.h"

#include <QCoreApplication>
#include <QInputDevice>
#include <QPointingDevice>
#include <QQuickWindow>
#include <QTouchEvent>
#include <QtMath>

namespace {
constexpr qreal kLeftRightEdgeDp = 26.0;
constexpr qreal kBottomEdgeDp = 34.0;
constexpr qreal kTopFullEdgeDp = 28.0;
constexpr qreal kLockDistDp = 8.0;
constexpr qreal kHoldMinDyDp = -36.0;
constexpr qreal kHoldMaxVyDpS = 65.0;
constexpr int kHoldMs = 180;
constexpr int kMaxSamples = 6;
constexpr qreal kTwoFingerMinDyDp = 65.0;
constexpr qreal kTwoFingerMaxDxDp = 40.0;
constexpr qreal kThreeFingerMinDyDp = 75.0;
} // namespace

GestureRouter::GestureRouter(QObject *parent)
    : QObject(parent)
{
    m_clock.start();
    m_holdTimer.setSingleShot(true);
    m_holdTimer.setInterval(kHoldMs);
    connect(&m_holdTimer, &QTimer::timeout, this, [this] {
        if (m_mode == Mode::BottomUp && m_holdZoneArmed && !m_holdFired && m_recentsEnabled && !m_recentsOpen) {
            m_holdFired = true;
            emit bottomHoldRecents();
        }
    });
}

void GestureRouter::attach(QQuickWindow *window)
{
    if (m_window == window)
        return;
    if (m_window)
        m_window->removeEventFilter(this);
    m_window = window;
    if (m_window)
        m_window->installEventFilter(this);
}

void GestureRouter::setBackEnabled(bool on)
{
    if (m_backEnabled == on) return;
    m_backEnabled = on;
    emit backEnabledChanged();
}

void GestureRouter::setTopShadeEnabled(bool on)
{
    if (m_topShadeEnabled == on) return;
    m_topShadeEnabled = on;
    emit topShadeEnabledChanged();
}

void GestureRouter::setBottomEnabled(bool on)
{
    if (m_bottomEnabled == on) return;
    m_bottomEnabled = on;
    emit bottomEnabledChanged();
}

void GestureRouter::setRecentsEnabled(bool on)
{
    if (m_recentsEnabled == on) return;
    m_recentsEnabled = on;
    if (!on) {
        m_holdTimer.stop();
        m_holdZoneArmed = false;
    }
    emit recentsEnabledChanged();
}

void GestureRouter::setThreeFingerShotEnabled(bool on)
{
    if (m_threeFingerShotEnabled == on) return;
    m_threeFingerShotEnabled = on;
    emit threeFingerShotEnabledChanged();
}

void GestureRouter::setTwoFingerShadeEnabled(bool on)
{
    if (m_twoFingerShadeEnabled == on) return;
    m_twoFingerShadeEnabled = on;
    emit twoFingerShadeEnabledChanged();
}

void GestureRouter::setAppFull(bool on)
{
    if (m_appFull == on) return;
    m_appFull = on;
    emit appFullChanged();
}

void GestureRouter::setRecentsOpen(bool on)
{
    if (m_recentsOpen == on) return;
    m_recentsOpen = on;
    if (on) {
        m_holdTimer.stop();
        m_holdZoneArmed = false;
    }
    emit recentsOpenChanged();
}

void GestureRouter::setStatusBarHeight(qreal h)
{
    if (qFuzzyCompare(m_statusBarHeight, h)) return;
    m_statusBarHeight = h;
    emit statusBarHeightChanged();
}

GestureRouter::Zone GestureRouter::classifyZone(const QPointF &pos, qreal w, qreal h) const
{
    if (w <= 0 || h <= 0)
        return Zone::None;
    const qreal topH = m_appFull ? kTopFullEdgeDp : m_statusBarHeight;
    // Приоритет низа (жест Домой/Recents) над углами, и верха над боками
    if (m_bottomEnabled && pos.y() > h - kBottomEdgeDp)
        return Zone::Bottom;
    if (m_topShadeEnabled && pos.y() < topH)
        return Zone::Top;
    if (m_backEnabled && pos.x() < kLeftRightEdgeDp)
        return Zone::Left;
    if (m_backEnabled && pos.x() > w - kLeftRightEdgeDp)
        return Zone::Right;
    return Zone::None;
}

void GestureRouter::recordSample(const QPointF &pos, qint64 ms)
{
    m_samples.append({pos, ms});
    while (m_samples.size() > kMaxSamples)
        m_samples.removeFirst();
    while (m_samples.size() > 2 && (ms - m_samples.first().ms) > 110)
        m_samples.removeFirst();
}

QPointF GestureRouter::velocity() const
{
    if (m_samples.size() < 2)
        return {};
    const Sample &a = m_samples.first();
    const Sample &b = m_samples.last();
    const qint64 dt = b.ms - a.ms;
    if (dt <= 0)
        return {};
    const qreal s = 1000.0 / qreal(dt);
    return {(b.pos.x() - a.pos.x()) * s, (b.pos.y() - a.pos.y()) * s};
}

void GestureRouter::replayBuffered(QTouchEvent *current)
{
    if (!m_window || !m_hasBufferedBegin) {
        m_hasBufferedBegin = false;
        m_bufferedPoints.clear();
        return;
    }
    const auto *dev = dynamic_cast<const QPointingDevice *>(m_bufferedDevice);
    if (!dev)
        dev = QPointingDevice::primaryPointingDevice();
    QList<QEventPoint> pts = m_bufferedPoints;
    const Qt::KeyboardModifiers mods = m_bufferedMods;
    const ulong ts = m_bufferedTimestamp;
    m_hasBufferedBegin = false;
    m_bufferedPoints.clear();
    m_bufferedDevice = nullptr;

    m_replaying = true;
    QTouchEvent beginEv(QEvent::TouchBegin, dev, mods, pts);
    beginEv.setTimestamp(ts);
    QCoreApplication::sendEvent(m_window, &beginEv);
    if (current) {
        QTouchEvent curEv(current->type(), current->pointingDevice(), current->modifiers(), current->points());
        curEv.setTimestamp(current->timestamp());
        QCoreApplication::sendEvent(m_window, &curEv);
    }
    m_replaying = false;
}

void GestureRouter::cancelActiveTouch(const QTouchEvent *src)
{
    if (!m_window)
        return;
    const auto *dev = src ? src->pointingDevice() : QPointingDevice::primaryPointingDevice();
    QList<QEventPoint> pts;
    if (src)
        pts = src->points();
    m_replaying = true;
    QTouchEvent cancelEv(QEvent::TouchCancel, dev, src ? src->modifiers() : Qt::NoModifier, pts);
    if (src)
        cancelEv.setTimestamp(src->timestamp());
    QCoreApplication::sendEvent(m_window, &cancelEv);
    m_replaying = false;
}

void GestureRouter::updateHoldCheck(qreal dy, qreal vy)
{
    if (!m_recentsEnabled || m_recentsOpen || m_holdFired) {
        m_holdTimer.stop();
        m_holdZoneArmed = false;
        return;
    }
    if (dy < kHoldMinDyDp && qFabs(vy) < kHoldMaxVyDpS) {
        if (!m_holdZoneArmed) {
            m_holdZoneArmed = true;
            m_holdTimer.start();
        }
    } else {
        m_holdZoneArmed = false;
        m_holdTimer.stop();
    }
}

void GestureRouter::reset()
{
    m_holdTimer.stop();
    m_mode = Mode::Idle;
    m_pendingZone = Zone::None;
    m_primaryId = -1;
    m_samples.clear();
    m_hasBufferedBegin = false;
    m_bufferedPoints.clear();
    m_bufferedDevice = nullptr;
    m_holdFired = false;
    m_holdZoneArmed = false;
    m_twoStartDist = 0.0;
    m_multiFired = false;
    m_lastDx = 0.0;
    m_lastDy = 0.0;
}

bool GestureRouter::eventFilter(QObject *obj, QEvent *ev)
{
    if (m_replaying || obj != m_window || !ev)
        return false;
    switch (ev->type()) {
    case QEvent::TouchBegin:
    case QEvent::TouchUpdate:
    case QEvent::TouchEnd:
    case QEvent::TouchCancel:
        return handleTouch(static_cast<QTouchEvent *>(ev));
    default:
        return false;
    }
}

static QPointF centroidOf(const QList<QEventPoint> &pts)
{
    QPointF sum;
    int cnt = 0;
    for (const QEventPoint &p : pts) {
        if (p.state() == QEventPoint::Released)
            continue;
        sum += p.position();
        ++cnt;
    }
    return cnt > 0 ? sum / qreal(cnt) : QPointF();
}

static int activeCountOf(const QList<QEventPoint> &pts)
{
    int cnt = 0;
    for (const QEventPoint &p : pts)
        if (p.state() != QEventPoint::Released)
            ++cnt;
    return cnt;
}

bool GestureRouter::handleTouch(QTouchEvent *ev)
{
    const auto &pts = ev->points();
    if (pts.isEmpty() || !m_window)
        return false;

    const qint64 now = m_clock.elapsed();
    const int active = activeCountOf(pts);

    // Завершение / отмена при мультитач-поглощении
    if (m_mode == Mode::ConsumingMulti) {
        if (ev->type() == QEvent::TouchEnd || ev->type() == QEvent::TouchCancel || active == 0)
            reset();
        return true;
    }

    // 3 пальца вниз -> скриншот (перехват даже поверх Wayland-приложений и Scroll/PinchHandler)
    if (m_threeFingerShotEnabled && active >= 3 && m_mode != Mode::ThreeFinger) {
        if (m_mode == Mode::PendingEdge) {
            m_hasBufferedBegin = false;
            m_bufferedPoints.clear();
        } else {
            cancelActiveTouch(ev);
        }
        m_holdTimer.stop();
        m_mode = Mode::ThreeFinger;
        m_multiStartCentroid = centroidOf(pts);
        m_multiFired = false;
        return true;
    }
    if (m_mode == Mode::ThreeFinger) {
        if (ev->type() == QEvent::TouchEnd || ev->type() == QEvent::TouchCancel || active == 0) {
            reset();
            return true;
        }
        if (active >= 3 && !m_multiFired) {
            const qreal dy = centroidOf(pts).y() - m_multiStartCentroid.y();
            if (dy > kThreeFingerMinDyDp) {
                m_multiFired = true;
                m_mode = Mode::ConsumingMulti;
                emit threeFingerShot();
            }
        }
        return true;
    }

    // 2 пальца параллельно вниз -> шторка (перехват только при явном параллельном свайпе вниз)
    if (m_twoFingerShadeEnabled && active == 2 && (m_mode == Mode::Idle || m_mode == Mode::PendingEdge)) {
        QList<QPointF> actPts;
        for (const QEventPoint &p : pts)
            if (p.state() != QEventPoint::Released)
                actPts.append(p.position());
        if (actPts.size() == 2) {
            const qreal dist = qHypot(actPts[1].x() - actPts[0].x(), actPts[1].y() - actPts[0].y());
            if (m_mode == Mode::PendingEdge) {
                // Отпускаем буфер если пошло 2 пальца в краю
                replayBuffered(ev);
                m_mode = Mode::Idle;
            }
            m_mode = Mode::TwoFinger;
            m_multiStartCentroid = (actPts[0] + actPts[1]) * 0.5;
            m_twoStartDist = qMax(dist, 1.0);
            m_multiFired = false;
            return false; // даём шанс pinch-zoom пока не подтверждён параллельный свайп вниз
        }
    }
    if (m_mode == Mode::TwoFinger) {
        if (ev->type() == QEvent::TouchEnd || ev->type() == QEvent::TouchCancel || active == 0) {
            reset();
            return false;
        }
        if (active != 2) {
            reset();
            return false;
        }
        QList<QPointF> actPts;
        for (const QEventPoint &p : pts)
            if (p.state() != QEventPoint::Released)
                actPts.append(p.position());
        if (actPts.size() == 2) {
            const QPointF c = (actPts[0] + actPts[1]) * 0.5;
            const qreal dx = c.x() - m_multiStartCentroid.x();
            const qreal dy = c.y() - m_multiStartCentroid.y();
            const qreal dist = qHypot(actPts[1].x() - actPts[0].x(), actPts[1].y() - actPts[0].y());
            const qreal scaleDelta = qFabs(dist / m_twoStartDist - 1.0);
            if (scaleDelta > 0.22) {
                // Это щипок (pinch) — отпускаем приложению
                reset();
                return false;
            }
            if (dy > kTwoFingerMinDyDp && qFabs(dx) < kTwoFingerMaxDxDp) {
                cancelActiveTouch(ev);
                m_mode = Mode::ConsumingMulti;
                emit twoFingerShade();
                return true;
            }
        }
        return false;
    }

    // Одиночное касание: буферизация в краевой зоне
    if (ev->type() == QEvent::TouchBegin && active == 1 && m_mode == Mode::Idle) {
        const QEventPoint &pt = pts.first();
        const Zone z = classifyZone(pt.position(), m_window->width(), m_window->height());
        if (z != Zone::None) {
            m_mode = Mode::PendingEdge;
            m_pendingZone = z;
            m_primaryId = pt.id();
            m_p0 = pt.position();
            m_lastPos = pt.position();
            m_t0 = now;
            m_samples.clear();
            recordSample(pt.position(), now);
            m_hasBufferedBegin = true;
            m_bufferedPoints = pts;
            m_bufferedMods = ev->modifiers();
            m_bufferedDevice = ev->device();
            m_bufferedTimestamp = ev->timestamp();
            m_holdFired = false;
            m_holdZoneArmed = false;
            return true;
        }
        return false;
    }

    if (m_mode == Mode::Idle)
        return false;

    // Находим ведущий палец
    const QEventPoint *lead = nullptr;
    for (const QEventPoint &p : pts) {
        if (p.id() == m_primaryId) {
            lead = &p;
            break;
        }
    }
    if (!lead) {
        if (ev->type() == QEvent::TouchEnd || ev->type() == QEvent::TouchCancel || active == 0) {
            if (m_mode == Mode::PendingEdge) {
                replayBuffered(ev);
                reset();
                return true;
            }
            const Mode prev = m_mode;
            const QPointF v = velocity();
            const bool held = m_holdFired;
            const qreal dx = m_lastDx;
            const qreal dy = m_lastDy;
            reset();
            if (prev == Mode::BackLeft || prev == Mode::BackRight)
                emit backEnd(qMax(qreal(0), prev == Mode::BackLeft ? dx : -dx), prev == Mode::BackLeft ? v.x() : -v.x());
            else if (prev == Mode::TopShade)
                emit topShadeEnd(qMax(qreal(0), dy), v.y());
            else if (prev == Mode::BottomUp)
                emit bottomUpEnd(dy, v.y(), held);
            else if (prev == Mode::BottomSwipeX)
                emit bottomSwipeXEnd(dx);
            return true;
        }
        return true;
    }

    const QPointF pos = lead->position();
    m_lastPos = pos;
    recordSample(pos, now);
    const qreal dx = pos.x() - m_p0.x();
    const qreal dy = pos.y() - m_p0.y();
    m_lastDx = dx;
    m_lastDy = dy;
    const QPointF v = velocity();

    // Фаза классификации буферизованного краевого касания
    if (m_mode == Mode::PendingEdge) {
        if (ev->type() == QEvent::TouchEnd || ev->type() == QEvent::TouchCancel) {
            replayBuffered(ev);
            reset();
            return true;
        }
        // Если пришёл второй палец пока не определились — пробрасываем
        if (active > 1) {
            replayBuffered(ev);
            reset();
            return true;
        }
        const qreal dist = qHypot(dx, dy);
        if (dist < kLockDistDp)
            return true;

        bool matched = false;
        switch (m_pendingZone) {
        case Zone::Left:
            if (dx > 6.0 && dx > qFabs(dy) * 1.15) {
                m_mode = Mode::BackLeft;
                m_hasBufferedBegin = false;
                m_bufferedPoints.clear();
                emit backBegin(false, m_p0.y());
                emit backMove(dx, pos.y());
                matched = true;
            }
            break;
        case Zone::Right:
            if (-dx > 6.0 && -dx > qFabs(dy) * 1.15) {
                m_mode = Mode::BackRight;
                m_hasBufferedBegin = false;
                m_bufferedPoints.clear();
                emit backBegin(true, m_p0.y());
                emit backMove(-dx, pos.y());
                matched = true;
            }
            break;
        case Zone::Top:
            if (dy > 6.0 && dy > qFabs(dx) * 1.15) {
                m_mode = Mode::TopShade;
                m_hasBufferedBegin = false;
                m_bufferedPoints.clear();
                emit topShadeBegin(m_p0.x());
                emit topShadeMove(dy, v.y());
                matched = true;
            }
            break;
        case Zone::Bottom:
            if (-dy > 6.0 && -dy > qFabs(dx) * 1.15) {
                m_mode = Mode::BottomUp;
                m_hasBufferedBegin = false;
                m_bufferedPoints.clear();
                emit bottomUpBegin();
                emit bottomUpMove(dx, dy, v.y());
                updateHoldCheck(dy, v.y());
                matched = true;
            } else if (qFabs(dx) > 10.0 && qFabs(dx) > qFabs(dy) * 1.3 && m_recentsEnabled && !m_recentsOpen) {
                m_mode = Mode::BottomSwipeX;
                m_hasBufferedBegin = false;
                m_bufferedPoints.clear();
                emit bottomSwipeXMove(dx);
                matched = true;
            }
            break;
        case Zone::None:
            break;
        }
        if (!matched) {
            // Несистемное направление: честно пробрасываем TouchBegin + текущий TouchUpdate
            replayBuffered(ev);
            reset();
        }
        return true;
    }

    // Фаза активного системного жеста
    const bool ending = (ev->type() == QEvent::TouchEnd || ev->type() == QEvent::TouchCancel
                         || lead->state() == QEventPoint::Released || active == 0);
    switch (m_mode) {
    case Mode::BackLeft:
        if (ending) {
            const qreal pull = qMax(qreal(0), dx);
            const qreal vx = v.x();
            reset();
            emit backEnd(pull, vx);
        } else {
            emit backMove(qMax(qreal(0), dx), pos.y());
        }
        return true;
    case Mode::BackRight:
        if (ending) {
            const qreal pull = qMax(qreal(0), -dx);
            const qreal vx = -v.x();
            reset();
            emit backEnd(pull, vx);
        } else {
            emit backMove(qMax(qreal(0), -dx), pos.y());
        }
        return true;
    case Mode::TopShade:
        if (ending) {
            const qreal fdy = qMax(qreal(0), dy);
            const qreal fvy = v.y();
            reset();
            emit topShadeEnd(fdy, fvy);
        } else {
            emit topShadeMove(qMax(qreal(0), dy), v.y());
        }
        return true;
    case Mode::BottomUp:
        if (ending) {
            const bool held = m_holdFired;
            const qreal fdy = dy;
            const qreal fvy = v.y();
            reset();
            emit bottomUpEnd(fdy, fvy, held);
        } else {
            emit bottomUpMove(dx, dy, v.y());
            updateHoldCheck(dy, v.y());
        }
        return true;
    case Mode::BottomSwipeX:
        if (ending) {
            const qreal fdx = dx;
            reset();
            emit bottomSwipeXEnd(fdx);
        } else {
            emit bottomSwipeXMove(dx);
        }
        return true;
    default:
        break;
    }
    return false;
}
