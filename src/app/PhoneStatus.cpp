#include "PhoneStatus.h"

#include <QStringList>

#include <algorithm>
#include <array>

namespace gs::app {

namespace {

const QString kDash = QStringLiteral("—");

bool usableTelemetryText(const QVariantMap& telemetry, const QString& key, QString& out)
{
    const QString value = telemetry.value(key).toString();
    if (value.isEmpty() || value == kDash) {
        return false;
    }
    out = value;
    return true;
}

}

PhoneStatus PhoneStatus::of(const protocol::DeviceStatus& message)
{
    using protocol::DeviceStatus;
    PhoneStatus status;
    if (message.batteryPercent != DeviceStatus::kUnknownBattery) {
        status.batteryPercent = std::min<int>(message.batteryPercent, DeviceStatus::kMaxBattery);
    }
    status.charging = message.charging;
    if (message.temperatureDeciC != DeviceStatus::kUnknownTemperature) {
        status.temperatureDeciC = message.temperatureDeciC;
    }
    if (message.cpuPermille != DeviceStatus::kUnknownCpu) {
        status.cpuPermille = std::min<int>(message.cpuPermille, DeviceStatus::kMaxCpu);
    }
    return status;
}

QStringList PhoneStatus::parseTokens(const QString& list)
{
    QStringList tokens;
    const QStringList raw = list.split(u',', Qt::SkipEmptyParts);
    for (const QString& item : raw) {
        const QString trimmed = item.trimmed();
        if (!trimmed.isEmpty() && !tokens.contains(trimmed)) {
            tokens.append(trimmed);
        }
    }
    return tokens;
}

bool PhoneStatus::hasToken(const QString& list, const QString& token)
{
    return parseTokens(list).contains(token);
}

bool PhoneStatus::needsTelemetry(const QString& fields)
{
    static constexpr std::array<QLatin1StringView, 6> kTelemetryTokens{
        QLatin1StringView("ram"),     QLatin1StringView("fps"),     QLatin1StringView("bitrate"),
        QLatin1StringView("latency"), QLatin1StringView("refresh"), QLatin1StringView("net"),
    };
    const QStringList tokens = parseTokens(fields);
    return std::ranges::any_of(kTelemetryTokens, [&tokens](QLatin1StringView token) {
        return std::ranges::any_of(tokens, [token](const QString& item) { return item == token; });
    });
}

QString PhoneStatus::text() const
{
    return textFor(QString::fromLatin1(kDefaultFields));
}

QString PhoneStatus::textFor(const QString& fields, const QVariantMap& telemetry) const
{
    QStringList parts;
    const QStringList selected = parseTokens(fields);
    QString value;
    for (const QString& field : selected) {
        if (field == u"battery") {
            if (batteryPercent) {
                parts.append(tr("%1%").arg(*batteryPercent));
            } else if (usableTelemetryText(telemetry, QStringLiteral("batteryValue"), value)) {
                parts.append(tr("%1%").arg(value));
            }
        } else if (field == u"charging") {
            if (charging) {
                QString state;
                if (usableTelemetryText(telemetry, QStringLiteral("chargingStateText"), state)) {
                    parts.append(state);
                } else {
                    parts.append(tr("Charging"));
                }
            }
        } else if (field == u"temp") {
            if (temperatureDeciC) {
                parts.append(tr("%1 °C").arg(*temperatureDeciC / 10.0, 0, 'f', 1));
            } else if (usableTelemetryText(telemetry, QStringLiteral("tempValue"), value)) {
                parts.append(tr("%1 °C").arg(value));
            }
        } else if (field == u"cpu") {
            if (cpuPermille) {
                parts.append(tr("CPU %1%").arg((*cpuPermille + 5) / 10));
            } else if (usableTelemetryText(telemetry, QStringLiteral("cpuValue"), value)) {
                parts.append(tr("CPU %1%").arg(value));
            }
        } else if (field == u"ram") {
            if (usableTelemetryText(telemetry, QStringLiteral("ramValue"), value)) {
                parts.append(tr("RAM %1%").arg(value));
            }
        } else if (field == u"fps") {
            if (usableTelemetryText(telemetry, QStringLiteral("fpsValue"), value)) {
                parts.append(tr("%1 fps").arg(value));
            }
        } else if (field == u"bitrate") {
            if (usableTelemetryText(telemetry, QStringLiteral("bitrateValue"), value)) {
                parts.append(tr("%1 Mb/s").arg(value));
            }
        } else if (field == u"latency") {
            if (usableTelemetryText(telemetry, QStringLiteral("latencyValue"), value)) {
                parts.append(tr("%1 ms").arg(value));
            }
        } else if (field == u"refresh") {
            if (usableTelemetryText(telemetry, QStringLiteral("refreshValue"), value)) {
                parts.append(tr("%1 Hz").arg(value));
            }
        } else if (field == u"net") {
            if (usableTelemetryText(telemetry, QStringLiteral("netValue"), value)) {
                const QString unit = telemetry.value(QStringLiteral("netUnit"), tr("KB/s")).toString();
                parts.append(QStringLiteral("%1 %2").arg(value, unit));
            }
        }
    }
    return parts.join(QStringLiteral(" · "));
}

}
