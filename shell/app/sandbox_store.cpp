#include "sandbox_store.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QProcess>
#include <QTimer>
#include <memory>

namespace {
const char kCli[] = "/usr/local/bin/naomi-sandbox";
}

SandboxStore::SandboxStore(QObject *parent)
    : QObject(parent)
{
    refresh();
}

SandboxStore::~SandboxStore()
{
    const auto procs = findChildren<QProcess *>();
    for (QProcess *proc : procs) {
        proc->disconnect(this);
        if (proc->state() != QProcess::NotRunning) {
            proc->terminate();
            if (!proc->waitForFinished(300)) {
                proc->kill();
                proc->waitForFinished(300);
            }
        }
    }
}

void SandboxStore::beginBusy()
{
    if (++m_pending == 1)
        emit busyChanged();
}

void SandboxStore::endBusy()
{
    if (m_pending > 0 && --m_pending == 0)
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
    auto *timer = new QTimer(proc);
    auto handled = std::make_shared<bool>(false);
    timer->setSingleShot(true);
    timer->setInterval(30000);
    connect(timer, &QTimer::timeout, this, [proc, handled, done] {
        if (*handled)
            return;
        *handled = true;
        proc->kill();
        if (done)
            done(false, {}, QByteArrayLiteral("naomi-sandbox timeout"));
    });
    connect(proc, &QProcess::finished, this, [proc, timer, handled, done](int code, QProcess::ExitStatus status) {
        timer->stop();
        proc->deleteLater();
        if (*handled)
            return;
        *handled = true;
        const bool ok = (status == QProcess::NormalExit && code == 0);
        const QByteArray out = proc->readAllStandardOutput();
        const QByteArray err = proc->readAllStandardError();
        if (done)
            done(ok, out, err);
    });
    connect(proc, &QProcess::errorOccurred, this, [proc, timer, handled, done](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart || *handled)
            return;
        timer->stop();
        *handled = true;
        const QByteArray err = proc->errorString().toUtf8();
        proc->deleteLater();
        if (done)
            done(false, {}, err);
    });
    timer->start();
    proc->start(QLatin1String(kCli), args);
}

void SandboxStore::refresh()
{
    const quint64 gen = ++m_refreshGen;
    runCli({QStringLiteral("list")}, [this, gen](bool ok, const QByteArray &out, const QByteArray &err) {
        if (gen != m_refreshGen)
            return;
        if (!ok) {
            setError(QString::fromUtf8(err).trimmed());
            return;
        }
        QJsonParseError pe{};
        const QJsonDocument doc = QJsonDocument::fromJson(out, &pe);
        if (pe.error != QJsonParseError::NoError || !doc.isArray()) {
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
    const QString clean = pkg.trimmed();
    if (clean.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("launch"), QStringLiteral("--"), clean}, [this, clean](bool ok, const QByteArray &out, const QByteArray &err) {
        endBusy();
        QString msg;
        if (ok) {
            QJsonParseError pe{};
            const QJsonDocument doc = QJsonDocument::fromJson(out, &pe);
            msg = (pe.error == QJsonParseError::NoError && doc.isObject())
                ? doc.object().value(QStringLiteral("note")).toString()
                : QString();
        } else {
            msg = QString::fromUtf8(err).trimmed();
            setError(msg);
        }
        refresh();
        emit actionDone(clean, QStringLiteral("launch"), ok, msg);
    });
}

void SandboxStore::stop(const QString &pkg)
{
    const QString clean = pkg.trimmed();
    if (clean.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("stop"), QStringLiteral("--"), clean}, [this, clean](bool ok, const QByteArray &, const QByteArray &err) {
        endBusy();
        const QString msg = ok ? QStringLiteral("Остановлено") : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(clean, QStringLiteral("stop"), ok, msg);
    });
}

void SandboxStore::setFlag(const QString &pkg, const QString &key, bool on)
{
    const QString cleanPkg = pkg.trimmed();
    const QString cleanKey = key.trimmed();
    if (cleanPkg.isEmpty() || cleanKey.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("set-flag"), QStringLiteral("--"), cleanPkg, cleanKey, on ? QStringLiteral("true") : QStringLiteral("false")},
           [this, cleanPkg, cleanKey](bool ok, const QByteArray &, const QByteArray &err) {
               endBusy();
               const QString msg = ok ? QString() : QString::fromUtf8(err).trimmed();
               if (!ok)
                   setError(msg);
               refresh();
               emit actionDone(cleanPkg, QStringLiteral("flag:") + cleanKey, ok, msg);
           });
}

