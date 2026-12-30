#include "PhoneTelemetry.h"

#include <QStringList>

#include <algorithm>
#include <cmath>
#include <utility>

namespace gs::app {

namespace {

const QString kDash = QStringLiteral("—");

QString toneName(const char* value)
{
    return QString::fromLatin1(value);
}

std::optional<int> knownTemp(std::int16_t deciC)
{
    if (deciC == protocol::DeviceTelemetry::kUnknownTemperature) {
        return std::nullopt;
    }
    return deciC;
}

}

PhoneTelemetry::PhoneTelemetry(QString serial, QString phoneName, QObject* parent)
    : QObject(parent), m_serial(std::move(serial)), m_phoneName(std::move(phoneName))
{
}

void PhoneTelemetry::pushSample(std::deque<double>& ring, double value)
{
    if (!std::isfinite(value)) {
        return;
    }
    ring.push_back(value);
    if (ring.size() > kMaxSamples) {
        ring.pop_front();
    }
}

QVariantList PhoneTelemetry::toVariantList(const std::deque<double>& ring)
{
    QVariantList list;
    list.reserve(static_cast<qsizetype>(ring.size()));
    for (double value : ring) {
        list.append(value);
    }
    return list;
}

QString PhoneTelemetry::formatBytesPerSec(double bytesPerSec)
{
    if (!std::isfinite(bytesPerSec) || bytesPerSec < 0) {
        return kDash;
    }
    if (bytesPerSec >= 1024.0 * 1024.0) {
        return QStringLiteral("%1 MB/s").arg(bytesPerSec / (1024.0 * 1024.0), 0, 'f', 1);
    }
    if (bytesPerSec >= 1024.0) {
        return QStringLiteral("%1 KB/s").arg(bytesPerSec / 1024.0, 0, 'f', 0);
    }
    return QStringLiteral("%1 B/s").arg(std::llround(bytesPerSec));
}

QString PhoneTelemetry::formatRamMb(double usedMb, double totalMb)
{
    if (!std::isfinite(usedMb) || !std::isfinite(totalMb) || totalMb <= 0) {
        return kDash;
    }
    if (totalMb >= 1024.0) {
        return QStringLiteral("%1 / %2 GB").arg(usedMb / 1024.0, 0, 'f', 1).arg(totalMb / 1024.0, 0, 'f', 1);
    }
    return QStringLiteral("%1 / %2 MB").arg(std::llround(usedMb)).arg(std::llround(totalMb));
}

QString PhoneTelemetry::formatTempDeciC(int deciC)
{
    return QStringLiteral("%1 °C").arg(deciC / 10.0, 0, 'f', 1);
}

QString PhoneTelemetry::formatPowerWatts(std::int64_t currentMicroA, std::uint32_t voltageMv)
{
    if (currentMicroA == protocol::DeviceTelemetry::kUnknownCurrent ||
        voltageMv == protocol::DeviceTelemetry::kUnknownVoltage) {
        return kDash;
    }
    const double watts = std::abs(static_cast<double>(currentMicroA)) * static_cast<double>(voltageMv) / 1.0e9;
    return QStringLiteral("%1 W").arg(watts, 0, 'f', 1);
}

QString PhoneTelemetry::batteryTone(int percent, bool charging) noexcept
{
    if (charging || percent < 0) {
        return toneName("normal");
    }
    if (percent < 15) {
        return toneName("danger");
    }
    if (percent < 25) {
        return toneName("warning");
    }
    return toneName("normal");
}

QString PhoneTelemetry::tempTone(std::optional<int> batteryDeciC, std::optional<int> cpuDeciC,
                                 std::optional<int> gpuDeciC, std::optional<int> skinDeciC) noexcept
{
    const bool danger = (batteryDeciC && *batteryDeciC >= 450) || (skinDeciC && *skinDeciC >= 460) ||
                        (cpuDeciC && *cpuDeciC >= 850) || (gpuDeciC && *gpuDeciC >= 850);
    if (danger) {
        return toneName("danger");
    }
    const bool warning = (batteryDeciC && *batteryDeciC >= 400) || (skinDeciC && *skinDeciC >= 420) ||
                         (cpuDeciC && *cpuDeciC >= 750) || (gpuDeciC && *gpuDeciC >= 750);
    return toneName(warning ? "warning" : "normal");
}

QString PhoneTelemetry::loadTone(double percent, double warnAt, double dangerAt) noexcept
{
    if (!std::isfinite(percent)) {
        return toneName("normal");
    }
    if (percent >= dangerAt) {
        return toneName("danger");
    }
    if (percent >= warnAt) {
        return toneName("warning");
    }
    return toneName("normal");
}

void PhoneTelemetry::record(const TelemetryInput& input)
{
    m_phoneName = input.phoneName;
    m_foregroundApp = input.foregroundApp;
    m_foregroundGame = input.foregroundGame;
    m_online = input.online;
    m_hasTelemetry = input.hasTelemetry;

    if (m_paused) {
        emit changed();
        return;
    }

    QVariantMap snap;

    const double fps = std::max(0.0, input.streamFps);
    const double bitrate = std::max(0.0, input.bitrateMbps);
    snap.insert(QStringLiteral("fpsValue"), QString::number(std::llround(fps)));
    snap.insert(QStringLiteral("fpsDetail"),
                input.repeatedFps >= 0.5 ? tr("Repeated %1 fps").arg(std::llround(input.repeatedFps))
                                         : tr("Stream frame rate"));
    pushSample(m_fps, fps);

    snap.insert(QStringLiteral("bitrateValue"), QString::number(bitrate, 'f', 1));
    snap.insert(QStringLiteral("bitrateDetail"), tr("Video stream"));
    pushSample(m_bitrate, bitrate);

    const std::optional<double> primaryLatency = input.latencyMs;
    if (primaryLatency && std::isfinite(*primaryLatency)) {
        snap.insert(QStringLiteral("latencyValue"), QString::number(std::llround(*primaryLatency)));
        pushSample(m_latency, *primaryLatency);
    } else {
        snap.insert(QStringLiteral("latencyValue"), kDash);
    }
    QStringList latencyParts;
    if (input.encodeMs) {
        latencyParts.append(tr("Enc %1").arg(*input.encodeMs, 0, 'f', 1));
    }
    if (input.decodeMs) {
        latencyParts.append(tr("Dec %1").arg(*input.decodeMs, 0, 'f', 1));
    }
    if (input.networkMs) {
        latencyParts.append(tr("Net %1").arg(*input.networkMs, 0, 'f', 1));
    }
    if (input.roundTripMs) {
        latencyParts.append(tr("RTT %1").arg(*input.roundTripMs, 0, 'f', 1));
    }
    snap.insert(QStringLiteral("latencyDetail"),
                latencyParts.isEmpty() ? tr("Capture to display (ms)") : latencyParts.join(QStringLiteral(" · ")));

    double shownRefresh = input.refreshHz;
    std::optional<double> peakRefresh;
    if (input.device) {
        const auto& dev = *input.device;
        if (dev.peakRefreshMilliHz > 0) {
            peakRefresh = static_cast<double>(dev.peakRefreshMilliHz) / 1000.0;
            if (shownRefresh <= 0) {
                shownRefresh = *peakRefresh;
            }
        }
    }
    if (shownRefresh > 0) {
        snap.insert(QStringLiteral("refreshValue"), QString::number(std::llround(shownRefresh)));
        pushSample(m_refresh, shownRefresh);
    } else {
        snap.insert(QStringLiteral("refreshValue"), kDash);
    }
    snap.insert(QStringLiteral("refreshDetail"),
                peakRefresh ? tr("Peak %1 Hz").arg(std::llround(*peakRefresh)) : tr("Display refresh"));

    using protocol::DeviceTelemetry;
    if (input.device) {
        const auto& dev = *input.device;

        if (dev.cpuPermille != DeviceTelemetry::kUnknownCpu) {
            const double cpuPct = std::min<int>(dev.cpuPermille, DeviceTelemetry::kMaxCpu) / 10.0;
            snap.insert(QStringLiteral("cpuValue"), QString::number(std::llround(cpuPct)));
            snap.insert(QStringLiteral("cpuTone"), loadTone(cpuPct, 75.0, 90.0));
            pushSample(m_cpu, cpuPct);
        } else {
            snap.insert(QStringLiteral("cpuValue"), kDash);
            snap.insert(QStringLiteral("cpuTone"), toneName("normal"));
        }

        if (dev.cpuFreqKhz > 0) {
            const double maxGhz = static_cast<double>(dev.cpuFreqKhz) / 1'000'000.0;
            const double avgGhz = static_cast<double>(dev.cpuAvgFreqKhz) / 1'000'000.0;
            snap.insert(QStringLiteral("cpuFreqValue"), QString::number(maxGhz, 'f', 2));
            snap.insert(QStringLiteral("cpuFreqDetail"),
                        dev.cpuAvgFreqKhz > 0 ? tr("Avg %1 GHz").arg(avgGhz, 0, 'f', 2) : tr("Peak core clock"));
            pushSample(m_cpuFreq, maxGhz);
        } else {
            snap.insert(QStringLiteral("cpuFreqValue"), kDash);
            snap.insert(QStringLiteral("cpuFreqDetail"), tr("Unavailable on this phone"));
        }

        if (dev.ramTotalKb > 0) {
            const double usedMb = static_cast<double>(dev.ramUsedKb) / 1024.0;
            const double totalMb = static_cast<double>(dev.ramTotalKb) / 1024.0;
            const double ramPct = std::clamp(usedMb * 100.0 / totalMb, 0.0, 100.0);
            snap.insert(QStringLiteral("ramValue"), QString::number(std::llround(ramPct)));
            snap.insert(QStringLiteral("ramDetail"), formatRamMb(usedMb, totalMb));
            snap.insert(QStringLiteral("ramTone"), loadTone(ramPct, 80.0, 90.0));
            pushSample(m_ram, ramPct);
        } else {
            snap.insert(QStringLiteral("ramValue"), kDash);
            snap.insert(QStringLiteral("ramDetail"), tr("Unavailable on this phone"));
            snap.insert(QStringLiteral("ramTone"), toneName("normal"));
        }

        if (dev.batteryPercent != DeviceTelemetry::kUnknownBattery) {
            const int pct = std::min<int>(dev.batteryPercent, DeviceTelemetry::kMaxBattery);
            snap.insert(QStringLiteral("batteryValue"), QString::number(pct));
            snap.insert(QStringLiteral("batteryTone"), batteryTone(pct, dev.charging));
            pushSample(m_battery, pct);
        } else {
            snap.insert(QStringLiteral("batteryValue"), kDash);
            snap.insert(QStringLiteral("batteryTone"), toneName("normal"));
        }
        QStringList powerParts;
        if (dev.charging) {
            powerParts.append(tr("Charging"));
        }
        if (dev.batteryCurrentMicroA != DeviceTelemetry::kUnknownCurrent) {
            powerParts.append(tr("%1 mA").arg(std::llround(std::abs(static_cast<double>(dev.batteryCurrentMicroA)) / 1000.0)));
        }
        if (dev.batteryVoltageMv != DeviceTelemetry::kUnknownVoltage) {
            powerParts.append(tr("%1 mV").arg(dev.batteryVoltageMv));
        }
        const QString watts = formatPowerWatts(dev.batteryCurrentMicroA, dev.batteryVoltageMv);
        if (watts != kDash) {
            powerParts.append(watts);
        }
        snap.insert(QStringLiteral("batteryDetail"),
                    powerParts.isEmpty() ? tr("Battery level") : powerParts.join(QStringLiteral(" · ")));

        const std::optional<int> batTemp = knownTemp(dev.batteryTempDeciC);
        const std::optional<int> cpuTemp = knownTemp(dev.cpuTempDeciC);
        const std::optional<int> gpuTemp = knownTemp(dev.gpuTempDeciC);
        const std::optional<int> skinTemp = knownTemp(dev.skinTempDeciC);
        const std::optional<int> headlineTemp = batTemp ? batTemp : (skinTemp ? skinTemp : (cpuTemp ? cpuTemp : gpuTemp));
        if (headlineTemp) {
            snap.insert(QStringLiteral("tempValue"), QString::number(*headlineTemp / 10.0, 'f', 1));
            pushSample(m_temp, *headlineTemp / 10.0);
        } else {
            snap.insert(QStringLiteral("tempValue"), kDash);
        }
        snap.insert(QStringLiteral("tempTone"), tempTone(batTemp, cpuTemp, gpuTemp, skinTemp));
        QStringList tempParts;
        if (batTemp) {
            tempParts.append(tr("Bat %1").arg(formatTempDeciC(*batTemp)));
        }
        if (cpuTemp) {
            tempParts.append(tr("CPU %1").arg(formatTempDeciC(*cpuTemp)));
        }
        if (gpuTemp) {
            tempParts.append(tr("GPU %1").arg(formatTempDeciC(*gpuTemp)));
        }
        if (skinTemp) {
            tempParts.append(tr("Skin %1").arg(formatTempDeciC(*skinTemp)));
        }
        snap.insert(QStringLiteral("tempDetail"),
                    tempParts.isEmpty() ? tr("Battery / CPU / GPU / Skin") : tempParts.join(QStringLiteral(" · ")));

        const bool rxKnown = dev.netRxBytesPerSec != DeviceTelemetry::kUnknownNetRate;
        const bool txKnown = dev.netTxBytesPerSec != DeviceTelemetry::kUnknownNetRate;
        if (rxKnown || txKnown) {
            const double rx = rxKnown ? static_cast<double>(dev.netRxBytesPerSec) : 0.0;
            const double tx = txKnown ? static_cast<double>(dev.netTxBytesPerSec) : 0.0;
            const double totalKbs = (rx + tx) / 1024.0;
            snap.insert(QStringLiteral("netValue"),
                        totalKbs >= 1024.0 ? QString::number(totalKbs / 1024.0, 'f', 1)
                                           : QString::number(std::llround(totalKbs)));
            snap.insert(QStringLiteral("netUnit"), totalKbs >= 1024.0 ? tr("MB/s") : tr("KB/s"));
            snap.insert(QStringLiteral("netDetail"),
                        tr("↓ %1 · ↑ %2").arg(rxKnown ? formatBytesPerSec(rx) : kDash,
                                              txKnown ? formatBytesPerSec(tx) : kDash));
            pushSample(m_net, totalKbs);
        } else {
            snap.insert(QStringLiteral("netValue"), kDash);
            snap.insert(QStringLiteral("netUnit"), tr("KB/s"));
            snap.insert(QStringLiteral("netDetail"), tr("Waiting for next sample"));
        }
    } else {
        snap.insert(QStringLiteral("cpuValue"), kDash);
        snap.insert(QStringLiteral("cpuTone"), toneName("normal"));
        snap.insert(QStringLiteral("cpuFreqValue"), kDash);
        snap.insert(QStringLiteral("cpuFreqDetail"), input.hasTelemetry ? tr("Waiting for device") : tr("Unavailable"));
        snap.insert(QStringLiteral("ramValue"), kDash);
        snap.insert(QStringLiteral("ramDetail"), input.hasTelemetry ? tr("Waiting for device") : tr("Unavailable"));
        snap.insert(QStringLiteral("ramTone"), toneName("normal"));
        snap.insert(QStringLiteral("batteryValue"), kDash);
        snap.insert(QStringLiteral("batteryTone"), toneName("normal"));
        snap.insert(QStringLiteral("batteryDetail"), input.hasTelemetry ? tr("Waiting for device") : tr("Unavailable"));
        snap.insert(QStringLiteral("tempValue"), kDash);
        snap.insert(QStringLiteral("tempTone"), toneName("normal"));
        snap.insert(QStringLiteral("tempDetail"), input.hasTelemetry ? tr("Waiting for device") : tr("Unavailable"));
        snap.insert(QStringLiteral("netValue"), kDash);
        snap.insert(QStringLiteral("netUnit"), tr("KB/s"));
        snap.insert(QStringLiteral("netDetail"), input.hasTelemetry ? tr("Waiting for device") : tr("Unavailable"));
    }

    m_current = std::move(snap);
    m_sampleCount = std::min(m_sampleCount + 1, static_cast<int>(kMaxSamples));
    emit changed();
}

void PhoneTelemetry::togglePaused()
{
    setPaused(!m_paused);
}

void PhoneTelemetry::setPaused(bool paused)
{
    if (m_paused == paused) {
        return;
    }
    m_paused = paused;
    emit pausedChanged();
}

void PhoneTelemetry::setAlwaysOnTop(bool on)
{
    if (m_alwaysOnTop == on) {
        return;
    }
    m_alwaysOnTop = on;
    emit alwaysOnTopChanged();
}

void PhoneTelemetry::clearHistory()
{
    m_fps.clear();
    m_bitrate.clear();
    m_latency.clear();
    m_cpu.clear();
    m_cpuFreq.clear();
    m_ram.clear();
    m_battery.clear();
    m_temp.clear();
    m_refresh.clear();
    m_net.clear();
    m_sampleCount = 0;
    emit changed();
}

}
