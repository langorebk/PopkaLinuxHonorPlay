#include "device_profile.h"

#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(lcDevice, "naomi.device")

DeviceProfile::DeviceProfile(QObject *parent)
    : QObject(parent)
{
    load();
}

void DeviceProfile::load()
{
    QString path = qEnvironmentVariable("NAOMI_DEVICE_PROFILE");
    if (path.isEmpty())
        path = QStringLiteral("/etc/naomi/device.json");

    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        // Generic safe mainline-first defaults when no device profile is installed.
        m_aodSupported = isOled();
        qCInfo(lcDevice, "no profile at %s — using generic defaults (panel=%s, maxHz=%d)",
               qPrintable(path), qPrintable(m_panel), m_maxHz);
        return;
    }

    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        qCWarning(lcDevice, "invalid device profile %s: %s — using generic defaults",
                  qPrintable(path), qPrintable(err.errorString()));
        m_aodSupported = isOled();
        return;
    }

    const QJsonObject root = doc.object();
    m_loadedFromFile = true;
    m_codename = root.value("codename").toString(m_codename);
    m_name = root.value("name").toString(m_name);
    m_panel = root.value("panel").toString(m_panel).toLower();
    m_maxHz = qBound(30, root.value("maxHz").toInt(m_maxHz), 240);
    m_dpi = root.value("dpi").toDouble(m_dpi);
    if (m_dpi <= 1.0)
        m_dpi = 409.0;
    m_density = root.value("density").toDouble(m_density);
    if (m_density <= 0.1)
        m_density = 2.75;

    const QJsonObject cutout = root.value("cutout").toObject();
    if (!cutout.isEmpty()) {
        m_cutoutType = cutout.value("type").toString(m_cutoutType).toLower();
        m_cutoutLeftDp = qBound(48, cutout.value("leftSafeDp").toInt(m_cutoutLeftDp), 180);
        m_cutoutRightDp = qBound(48, cutout.value("rightSafeDp").toInt(m_cutoutRightDp), 180);
        m_statusBarHeightDp = qBound(24, cutout.value("heightDp").toInt(m_statusBarHeightDp), 64);
    }

    const QJsonObject feat = root.value("features").toObject();
    m_aodSupported = feat.contains("aod") ? (feat.value("aod").toBool() && isOled()) : isOled();
    m_resolutionSwitchSupported = feat.value("resolutionSwitch").toBool(false);
    m_flashWearGuard = feat.value("flashWearGuard").toBool(true);
    m_hasAlertSlider = feat.value("alertSlider").toBool(false);
    m_pinCode = feat.value("pinCode").toBool(false);
    m_smoothFloors = feat.value("smoothFloors").toBool(m_maxHz > 60);

    const QJsonObject floors = root.value("cpuFloors").toObject();
    for (auto it = floors.constBegin(); it != floors.constEnd(); ++it) {
        if (!it.value().isObject())
            continue;
        const QJsonObject spec = it.value().toObject();
        CpuFloorSpec f;
        f.deskKhz = spec.value("desk").toVariant().toLongLong();
        f.smoothKhz = spec.value("smooth").toVariant().toLongLong();
        if (f.deskKhz > 0 || f.smoothKhz > 0)
            m_cpuFloors.insert(it.key(), f);
    }

    const QJsonObject gpu = root.value("gpu").toObject();
    if (!gpu.isEmpty()) {
        m_gpuDevfreqPath = gpu.value("devfreqPath").toString();
        m_gpuFastHz = gpu.value("fastHz").toVariant().toLongLong();
    }

    const QJsonObject bl = root.value("backlight").toObject();
    if (!bl.isEmpty()) {
        m_backlightPath = bl.value("brightness").toString();
        m_backlightMaxPath = bl.value("maxBrightness").toString();
    }

    const QJsonObject wifi = root.value("wifi").toObject();
    if (!wifi.isEmpty()) {
        m_wifiBackend = wifi.value("backend").toString(m_wifiBackend).toLower();
        m_wifiIface = wifi.value("iface").toString(m_wifiIface);
        m_wpaCtrlDir = wifi.value("wpaCtrlDir").toString(m_wpaCtrlDir);
    }

    const QJsonObject slider = root.value("alertSlider").toObject();
    if (!slider.isEmpty()) {
        m_alertSliderKeyUp = slider.value("keyUp").toInt(0);
        m_alertSliderKeyMid = slider.value("keyMid").toInt(0);
        m_alertSliderKeyDown = slider.value("keyDown").toInt(0);
    }

    qCInfo(lcDevice, "loaded profile %s (%s): panel=%s maxHz=%d aod=%d smoothFloors=%d wearGuard=%d wifi=%s",
           qPrintable(m_codename), qPrintable(m_name), qPrintable(m_panel), m_maxHz,
           int(m_aodSupported), int(m_smoothFloors), int(m_flashWearGuard), qPrintable(m_wifiBackend));
}
