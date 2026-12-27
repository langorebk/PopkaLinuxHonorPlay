// Safe optional haptic feedback controller for Honor Play COR-L29 (hisi_vibrator@fff34000).
// Enforces minimum timeout (30 ms on COR-L29), hard maximum cap (60 ms), cooldown guard,
// and guaranteed zero-stop on timer expiry and destruction so the motor can never latch ON.
#pragma once

#include <QElapsedTimer>
#include <QFile>
#include <QObject>
#include <QTimer>
#include <QtGlobal>
#include <unistd.h>

class Haptics : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    explicit Haptics(QObject *parent = nullptr) : QObject(parent) {
        m_minMs = readInt("/sys/class/leds/vibrator/vibrator_min_timeout", 30);
        if (m_minMs < 10 || m_minMs > 60)
            m_minMs = 30;
        m_available = (::access("/sys/class/leds/vibrator/activate", W_OK) == 0)
                      && (::access("/sys/class/leds/vibrator/duration", W_OK) == 0);
        m_stopTimer.setSingleShot(true);
        connect(&m_stopTimer, &QTimer::timeout, this, &Haptics::stop);
        m_cooldown.start();
        if (m_available)
            stop(); // Ensure motor starts strictly OFF
    }

    ~Haptics() override {
        stop();
    }

    bool available() const { return m_available; }

    Q_INVOKABLE void pulse(int ms = 35) {
        if (!m_available)
            return;
        const int dur = qBound(m_minMs, ms, 60);
        if (m_cooldown.isValid() && m_cooldown.elapsed() < 80)
            return;
        m_cooldown.restart();
        m_stopTimer.stop();
        if (!writeSys("/sys/class/leds/vibrator/duration", QByteArray::number(dur)))
            return;
        writeSys("/sys/class/leds/vibrator/state", "1");
        if (!writeSys("/sys/class/leds/vibrator/activate", "1")) {
            stop();
            return;
        }
        m_stopTimer.start(dur + 15);
    }

    Q_INVOKABLE void stop() {
        m_stopTimer.stop();
        if (!m_available)
            return;
        writeSys("/sys/class/leds/vibrator/activate", "0");
        writeSys("/sys/class/leds/vibrator/state", "0");
        writeSys("/sys/class/leds/vibrator/brightness", "0");
    }

private:
    static int readInt(const char *path, int fallback) {
        QFile f(QString::fromLatin1(path));
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return fallback;
        bool ok = false;
        const int val = f.readAll().trimmed().toInt(&ok);
        return ok ? val : fallback;
    }

    static bool writeSys(const char *path, const QByteArray &val) {
        QFile f(QString::fromLatin1(path));
        if (!f.open(QIODevice::WriteOnly | QIODevice::Unbuffered))
            return false;
        const QByteArray b = val + '\n';
        return f.write(b) == b.size();
    }

    bool m_available = false;
    int m_minMs = 30;
    QTimer m_stopTimer;
    QElapsedTimer m_cooldown;
};
