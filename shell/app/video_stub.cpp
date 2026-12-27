// Stub implementation of VideoView when built with -DNAOMI_VIDEO=OFF
#include "video_player.h"

QImage videoFirstFrame(const QString &, int) { return {}; }

VideoView::VideoView(QQuickItem *parent) : QQuickItem(parent) {}
VideoView::~VideoView() = default;

void VideoView::setSource(const QUrl &u)
{
    if (m_source == u)
        return;
    const bool newFailed = !u.isEmpty();
    m_source = u;
    emit sourceChanged();
    if (m_failed != newFailed) {
        m_failed = newFailed;
        emit failedChanged();
    }
}

void VideoView::setPlaying(bool) {}
void VideoView::seek(int) {}
QSGNode *VideoView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) { return old; }
void VideoView::stopThread() {}
void VideoView::run(QString, quint64) {}
