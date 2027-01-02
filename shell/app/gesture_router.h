// Глобальный перехватчик системных жестов уровня композитора (QQuickWindow eventFilter).
// Буферизует TouchBegin в краевых зонах (левый/правый край, верх, низ) и перехватывает
// мультитач (2 пальца вниз, 3 пальца вниз) ДО того, как QWaylandQuickItem или Flickable
// примут касание. Координаты — логические dp окна QQuickWindow.
#pragma once

#include <QElapsedTimer>
#include <QEventPoint>
#include <QObject>
#include <QPointF>
#include <QPointer>
#include <QTimer>
#include <QVector>

class QInputDevice;
class QQuickWindow;
class QTouchEvent;

class GestureRouter : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool backEnabled READ backEnabled WRITE setBackEnabled NOTIFY backEnabledChanged)
    Q_PROPERTY(bool topShadeEnabled READ topShadeEnabled WRITE setTopShadeEnabled NOTIFY topShadeEnabledChanged)
    Q_PROPERTY(bool bottomEnabled READ bottomEnabled WRITE setBottomEnabled NOTIFY bottomEnabledChanged)
    Q_PROPERTY(bool recentsEnabled READ recentsEnabled WRITE setRecentsEnabled NOTIFY recentsEnabledChanged)
    Q_PROPERTY(bool threeFingerShotEnabled READ threeFingerShotEnabled WRITE setThreeFingerShotEnabled NOTIFY threeFingerShotEnabledChanged)
    Q_PROPERTY(bool twoFingerShadeEnabled READ twoFingerShadeEnabled WRITE setTwoFingerShadeEnabled NOTIFY twoFingerShadeEnabledChanged)
    Q_PROPERTY(bool appFull READ appFull WRITE setAppFull NOTIFY appFullChanged)
    Q_PROPERTY(bool recentsOpen READ recentsOpen WRITE setRecentsOpen NOTIFY recentsOpenChanged)
    Q_PROPERTY(qreal statusBarHeight READ statusBarHeight WRITE setStatusBarHeight NOTIFY statusBarHeightChanged)

public:
    explicit GestureRouter(QObject *parent = nullptr);
    void attach(QQuickWindow *window);

    bool backEnabled() const { return m_backEnabled; }
    void setBackEnabled(bool on);
    bool topShadeEnabled() const { return m_topShadeEnabled; }
    void setTopShadeEnabled(bool on);
    bool bottomEnabled() const { return m_bottomEnabled; }
    void setBottomEnabled(bool on);
    bool recentsEnabled() const { return m_recentsEnabled; }
    void setRecentsEnabled(bool on);
    bool threeFingerShotEnabled() const { return m_threeFingerShotEnabled; }
    void setThreeFingerShotEnabled(bool on);
    bool twoFingerShadeEnabled() const { return m_twoFingerShadeEnabled; }
    void setTwoFingerShadeEnabled(bool on);
    bool appFull() const { return m_appFull; }
    void setAppFull(bool on);
    bool recentsOpen() const { return m_recentsOpen; }
    void setRecentsOpen(bool on);
    qreal statusBarHeight() const { return m_statusBarHeight; }
    void setStatusBarHeight(qreal h);

signals:
    void backEnabledChanged();
    void topShadeEnabledChanged();
    void bottomEnabledChanged();
    void recentsEnabledChanged();
    void threeFingerShotEnabledChanged();
    void twoFingerShadeEnabledChanged();
    void appFullChanged();
    void recentsOpenChanged();
    void statusBarHeightChanged();

    void backBegin(bool fromRight, qreal y);
    void backMove(qreal pull, qreal y);
    void backEnd(qreal pull, qreal vx);

    void topShadeBegin(qreal startX);
    void topShadeMove(qreal dy, qreal vy);
    void topShadeEnd(qreal dy, qreal vy);

    void bottomUpBegin();
    void bottomUpMove(qreal dx, qreal dy, qreal vy);
    void bottomHoldRecents();
    void bottomUpEnd(qreal dy, qreal vy, bool heldRecents);

    void bottomSwipeXMove(qreal dx);
    void bottomSwipeXEnd(qreal dx);

    void threeFingerShot();
    void twoFingerShade();

protected:
    bool eventFilter(QObject *obj, QEvent *ev) override;

private:
    enum class Zone { None, Left, Right, Top, Bottom };
    enum class Mode {
        Idle,
        PendingEdge,
        BackLeft,
        BackRight,
        TopShade,
        BottomUp,
        BottomSwipeX,
        TwoFinger,
        ThreeFinger,
        ConsumingMulti
    };

    struct Sample {
        QPointF pos;
        qint64 ms;
    };

    bool handleTouch(QTouchEvent *ev);
    Zone classifyZone(const QPointF &pos, qreal w, qreal h) const;
    void recordSample(const QPointF &pos, qint64 ms);
    QPointF velocity() const;
    void replayBuffered(QTouchEvent *current);
    void cancelActiveTouch(const QTouchEvent *src);
    void reset();
    void updateHoldCheck(qreal dy, qreal vy);

    QPointer<QQuickWindow> m_window;
    bool m_replaying = false;

    bool m_backEnabled = false;
    bool m_topShadeEnabled = true;
    bool m_bottomEnabled = true;
    bool m_recentsEnabled = true;
    bool m_threeFingerShotEnabled = false;
    bool m_twoFingerShadeEnabled = true;
    bool m_appFull = false;
    bool m_recentsOpen = false;
    qreal m_statusBarHeight = 50.0;

    Mode m_mode = Mode::Idle;
    Zone m_pendingZone = Zone::None;
    int m_primaryId = -1;
    QPointF m_p0;
    QPointF m_lastPos;
    qint64 m_t0 = 0;
    QElapsedTimer m_clock;
    QVector<Sample> m_samples;

    // Буфер первого TouchBegin в краевой зоне (для честного проброса тапа/скролла)
    bool m_hasBufferedBegin = false;
    QList<QEventPoint> m_bufferedPoints;
    Qt::KeyboardModifiers m_bufferedMods = Qt::NoModifier;
    const QInputDevice *m_bufferedDevice = nullptr;
    ulong m_bufferedTimestamp = 0;

    // Удержание нижней полоски для Recents
    bool m_holdFired = false;
    bool m_holdZoneArmed = false;
    QTimer m_holdTimer;

    // Мультитач
    QPointF m_multiStartCentroid;
    qreal m_twoStartDist = 0.0;
    bool m_multiFired = false;
    qreal m_lastDx = 0.0;
    qreal m_lastDy = 0.0;
};
