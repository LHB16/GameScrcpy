#pragma once

#include <gs/protocol/Messages.h>

#include <QElapsedTimer>
#include <QFile>
#include <QObject>
#include <QString>
#include <QTextStream>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include <cstddef>
#include <cstdint>
#include <deque>
#include <optional>

namespace gs::app {

struct TelemetryInput {
    bool online = false;
    bool hasTelemetry = false;
    QString phoneName;
    QString foregroundApp;
    bool foregroundGame = false;
    double streamFps = 0.0;
    double repeatedFps = 0.0;
    double bitrateMbps = 0.0;
    std::optional<double> latencyMs;
    std::optional<double> decodeMs;
    std::optional<double> encodeMs;
    std::optional<double> networkMs;
    std::optional<double> roundTripMs;
    double refreshHz = 0.0;
    std::optional<protocol::DeviceTelemetry> device;
};

class PhoneTelemetry final : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("Phone telemetry is opened from a phone")
    Q_PROPERTY(QString serial READ serial CONSTANT FINAL)
    Q_PROPERTY(QString phoneName READ phoneName NOTIFY changed FINAL)
    Q_PROPERTY(QString foregroundApp READ foregroundApp NOTIFY changed FINAL)
    Q_PROPERTY(bool foregroundGame READ foregroundGame NOTIFY changed FINAL)
    Q_PROPERTY(bool online READ online NOTIFY changed FINAL)
    Q_PROPERTY(bool hasTelemetry READ hasTelemetry NOTIFY changed FINAL)
    Q_PROPERTY(bool paused READ paused NOTIFY pausedChanged FINAL)
    Q_PROPERTY(bool alwaysOnTop READ alwaysOnTop NOTIFY alwaysOnTopChanged FINAL)
    Q_PROPERTY(bool logging READ logging NOTIFY loggingChanged FINAL)
    Q_PROPERTY(QString logFilePath READ logFilePath NOTIFY loggingChanged FINAL)
    Q_PROPERTY(QString logDirectory READ logDirectory CONSTANT FINAL)
    Q_PROPERTY(int loggedSamples READ loggedSamples NOTIFY loggingChanged FINAL)
    Q_PROPERTY(QString logError READ logError NOTIFY loggingChanged FINAL)
    Q_PROPERTY(int sampleCount READ sampleCount NOTIFY changed FINAL)
    Q_PROPERTY(int dischargeSign READ dischargeSign NOTIFY polarityChanged FINAL)
    Q_PROPERTY(QString currentPolarity READ currentPolarity NOTIFY polarityChanged FINAL)
    Q_PROPERTY(QVariantMap current READ current NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList fpsSeries READ fpsSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList bitrateSeries READ bitrateSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList latencySeries READ latencySeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList cpuSeries READ cpuSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList cpuFreqSeries READ cpuFreqSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList ramSeries READ ramSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList batterySeries READ batterySeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList tempSeries READ tempSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList refreshSeries READ refreshSeries NOTIFY changed FINAL)
    Q_PROPERTY(QVariantList netSeries READ netSeries NOTIFY changed FINAL)

public:
    enum class ChargeState : std::uint8_t { Discharging, Charging, Bypass, Draining };

    static constexpr std::size_t kMaxSamples = 120;
    static constexpr int kPeriodMs = 500;
    static constexpr int kFlushEverySamples = 10;
    static constexpr std::int64_t kPolarityThresholdMicroA = 50'000;
    static constexpr std::int64_t kBypassThresholdMicroA = 50'000;
    static constexpr int kPolarityConfirmSamples = 2;

    explicit PhoneTelemetry(QString serial, QString phoneName, QString logDirectory = QString(),
                            QObject* parent = nullptr);
    ~PhoneTelemetry() override;

    [[nodiscard]] QString serial() const { return m_serial; }
    [[nodiscard]] QString phoneName() const { return m_phoneName; }
    [[nodiscard]] QString foregroundApp() const { return m_foregroundApp; }
    [[nodiscard]] bool foregroundGame() const noexcept { return m_foregroundGame; }
    [[nodiscard]] bool online() const noexcept { return m_online; }
    [[nodiscard]] bool hasTelemetry() const noexcept { return m_hasTelemetry; }
    [[nodiscard]] bool paused() const noexcept { return m_paused; }
    [[nodiscard]] bool alwaysOnTop() const noexcept { return m_alwaysOnTop; }
    [[nodiscard]] bool logging() const noexcept { return m_logging; }
    [[nodiscard]] QString logFilePath() const { return m_logFilePath; }
    [[nodiscard]] QString logDirectory() const { return m_logDirectory; }
    [[nodiscard]] int loggedSamples() const noexcept { return m_loggedSamples; }
    [[nodiscard]] QString logError() const { return m_logError; }
    [[nodiscard]] int sampleCount() const noexcept { return m_sampleCount; }
    [[nodiscard]] int dischargeSign() const noexcept { return m_dischargeSign; }
    [[nodiscard]] QString currentPolarity() const noexcept;
    [[nodiscard]] QVariantMap current() const { return m_current; }

