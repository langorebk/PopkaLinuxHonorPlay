#pragma once

#include <QHash>
#include <QObject>
#include <QString>

struct CpuFloorSpec {
    qint64 deskKhz = 0;
    qint64 smoothKhz = 0;
};

class DeviceProfile : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString codename READ codename CONSTANT)
    Q_PROPERTY(QString name READ name CONSTANT)
    Q_PROPERTY(QString panel READ panel CONSTANT)
    Q_PROPERTY(bool isOled READ isOled CONSTANT)
    Q_PROPERTY(int maxHz READ maxHz CONSTANT)
    Q_PROPERTY(double dpi READ dpi CONSTANT)
    Q_PROPERTY(double density READ density CONSTANT)
    Q_PROPERTY(bool aodSupported READ aodSupported CONSTANT)
    Q_PROPERTY(bool resolutionSwitchSupported READ resolutionSwitchSupported CONSTANT)
    Q_PROPERTY(bool flashWearGuard READ flashWearGuard CONSTANT)
    Q_PROPERTY(bool hasAlertSlider READ hasAlertSlider CONSTANT)
    Q_PROPERTY(bool pinCode READ pinCode CONSTANT)
    Q_PROPERTY(bool smoothFloors READ smoothFloors CONSTANT)
    Q_PROPERTY(QString cutoutType READ cutoutType CONSTANT)
    Q_PROPERTY(int cutoutLeftDp READ cutoutLeftDp CONSTANT)
    Q_PROPERTY(int cutoutRightDp READ cutoutRightDp CONSTANT)
    Q_PROPERTY(int statusBarHeightDp READ statusBarHeightDp CONSTANT)
    Q_PROPERTY(QString wifiBackend READ wifiBackend CONSTANT)
    Q_PROPERTY(QString wifiIface READ wifiIface CONSTANT)
    Q_PROPERTY(QString wpaCtrlDir READ wpaCtrlDir CONSTANT)
    Q_PROPERTY(QString gpuDevfreqPath READ gpuDevfreqPath CONSTANT)
    Q_PROPERTY(qint64 gpuFastHz READ gpuFastHz CONSTANT)
    Q_PROPERTY(QString backlightPath READ backlightPath CONSTANT)
    Q_PROPERTY(QString backlightMaxPath READ backlightMaxPath CONSTANT)
    Q_PROPERTY(int alertSliderKeyUp READ alertSliderKeyUp CONSTANT)
    Q_PROPERTY(int alertSliderKeyMid READ alertSliderKeyMid CONSTANT)
    Q_PROPERTY(int alertSliderKeyDown READ alertSliderKeyDown CONSTANT)
    Q_PROPERTY(bool loadedFromFile READ loadedFromFile CONSTANT)

public:
    explicit DeviceProfile(QObject *parent = nullptr);

    QString codename() const { return m_codename; }
    QString name() const { return m_name; }
    QString panel() const { return m_panel; }
    bool isOled() const { return m_panel.compare(QLatin1String("oled"), Qt::CaseInsensitive) == 0
                                 || m_panel.compare(QLatin1String("amoled"), Qt::CaseInsensitive) == 0; }
    int maxHz() const { return m_maxHz; }
    double dpi() const { return m_dpi; }
    double density() const { return m_density; }
    bool aodSupported() const { return m_aodSupported; }
    bool resolutionSwitchSupported() const { return m_resolutionSwitchSupported; }
    bool flashWearGuard() const { return m_flashWearGuard; }
    bool hasAlertSlider() const { return m_hasAlertSlider; }
    bool pinCode() const { return m_pinCode; }
    bool smoothFloors() const { return m_smoothFloors; }
    QString cutoutType() const { return m_cutoutType; }
    int cutoutLeftDp() const { return m_cutoutLeftDp; }
    int cutoutRightDp() const { return m_cutoutRightDp; }
    int statusBarHeightDp() const { return m_statusBarHeightDp; }
    QString wifiBackend() const { return m_wifiBackend; }
    QString wifiIface() const { return m_wifiIface; }
    QString wpaCtrlDir() const { return m_wpaCtrlDir; }
    QString gpuDevfreqPath() const { return m_gpuDevfreqPath; }
    qint64 gpuFastHz() const { return m_gpuFastHz; }
    QString backlightPath() const { return m_backlightPath; }
    QString backlightMaxPath() const { return m_backlightMaxPath; }
    int alertSliderKeyUp() const { return m_alertSliderKeyUp; }
    int alertSliderKeyMid() const { return m_alertSliderKeyMid; }
    int alertSliderKeyDown() const { return m_alertSliderKeyDown; }
    bool loadedFromFile() const { return m_loadedFromFile; }

    const QHash<QString, CpuFloorSpec> &cpuFloors() const { return m_cpuFloors; }

private:
    void load();

    QString m_codename = QStringLiteral("generic");
    QString m_name = QStringLiteral("Linux Phone");
    QString m_panel = QStringLiteral("oled");
    int m_maxHz = 60;
    double m_dpi = 409.0;
    double m_density = 2.75;
    bool m_aodSupported = false;
    bool m_resolutionSwitchSupported = false;
    bool m_flashWearGuard = true;
    bool m_hasAlertSlider = false;
    bool m_pinCode = false;
    bool m_smoothFloors = false;
    QString m_cutoutType = QStringLiteral("none");
    int m_cutoutLeftDp = 94;
    int m_cutoutRightDp = 96;
    int m_statusBarHeightDp = 36;
    QString m_wifiBackend = QStringLiteral("auto");
    QString m_wifiIface = QStringLiteral("wlan0");
    QString m_wpaCtrlDir = QStringLiteral("/run/wpa_supplicant");
    QString m_gpuDevfreqPath;
    qint64 m_gpuFastHz = 0;
    QString m_backlightPath;
    QString m_backlightMaxPath;
    int m_alertSliderKeyUp = 0;
    int m_alertSliderKeyMid = 0;
    int m_alertSliderKeyDown = 0;
    bool m_loadedFromFile = false;
    QHash<QString, CpuFloorSpec> m_cpuFloors;
};
