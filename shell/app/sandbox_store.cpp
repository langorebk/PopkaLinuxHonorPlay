#include "sandbox_store.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>

namespace {
const char kCli[] = "/usr/local/bin/naomi-sandbox";
}

SandboxStore::SandboxStore(QObject *parent)
    : QObject(parent)
{
    refresh();
}

void SandboxStore::setBusy(bool b)
{
    if (m_busy == b)
        return;
    m_busy = b;
    emit busyChanged();
}

void SandboxStore::setError(const QString &err)
{
    if (m_lastError == err)
        return;
    m_lastError = err;
    emit lastErrorChanged();
}

void SandboxStore::runCli(const QStringList &args,
                          std::function<void(bool, const QByteArray &, const QByteArray &)> done)
{
    auto *proc = new QProcess(this);
    connect(proc, &QProcess::finished, this, [proc, done](int code, QProcess::ExitStatus status) {
        const bool ok = (status == QProcess::NormalExit && code == 0);
        const QByteArray out = proc->readAllStandardOutput();
        const QByteArray err = proc->readAllStandardError();
        proc->deleteLater();
        if (done)
            done(ok, out, err);
    });
    connect(proc, &QProcess::errorOccurred, this, [proc, done](QProcess::ProcessError) {
        const QByteArray err = proc->errorString().toUtf8();
        proc->deleteLater();
        if (done)
            done(false, {}, err);
    });
    proc->start(QLatin1String(kCli), args);
}

void SandboxStore::refresh()
{
    runCli({QStringLiteral("list")}, [this](bool ok, const QByteArray &out, const QByteArray &err) {
        if (!ok) {
            setError(QString::fromUtf8(err).trimmed());
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isArray()) {
            setError(QStringLiteral("Invalid sandbox list JSON"));
            return;
        }
        m_apps = doc.array().toVariantList();
        setError({});
        emit appsChanged();
    });
}

QVariantMap SandboxStore::appInfo(const QString &pkg) const
{
    for (const QVariant &v : m_apps) {
        const QVariantMap m = v.toMap();
        if (m.value(QStringLiteral("pkg")).toString() == pkg)
            return m;
    }
    return {};
}

void SandboxStore::launch(const QString &pkg)
{
    setBusy(true);
    runCli({QStringLiteral("launch"), pkg}, [this, pkg](bool ok, const QByteArray &out, const QByteArray &err) {
        setBusy(false);
        const QString msg = ok
            ? QJsonDocument::fromJson(out).object().value(QStringLiteral("note")).toString()
            : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(pkg, QStringLiteral("launch"), ok, msg);
    });
}

void SandboxStore::stop(const QString &pkg)
{
    setBusy(true);
    runCli({QStringLiteral("stop"), pkg}, [this, pkg](bool ok, const QByteArray &, const QByteArray &err) {
        setBusy(false);
        const QString msg = ok ? QStringLiteral("Остановлено") : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(pkg, QStringLiteral("stop"), ok, msg);
    });
}

void SandboxStore::setFlag(const QString &pkg, const QString &key, bool on)
{
    setBusy(true);
    runCli({QStringLiteral("set-flag"), pkg, key, on ? QStringLiteral("true") : QStringLiteral("false")},
           [this, pkg, key](bool ok, const QByteArray &, const QByteArray &err) {
               setBusy(false);
               if (!ok)
                   setError(QString::fromUtf8(err).trimmed());
               refresh();
               emit actionDone(pkg, QStringLiteral("flag:") + key, ok, ok ? QString() : QString::fromUtf8(err).trimmed());
           });
}

void SandboxStore::addRule(const QString &pkg, const QString &rule)
{
    const QString trimmed = rule.trimmed();
    if (trimmed.isEmpty())
        return;
    setBusy(true);
    runCli({QStringLiteral("add-rule"), pkg, trimmed}, [this, pkg](bool ok, const QByteArray &, const QByteArray &err) {
        setBusy(false);
        const QString msg = ok ? QString() : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(pkg, QStringLiteral("add-rule"), ok, msg);
    });
}

void SandboxStore::removeRule(const QString &pkg, const QString &rule)
{
    setBusy(true);
    runCli({QStringLiteral("del-rule"), pkg, rule}, [this, pkg](bool ok, const QByteArray &, const QByteArray &err) {
        setBusy(false);
        if (!ok)
            setError(QString::fromUtf8(err).trimmed());
        refresh();
        emit actionDone(pkg, QStringLiteral("del-rule"), ok, ok ? QString() : QString::fromUtf8(err).trimmed());
    });
}

void SandboxStore::resetData(const QString &pkg)
{
    setBusy(true);
    runCli({QStringLiteral("reset-data"), pkg}, [this, pkg](bool ok, const QByteArray &, const QByteArray &err) {
        setBusy(false);
        const QString msg = ok ? QStringLiteral("Данные песочницы очищены") : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(pkg, QStringLiteral("reset-data"), ok, msg);
    });
}

void SandboxStore::installApp(const QString &target, const QString &name)
{
    QStringList args{QStringLiteral("install"), target};
    if (!name.trimmed().isEmpty())
        args << QStringLiteral("--name") << name.trimmed();
    setBusy(true);
    runCli(args, [this](bool ok, const QByteArray &, const QByteArray &err) {
        setBusy(false);
        if (!ok)
            setError(QString::fromUtf8(err).trimmed());
        refresh();
    });
}

void SandboxStore::removeApp(const QString &pkg)
{
    setBusy(true);
    runCli({QStringLiteral("remove"), pkg}, [this, pkg](bool ok, const QByteArray &, const QByteArray &err) {
        setBusy(false);
        if (!ok)
            setError(QString::fromUtf8(err).trimmed());
        refresh();
        emit actionDone(pkg, QStringLiteral("remove"), ok, ok ? QString() : QString::fromUtf8(err).trimmed());
    });
}

void SandboxStore::requestFirewallStatus(const QString &pkg)
{
    runCli({QStringLiteral("fw-status"), pkg}, [this, pkg](bool ok, const QByteArray &out, const QByteArray &err) {
        if (!ok) {
            emit firewallStatusReady(pkg, {{QStringLiteral("active"), false},
                                           {QStringLiteral("rules"), QString::fromUtf8(err).trimmed()}});
            return;
        }
        emit firewallStatusReady(pkg, QJsonDocument::fromJson(out).object().toVariantMap());
    });
}

void SandboxStore::runSelfTest(const QString &pkg)
{
    setBusy(true);
    runCli({QStringLiteral("self-test"), pkg}, [this, pkg](bool ok, const QByteArray &out, const QByteArray &err) {
        setBusy(false);
        if (!ok) {
            emit selfTestReady(pkg, {{QStringLiteral("passed"), false},
                                     {QStringLiteral("error"), QString::fromUtf8(err).trimmed()}});
            return;
        }
        emit selfTestReady(pkg, QJsonDocument::fromJson(out).object().toVariantMap());
    });
}
