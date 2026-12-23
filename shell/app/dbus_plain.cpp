#include "dbus_plain.h"

#include <QDBusArgument>
#include <QDBusObjectPath>
#include <QDBusVariant>

static QVariant plainDepth(const QVariant &v, int depth)
{
    if (depth > 32)
        return v;
    if (v.metaType() == QMetaType::fromType<QDBusVariant>())
        return plainDepth(v.value<QDBusVariant>().variant(), depth + 1);
    if (v.metaType() == QMetaType::fromType<QDBusObjectPath>())
        return v.value<QDBusObjectPath>().path();
    if (v.metaType() == QMetaType::fromType<QList<QDBusObjectPath>>()) {
        QVariantList paths;
        for (const QDBusObjectPath &p : v.value<QList<QDBusObjectPath>>())
            paths << p.path();
        return paths;
    }
    if (v.metaType() != QMetaType::fromType<QDBusArgument>())
        return v;
    const QDBusArgument arg = v.value<QDBusArgument>();
    switch (arg.currentType()) {
    case QDBusArgument::MapType: {
        QVariantMap map;
        arg.beginMap();
        while (!arg.atEnd()) {
            arg.beginMapEntry();
            if (arg.atEnd()) { arg.endMapEntry(); break; }
            const QVariant key = plainDepth(arg.asVariant(), depth + 1);
            if (arg.atEnd()) { arg.endMapEntry(); break; }
            const QVariant value = plainDepth(arg.asVariant(), depth + 1);
            arg.endMapEntry();
            map.insert(key.toString(), value);
        }
        arg.endMap();
        return map;
    }
    case QDBusArgument::ArrayType: {
        if (arg.currentSignature() == "ay") {   // байты (SSID и т. п.) — одной строкой байтов
            QByteArray bytes;
            arg >> bytes;
            return bytes;
        }
        QVariantList list;
        arg.beginArray();
        while (!arg.atEnd())
            list << plainDepth(arg.asVariant(), depth + 1);
        arg.endArray();
        return list;
    }
    case QDBusArgument::StructureType: {
        QVariantList fields;
        arg.beginStructure();
        while (!arg.atEnd())
            fields << plainDepth(arg.asVariant(), depth + 1);
        arg.endStructure();
        return fields;
    }
    default:
        return plainDepth(arg.asVariant(), depth + 1);
    }
}

QVariant plain(const QVariant &v)
{
    return plainDepth(v, 0);
}

QVariantMap plainMap(const QVariant &v)
{
    QVariantMap map = plain(v).toMap();
    for (auto it = map.begin(); it != map.end(); ++it)
        *it = plain(*it);
    return map;
}
