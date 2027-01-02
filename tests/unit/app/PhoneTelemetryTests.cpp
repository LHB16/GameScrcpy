#include "PhoneTelemetry.h"

#include <doctest/doctest.h>

#include <QFile>
#include <QList>
#include <QStringList>
#include <QTemporaryDir>

#include <algorithm>
#include <cmath>

using gs::app::PhoneTelemetry;
using gs::app::TelemetryInput;
using gs::protocol::DeviceTelemetry;

namespace {

TelemetryInput sampleInput(int step)
{
    TelemetryInput input;
    input.online = true;
    input.hasTelemetry = true;
    input.phoneName = QStringLiteral("Pixel 9");
    input.foregroundApp = QStringLiteral("com.example.game");
    input.foregroundGame = true;
    input.streamFps = 60.0 + (step % 5);
    input.bitrateMbps = 12.5;
    input.latencyMs = 24.0;
    input.decodeMs = 3.2;
    input.encodeMs = 6.1;
    input.networkMs = 4.0;
    input.roundTripMs = 2.5;
    input.refreshHz = 120.0;

    DeviceTelemetry dev;
    dev.batteryPercent = static_cast<std::uint8_t>(std::clamp(80 - step / 10, 0, 100));
    dev.charging = false;
    dev.batteryTempDeciC = 365;
    dev.batteryCurrentMicroA = -1'200'000;
    dev.batteryVoltageMv = 4000;
    dev.cpuTempDeciC = 540;
    dev.gpuTempDeciC = 490;
    dev.skinTempDeciC = 380;
    dev.cpuPermille = static_cast<std::uint16_t>(300 + (step % 400));
    dev.cpuFreqKhz = 2'800'000;
    dev.cpuAvgFreqKhz = 1'750'000;
    dev.ramTotalKb = 12'000'000;
    dev.ramUsedKb = 6'000'000;
    dev.peakRefreshMilliHz = 120'000;
    dev.netRxBytesPerSec = 512'000;
    dev.netTxBytesPerSec = 128'000;
    input.device = dev;
    return input;
}

}

TEST_CASE("PhoneTelemetry retains the last 60 seconds (120 samples) per series")
{
    PhoneTelemetry model(QStringLiteral("ABC"), QStringLiteral("Pixel 9"));
    for (int i = 0; i < 150; ++i) {
        model.record(sampleInput(i));
    }
    CHECK_EQ(model.sampleCount(), static_cast<int>(PhoneTelemetry::kMaxSamples));
    CHECK_EQ(model.fpsSeries().size(), static_cast<qsizetype>(PhoneTelemetry::kMaxSamples));
    CHECK_EQ(model.cpuSeries().size(), static_cast<qsizetype>(PhoneTelemetry::kMaxSamples));
    CHECK_EQ(model.ramSeries().size(), static_cast<qsizetype>(PhoneTelemetry::kMaxSamples));
    CHECK_EQ(model.netSeries().size(), static_cast<qsizetype>(PhoneTelemetry::kMaxSamples));
    CHECK_EQ(model.current().value(QStringLiteral("ramValue")).toString(), QStringLiteral("50"));
    CHECK_EQ(model.current().value(QStringLiteral("cpuFreqValue")).toString(), QStringLiteral("2.80"));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-1200.0 mA")));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-4.8 W")));
    CHECK_EQ(model.dischargeSign(), -1);
    CHECK_EQ(model.currentPolarity(), QStringLiteral("standard"));
}

TEST_CASE("PhoneTelemetry pause keeps samples and clearHistory resets them")
{
    PhoneTelemetry model(QStringLiteral("ABC"), QStringLiteral("Pixel 9"));
    model.record(sampleInput(0));
    model.record(sampleInput(1));
    CHECK_EQ(model.sampleCount(), 2);

    model.setPaused(true);
    TelemetryInput pausedUpdate = sampleInput(2);
    pausedUpdate.foregroundApp = QStringLiteral("com.example.other");
    model.record(pausedUpdate);
    CHECK_EQ(model.sampleCount(), 2);
    CHECK_EQ(model.foregroundApp(), QStringLiteral("com.example.other"));

    model.clearHistory();
    CHECK_EQ(model.sampleCount(), 0);
    CHECK(model.fpsSeries().isEmpty());
}

TEST_CASE("PhoneTelemetry formats unknown telemetry cleanly without NaN samples")
{
    PhoneTelemetry model(QStringLiteral("ABC"), QStringLiteral("Pixel 9"));
    TelemetryInput input;
    input.online = true;
    input.hasTelemetry = true;
    input.phoneName = QStringLiteral("Pixel 9");
    input.streamFps = 30.0;
    input.device = DeviceTelemetry{};
    model.record(input);

    CHECK_EQ(model.current().value(QStringLiteral("cpuValue")).toString(), QStringLiteral("—"));
    CHECK_EQ(model.current().value(QStringLiteral("ramValue")).toString(), QStringLiteral("—"));
    CHECK_EQ(model.current().value(QStringLiteral("tempValue")).toString(), QStringLiteral("—"));
    CHECK_EQ(model.current().value(QStringLiteral("netValue")).toString(), QStringLiteral("—"));
    CHECK(model.cpuSeries().isEmpty());
    CHECK(model.ramSeries().isEmpty());
    CHECK_EQ(model.fpsSeries().size(), 1);
}

