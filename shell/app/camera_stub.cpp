// Stub implementation of CameraDevice and CameraView when built with -DNAOMI_CAMERA=OFF
#include "camera_device.h"

struct CameraDevice::Private {};

CameraDevice::CameraDevice(QObject *parent)
    : QObject(parent), m_error(QStringLiteral("none"))
{
}

CameraDevice::~CameraDevice() = default;

void CameraDevice::setActive(bool) {}
void CameraDevice::shoot() { emit shotFailed(); }
void CameraDevice::flip() {}
void CameraDevice::startRecording() { emit videoFailed(); }
void CameraDevice::stopRecording() {}
void CameraDevice::focusAt(qreal, qreal) {}
QImage CameraDevice::takeFrame(quint64 *) { return {}; }
void CameraDevice::post(std::function<void()> ui) { if (ui) ui(); }

CameraView::CameraView(QQuickItem *parent) : QQuickItem(parent) {}

void CameraView::setCamera(CameraDevice *c)
{
    if (m_camera == c)
        return;
    m_camera = c;
    emit cameraChanged();
}

QSGNode *CameraView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *)
{
    return old;
}