void SandboxStore::addRule(const QString &pkg, const QString &rule)
{
    const QString cleanPkg = pkg.trimmed();
    const QString trimmed = rule.trimmed();
    if (cleanPkg.isEmpty() || trimmed.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("add-rule"), QStringLiteral("--"), cleanPkg, trimmed}, [this, cleanPkg](bool ok, const QByteArray &, const QByteArray &err) {
        endBusy();
        const QString msg = ok ? QString() : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(cleanPkg, QStringLiteral("add-rule"), ok, msg);
    });
}

void SandboxStore::removeRule(const QString &pkg, const QString &rule)
{
    const QString cleanPkg = pkg.trimmed();
    const QString cleanRule = rule.trimmed();
    if (cleanPkg.isEmpty() || cleanRule.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("del-rule"), QStringLiteral("--"), cleanPkg, cleanRule}, [this, cleanPkg](bool ok, const QByteArray &, const QByteArray &err) {
        endBusy();
        const QString msg = ok ? QString() : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(cleanPkg, QStringLiteral("del-rule"), ok, msg);
    });
}

void SandboxStore::resetData(const QString &pkg)
{
    const QString clean = pkg.trimmed();
    if (clean.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("reset-data"), QStringLiteral("--"), clean}, [this, clean](bool ok, const QByteArray &, const QByteArray &err) {
        endBusy();
        const QString msg = ok ? QStringLiteral("Данные песочницы очищены") : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(clean, QStringLiteral("reset-data"), ok, msg);
    });
}

void SandboxStore::installApp(const QString &target, const QString &name)
{
    const QString cleanTarget = target.trimmed();
    if (cleanTarget.isEmpty())
        return;
    QStringList args{QStringLiteral("install")};
    if (!name.trimmed().isEmpty())
        args << QStringLiteral("--name") << name.trimmed();
    args << QStringLiteral("--") << cleanTarget;
    beginBusy();
    runCli(args, [this, cleanTarget](bool ok, const QByteArray &, const QByteArray &err) {
        endBusy();
        const QString msg = ok ? QString() : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(cleanTarget, QStringLiteral("install"), ok, msg);
    });
}

void SandboxStore::removeApp(const QString &pkg)
{
    const QString clean = pkg.trimmed();
    if (clean.isEmpty())
        return;
    beginBusy();
    runCli({QStringLiteral("remove"), QStringLiteral("--"), clean}, [this, clean](bool ok, const QByteArray &, const QByteArray &err) {
        endBusy();
        const QString msg = ok ? QString() : QString::fromUtf8(err).trimmed();
        if (!ok)
            setError(msg);
        refresh();
        emit actionDone(clean, QStringLiteral("remove"), ok, msg);
    });
}

void SandboxStore::requestFirewallStatus(const QString &pkg)
{
    const QString clean = pkg.trimmed();
    if (clean.isEmpty())
        return;
    runCli({QStringLiteral("fw-status"), QStringLiteral("--"), clean}, [this, clean](bool ok, const QByteArray &out, const QByteArray &err) {
        if (!ok) {
            emit firewallStatusReady(clean, {{QStringLiteral("active"), false},
                                             {QStringLiteral("rules"), QString::fromUtf8(err).trimmed()}});
            return;
        }
        QJsonParseError pe{};
        const QJsonDocument doc = QJsonDocument::fromJson(out, &pe);
        if (pe.error != QJsonParseError::NoError || !doc.isObject()) {
            emit firewallStatusReady(clean, {{QStringLiteral("active"), false},
                                             {QStringLiteral("rules"), QStringLiteral("Invalid JSON")}});
            return;
        }
        emit firewallStatusReady(clean, doc.object().toVariantMap());
    });
}

void SandboxStore::runSelfTest(const QString &pkg)
{
    const QString clean = pkg.trimmed();
    if (clean.isEmpty()) {
        emit selfTestReady(clean, {{QStringLiteral("passed"), false},
                                   {QStringLiteral("error"), QStringLiteral("Empty package")}});
        return;
    }
    beginBusy();
    runCli({QStringLiteral("self-test"), QStringLiteral("--"), clean}, [this, clean](bool ok, const QByteArray &out, const QByteArray &err) {
        endBusy();
        if (!ok) {
            emit selfTestReady(clean, {{QStringLiteral("passed"), false},
                                       {QStringLiteral("error"), QString::fromUtf8(err).trimmed()}});
            return;
        }
        QJsonParseError pe{};
        const QJsonDocument doc = QJsonDocument::fromJson(out, &pe);
        if (pe.error != QJsonParseError::NoError || !doc.isObject()) {
            emit selfTestReady(clean, {{QStringLiteral("passed"), false},
                                       {QStringLiteral("error"), QStringLiteral("Invalid JSON")}});
            return;
        }
        emit selfTestReady(clean, doc.object().toVariantMap());
    });
}