TEST_CASE("PhoneTelemetry formats units and alert tones")
{
    CHECK_EQ(PhoneTelemetry::formatBytesPerSec(512.0), QStringLiteral("512 B/s"));
    CHECK_EQ(PhoneTelemetry::formatBytesPerSec(4096.0), QStringLiteral("4 KB/s"));
    CHECK_EQ(PhoneTelemetry::formatBytesPerSec(2.0 * 1024.0 * 1024.0), QStringLiteral("2.0 MB/s"));
    CHECK_EQ(PhoneTelemetry::formatPowerWatts(-2'500'000, 4000), QStringLiteral("-10.0 W"));
    CHECK_EQ(PhoneTelemetry::formatPowerWatts(2'500'000, 4000), QStringLiteral("+10.0 W"));
    CHECK_EQ(PhoneTelemetry::formatPowerWatts(-10, 4000), QStringLiteral("0.0 W"));
    CHECK_EQ(PhoneTelemetry::formatCurrentMa(0), QStringLiteral("0.0"));
    CHECK_EQ(PhoneTelemetry::formatCurrentMa(-10), QStringLiteral("0.0"));
    CHECK_EQ(PhoneTelemetry::formatCurrentMa(10), QStringLiteral("0.0"));
    CHECK_EQ(PhoneTelemetry::formatCurrentMa(-1'234'500), QStringLiteral("-1234.5"));
    CHECK_EQ(PhoneTelemetry::formatCurrentMa(1'234'500), QStringLiteral("+1234.5"));
    CHECK_EQ(PhoneTelemetry::formatCurrentMa(DeviceTelemetry::kUnknownCurrent), QStringLiteral("—"));
    CHECK_EQ(PhoneTelemetry::batteryTone(10, false), QStringLiteral("danger"));
    CHECK_EQ(PhoneTelemetry::batteryTone(10, true), QStringLiteral("normal"));
    CHECK_EQ(PhoneTelemetry::batteryTone(10, true, 1'000'000), QStringLiteral("normal"));
    CHECK_EQ(PhoneTelemetry::batteryTone(80, true, 40'000), QStringLiteral("normal"));
    CHECK_EQ(PhoneTelemetry::batteryTone(80, true, -300'000), QStringLiteral("warning"));
    CHECK_EQ(PhoneTelemetry::batteryTone(20, false), QStringLiteral("warning"));
    CHECK_EQ(PhoneTelemetry::tempTone(410, std::nullopt, std::nullopt, std::nullopt), QStringLiteral("warning"));
    CHECK_EQ(PhoneTelemetry::tempTone(std::nullopt, 880, std::nullopt, std::nullopt), QStringLiteral("danger"));
    CHECK_EQ(PhoneTelemetry::loadTone(92.0, 75.0, 90.0), QStringLiteral("danger"));
}

TEST_CASE("PhoneTelemetry records decimal battery current and streams CSV logs cleanly")
{
    QTemporaryDir temp;
    REQUIRE(temp.isValid());

    PhoneTelemetry model(QStringLiteral("ABC"), QStringLiteral("Xiaomi 17T Pro"), temp.path());
    REQUIRE(model.startLogging());
    CHECK(model.logging());
    CHECK(model.logError().isEmpty());

    TelemetryInput input = sampleInput(0);
    input.foregroundApp = QStringLiteral("com.example,game");
    input.device->batteryCurrentMicroA = -1'234'567;
    input.device->batteryVoltageMv = 4000;
    model.record(input);
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-1234.6 mA")));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-4.9 W")));
    CHECK_EQ(model.loggedSamples(), 1);

    model.setPaused(true);
    model.record(sampleInput(1));
    CHECK_EQ(model.loggedSamples(), 1);

    model.clearHistory();
    CHECK(model.logging());
    CHECK_EQ(model.loggedSamples(), 1);

    model.stopLogging();
    CHECK(!model.logging());
    CHECK(!model.logFilePath().isEmpty());

    QFile file(model.logFilePath());
    REQUIRE(file.open(QIODevice::ReadOnly | QIODevice::Text));
    const QString content = QString::fromUtf8(file.readAll());
    const QStringList lines = content.split(u'\n', Qt::SkipEmptyParts);
    REQUIRE_EQ(lines.size(), 2);
    CHECK_EQ(lines.at(0).split(u',').size(), 32);
    CHECK(lines.at(0).startsWith(QStringLiteral("timestamp_iso,elapsed_s,online,")));
    CHECK(lines.at(1).contains(QStringLiteral("\"com.example,game\"")));
    CHECK(lines.at(1).contains(QStringLiteral(",-1234.567,4000,-4.938,")));
}

TEST_CASE("PhoneTelemetry auto-detects inverted current polarity and classifies charging states")
{
    QTemporaryDir temp;
    REQUIRE(temp.isValid());

    PhoneTelemetry model(QStringLiteral("INV"), QStringLiteral("Inverted Phone"), temp.path());
    QList<int> detected;
    QObject::connect(&model, &PhoneTelemetry::dischargeSignDetected, &model,
                     [&detected](int sign) { detected.append(sign); });

    TelemetryInput input = sampleInput(0);
    input.device->charging = false;
    input.device->batteryCurrentMicroA = 40'000;
    model.record(input);
    CHECK_EQ(model.dischargeSign(), 0);
    CHECK(detected.isEmpty());

    input.device->batteryCurrentMicroA = 1'200'000;
    model.record(input);
    CHECK_EQ(model.dischargeSign(), 0);
    CHECK(detected.isEmpty());
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("+1200.0 mA")));

    REQUIRE(model.startLogging());
    input.device->batteryCurrentMicroA = 1'250'000;
    model.record(input);
    CHECK_EQ(model.dischargeSign(), 1);
    CHECK_EQ(model.currentPolarity(), QStringLiteral("inverted"));
    REQUIRE_EQ(detected.size(), 1);
    CHECK_EQ(detected.at(0), 1);
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-1250.0 mA")));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-5.0 W")));
    CHECK_EQ(model.current().value(QStringLiteral("chargingState")).toString(), QStringLiteral("discharging"));

    input.device->charging = true;
    input.device->batteryCurrentMicroA = -2'000'000;
    input.device->batteryVoltageMv = 4200;
    model.record(input);
    CHECK_EQ(model.current().value(QStringLiteral("chargingState")).toString(), QStringLiteral("charging"));
    CHECK_EQ(model.current().value(QStringLiteral("chargingStateText")).toString(), QStringLiteral("Charging"));
    CHECK_EQ(model.current().value(QStringLiteral("batteryTone")).toString(), QStringLiteral("normal"));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("+2000.0 mA")));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("+8.4 W")));

    input.device->batteryCurrentMicroA = -41'000;
    input.device->batteryVoltageMv = 4200;
    model.record(input);
    CHECK_EQ(model.current().value(QStringLiteral("chargingState")).toString(), QStringLiteral("bypass"));
    CHECK_EQ(model.current().value(QStringLiteral("chargingStateText")).toString(), QStringLiteral("Bypass"));
    CHECK_EQ(model.current().value(QStringLiteral("batteryTone")).toString(), QStringLiteral("normal"));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("+41.0 mA")));

    input.device->batteryPercent = DeviceTelemetry::kUnknownBattery;
    input.device->batteryCurrentMicroA = 500'000;
    input.device->batteryVoltageMv = 4000;
    model.record(input);
    CHECK_EQ(model.current().value(QStringLiteral("chargingState")).toString(), QStringLiteral("draining"));
    CHECK_EQ(model.current().value(QStringLiteral("chargingStateText")).toString(), QStringLiteral("Draining"));
    CHECK_EQ(model.current().value(QStringLiteral("batteryTone")).toString(), QStringLiteral("warning"));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-500.0 mA")));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-2.0 W")));

    model.stopLogging();
    QFile file(model.logFilePath());
    REQUIRE(file.open(QIODevice::ReadOnly | QIODevice::Text));
    const QStringList lines = QString::fromUtf8(file.readAll()).split(u'\n', Qt::SkipEmptyParts);
    REQUIRE_EQ(lines.size(), 5);
    CHECK(lines.at(1).contains(QStringLiteral(",-1250.000,4000,-5.000,")));
    CHECK(lines.at(2).contains(QStringLiteral(",2000.000,4200,8.400,")));
    CHECK(lines.at(4).contains(QStringLiteral(",-500.000,4000,-2.000,")));
}

TEST_CASE("PhoneTelemetry applies persisted polarity immediately")
{
    PhoneTelemetry model(QStringLiteral("SAVED"), QStringLiteral("Saved Phone"));
    model.setDischargeSign(1);
    TelemetryInput input = sampleInput(0);
    input.device->charging = true;
    input.device->batteryCurrentMicroA = 600'000;
    input.device->batteryVoltageMv = 4000;
    model.record(input);
    CHECK_EQ(model.current().value(QStringLiteral("chargingState")).toString(), QStringLiteral("draining"));
    CHECK_EQ(model.current().value(QStringLiteral("batteryTone")).toString(), QStringLiteral("warning"));
    CHECK(model.current().value(QStringLiteral("batteryDetail")).toString().contains(QStringLiteral("-600.0 mA")));
}
