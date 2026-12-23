// Safe hardware flashlight / torch controller for Honor Play COR-L29
// (/sys/class/leds/torch/brightness, 0..255 with hardware flash_thermal_protect).
#pragma once

#include <QFile>
#include <QObject>
#include <QtGlobal>

class Torch : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool on READ on NOTIFY onChanged)
public:
    explicit Torch(QObject *parent = nullptr) : QObject(parent) {
        m_available = QFile::exists(QStringLiteral("/sys/class/leds/torch/brightness"));
        m_max = readInt("/sys/class/leds/torch/max_brightness", 255);
        if (m_max <= 0)
            m_max = 255;
        m_on = m_available && readInt("/sys/class/leds/torch/brightness", 0) > 0;
    }

    ~Torch() override {
        if (m_available && m_on)
            writeVal(0);
    }

    bool available() const { return m_available; }
    bool on() const { return m_on; }

    Q_INVOKABLE void toggle() { setOn(!m_on); }

    Q_INVOKABLE void setOn(bool enable) {
        if (!m_available)
            return;
        const int target = enable ? qBound(1, m_max / 2, m_max) : 0; // 50% safe continuous torch level
        if (!writeVal(target))
            return;
        if (m_on != enable) {
            m_on = enable;
            emit onChanged();
        }
    }

signals:
    void onChanged();

private:
    static int readInt(const char *path, int fallback) {
        QFile f(QString::fromLatin1(path));
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return fallback;
        bool ok = false;
        const int v = f.readAll().trimmed().toInt(&ok);
        return ok ? v : fallback;
    }

    static bool writeVal(int val) {
        QFile f(QStringLiteral("/sys/class/leds/torch/brightness"));
        if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
            return false;
        const QByteArray b = QByteArray::number(val) + '\n';
        return f.write(b) == b.size();
    }

    bool m_available = false;
    bool m_on = false;
    int m_max = 255;
};