    [[nodiscard]] QVariantList fpsSeries() const { return toVariantList(m_fps); }
    [[nodiscard]] QVariantList bitrateSeries() const { return toVariantList(m_bitrate); }
    [[nodiscard]] QVariantList latencySeries() const { return toVariantList(m_latency); }
    [[nodiscard]] QVariantList cpuSeries() const { return toVariantList(m_cpu); }
    [[nodiscard]] QVariantList cpuFreqSeries() const { return toVariantList(m_cpuFreq); }
    [[nodiscard]] QVariantList ramSeries() const { return toVariantList(m_ram); }
    [[nodiscard]] QVariantList batterySeries() const { return toVariantList(m_battery); }
    [[nodiscard]] QVariantList tempSeries() const { return toVariantList(m_temp); }
    [[nodiscard]] QVariantList refreshSeries() const { return toVariantList(m_refresh); }
    [[nodiscard]] QVariantList netSeries() const { return toVariantList(m_net); }

    void record(const TelemetryInput& input);
    void setDischargeSign(int sign);

    Q_INVOKABLE void togglePaused();
    Q_INVOKABLE void setPaused(bool paused);
    Q_INVOKABLE void setAlwaysOnTop(bool on);
    Q_INVOKABLE bool startLogging(const QString& directory = QString());
    Q_INVOKABLE void stopLogging();
    Q_INVOKABLE void toggleLogging();
    Q_INVOKABLE void openLogFolder() const;
    Q_INVOKABLE void clearHistory();

    [[nodiscard]] static QString formatBytesPerSec(double bytesPerSec);
    [[nodiscard]] static QString formatRamMb(double usedMb, double totalMb);
    [[nodiscard]] static QString formatTempDeciC(int deciC);
    [[nodiscard]] static std::int64_t normalizeCurrentMicroA(std::int64_t rawMicroA, int dischargeSign) noexcept;
    [[nodiscard]] static ChargeState chargeState(bool charging, std::int64_t normalizedMicroA) noexcept;
    [[nodiscard]] static QString formatCurrentMa(std::int64_t currentMicroA);
    [[nodiscard]] static QString formatPowerWatts(std::int64_t currentMicroA, std::uint32_t voltageMv);
    [[nodiscard]] static QString batteryTone(
        int percent, bool charging,
        std::int64_t normalizedMicroA = protocol::DeviceTelemetry::kUnknownCurrent) noexcept;
    [[nodiscard]] static QString tempTone(std::optional<int> batteryDeciC, std::optional<int> cpuDeciC,
                                          std::optional<int> gpuDeciC, std::optional<int> skinDeciC) noexcept;
    [[nodiscard]] static QString loadTone(double percent, double warnAt, double dangerAt) noexcept;

signals:
    void changed();
    void pausedChanged();
    void alwaysOnTopChanged();
    void loggingChanged();
    void polarityChanged();
    void dischargeSignDetected(int sign);

private:
    static void pushSample(std::deque<double>& ring, double value);
    [[nodiscard]] static QVariantList toVariantList(const std::deque<double>& ring);
    [[nodiscard]] static QString sanitizeFilePart(const QString& value);
    [[nodiscard]] static QString csvEscape(const QString& value);
    [[nodiscard]] static QString buildLogFilePath(const QString& directory, const QString& label);
    void writeLogRow(const TelemetryInput& input);
    void observeDischargePolarity(bool charging, std::int64_t rawMicroA);

    const QString m_serial;
    const QString m_logDirectory;
    QString m_phoneName;
    QString m_foregroundApp;
    bool m_foregroundGame = false;
    bool m_online = false;
    bool m_hasTelemetry = false;
    bool m_paused = false;
    bool m_alwaysOnTop = false;
    bool m_logging = false;
    QString m_logFilePath;
    QString m_logError;
    int m_loggedSamples = 0;
    QFile m_logFile;
    QTextStream m_logStream;
    QElapsedTimer m_logTimer;
    int m_sampleCount = 0;
    int m_dischargeSign = 0;
    int m_pendingDischargeSign = 0;
    int m_pendingDischargeCount = 0;
    QVariantMap m_current;

    std::deque<double> m_fps;
    std::deque<double> m_bitrate;
    std::deque<double> m_latency;
    std::deque<double> m_cpu;
    std::deque<double> m_cpuFreq;
    std::deque<double> m_ram;
    std::deque<double> m_battery;
    std::deque<double> m_temp;
    std::deque<double> m_refresh;
    std::deque<double> m_net;
};

}
