#pragma once

#include <gs/protocol/Messages.h>

#include <QCoreApplication>
#include <QString>
#include <QStringList>
#include <QVariantMap>

#include <optional>

namespace gs::app {

struct PhoneStatus {
    static constexpr const char* kDefaultFields = "battery,charging,temp,cpu";
    static constexpr const char* kDefaultCharts = "fps,bitrate,latency,cpu,cpuFreq,ram,battery,temp,refresh,net";

    std::optional<int> batteryPercent;
    bool charging = false;
    std::optional<int> temperatureDeciC;
    std::optional<int> cpuPermille;

    [[nodiscard]] static PhoneStatus of(const protocol::DeviceStatus& message);
    [[nodiscard]] static QStringList parseTokens(const QString& list);
    [[nodiscard]] static bool hasToken(const QString& list, const QString& token);
    [[nodiscard]] static bool needsTelemetry(const QString& fields);
    [[nodiscard]] QString text() const;
    [[nodiscard]] QString textFor(const QString& fields, const QVariantMap& telemetry = {}) const;

    friend bool operator==(const PhoneStatus&, const PhoneStatus&) = default;

    Q_DECLARE_TR_FUNCTIONS(PhoneStatus)
};

}
