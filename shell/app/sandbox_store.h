#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

#include <functional>

// Manages per-app isolated Android sandboxes and default-deny firewalls via /usr/local/bin/naomi-sandbox.
class SandboxStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList apps READ apps NOTIFY appsChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    explicit SandboxStore(QObject *parent = nullptr);
    ~SandboxStore() override;

    QVariantList apps() const { return m_apps; }
    bool busy() const { return m_pending > 0; }
    QString lastError() const { return m_lastError; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE QVariantMap appInfo(const QString &pkg) const;
    Q_INVOKABLE void launch(const QString &pkg);
    Q_INVOKABLE void stop(const QString &pkg);
    Q_INVOKABLE void setFlag(const QString &pkg, const QString &key, bool on);
    Q_INVOKABLE void addRule(const QString &pkg, const QString &rule);
    Q_INVOKABLE void removeRule(const QString &pkg, const QString &rule);
    Q_INVOKABLE void resetData(const QString &pkg);
    Q_INVOKABLE void installApp(const QString &target, const QString &name = QString());
    Q_INVOKABLE void removeApp(const QString &pkg);
    Q_INVOKABLE void requestFirewallStatus(const QString &pkg);
    Q_INVOKABLE void runSelfTest(const QString &pkg);

signals:
    void appsChanged();
    void busyChanged();
    void lastErrorChanged();
    void firewallStatusReady(const QString &pkg, const QVariantMap &info);
    void selfTestReady(const QString &pkg, const QVariantMap &result);
    void actionDone(const QString &pkg, const QString &action, bool ok, const QString &message);

private:
    void runCli(const QStringList &args, std::function<void(bool, const QByteArray &, const QByteArray &)> done);
    void beginBusy();
    void endBusy();
    void setError(const QString &err);

    QVariantList m_apps;
    int m_pending = 0;
    quint64 m_refreshGen = 0;
    QString m_lastError;
};
