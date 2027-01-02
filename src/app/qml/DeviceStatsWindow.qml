pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import GameScrcpy.Theme
import GameScrcpy.Controls
import GameScrcpy.App

Window {
    id: root

    required property PhoneTelemetry telemetry

    readonly property string chartsSetting: String(AppSettings.values["display.phoneStatusCharts"]
                                                   ?? "fps,bitrate,latency,cpu,cpuFreq,ram,battery,temp,refresh,net")
    readonly property var chartOptions: [
        { key: "fps", label: qsTr("Stream FPS") },
        { key: "bitrate", label: qsTr("Bitrate") },
        { key: "latency", label: qsTr("Latency") },
        { key: "cpu", label: qsTr("CPU load") },
        { key: "cpuFreq", label: qsTr("CPU clock") },
        { key: "ram", label: qsTr("RAM") },
        { key: "battery", label: qsTr("Battery & charge") },
        { key: "temp", label: qsTr("Temperature") },
        { key: "refresh", label: qsTr("Refresh rate") },
        { key: "net", label: qsTr("Phone network") }
    ]

    function tokenList(raw: string): var {
        const out = []
        for (const part of raw.split(",")) {
            const trimmed = part.trim()
            if (trimmed !== "" && !out.includes(trimmed))
                out.push(trimmed)
        }
        return out
    }

    function chartShown(key: string): bool {
        return root.tokenList(root.chartsSetting).includes(key)
    }

    function toggleChart(key: string) {
        const list = root.tokenList(root.chartsSetting)
        const at = list.indexOf(key)
        if (at >= 0)
            list.splice(at, 1)
        else
            list.push(key)
        AppSettings.setValue("display.phoneStatusCharts", list.join(","))
    }

    function toneColor(tone: string, normalColor: color): color {
        if (tone === "danger")
            return Theme.colors.dangerText
        if (tone === "warning")
            return Theme.colors.warningText
        return normalColor
    }

    objectName: "deviceStatsWindow"
    width: Theme.size.statsWindowWidth
    height: Theme.size.statsWindowHeight
    minimumWidth: Theme.size.statsWindowMinWidth
    minimumHeight: Theme.size.statsWindowMinHeight
    visible: true
    title: qsTr("Device stats · %1").arg(root.telemetry.phoneName)
    color: Theme.glass.base
    flags: root.telemetry.alwaysOnTop ? (Qt.Window | Qt.WindowStaysOnTopHint) : Qt.Window

    Connections {
        target: root.telemetry

        function onAlwaysOnTopChanged() {
            if (root.visible) {
                root.show()
                root.raise()
            }
        }
    }

    AmbientBackdrop {
        objectName: "deviceStatsAmbience"
        z: -1
        anchors.fill: parent
        frostSource: true
    }

    component MetricCard: Rectangle {
        id: metric

        required property string label
        required property string value
        property string unit: ""
        property string detail: ""
        property var points: []
        property color lineColor: Theme.colors.accent
        property color valueColor: Theme.colors.textPrimary
        property color detailColor: Theme.colors.textTertiary

        radius: Theme.radius.md
        color: Theme.colors.bgRaised
        border.width: Theme.size.stroke
        border.color: Theme.colors.strokeSubtle
        implicitHeight: cardLayout.implicitHeight + 2 * Theme.space.md

        ColumnLayout {
            id: cardLayout

            anchors.fill: parent
            anchors.margins: Theme.space.md
            spacing: Theme.space.xs

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xs

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: metric.label
                    color: Theme.colors.textSecondary
                    font: Theme.type.capMedium.font
                    elide: Text.ElideRight
                }

                Text {
                    visible: metric.unit !== ""
                    textFormat: Text.PlainText
                    text: metric.unit
                    color: Theme.colors.textTertiary
                    font: Theme.type.cap.font
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.sm

                Text {
                    Layout.alignment: Qt.AlignBaseline
                    textFormat: Text.PlainText
                    text: metric.value
                    color: metric.valueColor
                    font: Theme.type.head.figures
                }

                Item {
                    Layout.fillWidth: true
                }

                Sparkline {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: Theme.size.sparkWidth
                    Layout.preferredHeight: Theme.size.sparkline
                    values: metric.points
                    color: metric.lineColor
                }
            }

            Text {
                Layout.fillWidth: true
                visible: metric.detail !== ""
                textFormat: Text.PlainText
                text: metric.detail
                color: metric.detailColor
                font: Theme.type.cap.figures
                elide: Text.ElideRight
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.space.lg
        spacing: Theme.space.md

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.space.sm

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xxs

                RowLayout {
                    spacing: Theme.space.xs

                    Text {
                        objectName: "statsPhoneName"
                        textFormat: Text.PlainText
                        text: root.telemetry.phoneName
                        color: Theme.colors.textPrimary
                        font: Theme.type.head.font
                        elide: Text.ElideRight
                    }

                    StatusPill {
                        text: !root.telemetry.online ? qsTr("Offline")
                              : root.telemetry.paused ? qsTr("Paused") : qsTr("Live")
                        tone: !root.telemetry.online ? "idle"
                              : root.telemetry.paused ? "warn" : "ok"
                    }

                    StatusPill {
                        objectName: "statsLogStatusPill"
                        visible: root.telemetry.logging
                        text: qsTr("Logging · %1").arg(root.telemetry.loggedSamples)
                        tone: "bad"
                    }
                }

                RowLayout {
                    spacing: Theme.space.xs

                    Text {
                        objectName: "statsForegroundApp"
                        Layout.maximumWidth: root.width - Theme.size.aiCard
                        textFormat: Text.PlainText
                        text: root.telemetry.foregroundApp !== "" ? root.telemetry.foregroundApp
                                                                  : qsTr("No active app reported")
                        color: Theme.colors.textSecondary
                        font: Theme.type.cap.font
                        elide: Text.ElideRight
                    }

                    Chip {
                        visible: root.telemetry.foregroundGame
                        iconName: "gamepad"
                        text: qsTr("Game")
                    }
                }
            }

            Button {
                objectName: "statsLogButton"
                small: true
                tone: root.telemetry.logging ? "danger" : "secondary"
                iconName: root.telemetry.logging ? "stop" : "record"
                text: root.telemetry.logging ? qsTr("Stop log") : qsTr("Start log")
                onClicked: root.telemetry.toggleLogging()
            }

            Button {
                objectName: "statsPinButton"
                small: true
                tone: root.telemetry.alwaysOnTop ? "primary" : "secondary"
                iconName: "pin"
                text: root.telemetry.alwaysOnTop ? qsTr("Pinned") : qsTr("Pin")
                onClicked: root.telemetry.setAlwaysOnTop(!root.telemetry.alwaysOnTop)
            }

            Button {
                objectName: "statsPauseButton"
                small: true
                tone: root.telemetry.paused ? "primary" : "secondary"
                iconName: root.telemetry.paused ? "play" : "pause"
                text: root.telemetry.paused ? qsTr("Resume") : qsTr("Pause")
                onClicked: root.telemetry.togglePaused()
            }

            Button {
                objectName: "statsChartsButton"
                small: true
                tone: chartsPopup.visible ? "primary" : "secondary"
                iconName: "sliders"
                text: qsTr("Charts")
                onClicked: {
                    if (chartsPopup.visible)
                        chartsPopup.close()
                    else
                        chartsPopup.open()
                }

                T.Popup {
                    id: chartsPopup

                    readonly property PopupFollower follower: PopupFollower {
                        target: chartsPopup
                        dismissible: true
                        pressOutside: PopupFollower.Closes
                    }

                    objectName: "statsChartsPopup"
                    x: parent.width - width
                    y: parent.height + Theme.space.xs
                    padding: Theme.space.sm
                    implicitWidth: Theme.size.appMenu
                    implicitHeight: chartsCol.implicitHeight + topPadding + bottomPadding
                    focus: true
                    modal: !chartsPopup.follower.passesInput
                    dim: false
                    closePolicy: T.Popup.CloseOnEscape

                    background: PopupSurface {
                        radius: Theme.radius.lg
                    }

                    contentItem: ColumnLayout {
                        id: chartsCol

                        spacing: Theme.space.xs

                        Repeater {
                            model: root.chartOptions

                            delegate: RowLayout {
                                id: chartRow

                                required property var modelData

                                Layout.fillWidth: true
                                spacing: Theme.space.sm

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: String(chartRow.modelData.label)
                                    color: Theme.colors.textPrimary
                                    font: Theme.type.small.font
                                }

                                Switch {
                                    checked: root.chartShown(String(chartRow.modelData.key))
                                    onToggled: root.toggleChart(String(chartRow.modelData.key))
                                }
                            }
                        }
                    }
                }
            }

            Button {
                objectName: "statsOpenLogFolderToolbarButton"
                small: true
                tone: "ghost"
                iconName: "folder"
                text: qsTr("Folder")
                onClicked: root.telemetry.openLogFolder()
            }

            Button {
                objectName: "statsClearButton"
                small: true
                tone: "ghost"
                iconName: "trash"
                text: qsTr("Clear")
                onClicked: root.telemetry.clearHistory()
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: grid.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            GridLayout {
                id: grid

                width: parent.width
                columns: root.width >= Theme.size.consoleWindowMinWidth ? 3 : 2
                columnSpacing: Theme.space.sm
                rowSpacing: Theme.space.sm

                MetricCard {
                    objectName: "statsFpsCard"
                    visible: root.chartShown("fps")
                    Layout.fillWidth: true
                    label: qsTr("Stream FPS")
                    unit: qsTr("fps")
                    value: root.telemetry.current.fpsValue ?? "—"
                    detail: root.telemetry.current.fpsDetail ?? ""
                    points: root.telemetry.fpsSeries
                    lineColor: Theme.colors.success
                }

                MetricCard {
                    objectName: "statsBitrateCard"
                    visible: root.chartShown("bitrate")
                    Layout.fillWidth: true
                    label: qsTr("Bitrate")
                    unit: qsTr("Mb/s")
                    value: root.telemetry.current.bitrateValue ?? "—"
                    detail: root.telemetry.current.bitrateDetail ?? ""
                    points: root.telemetry.bitrateSeries
                    lineColor: Theme.colors.info
                }

                MetricCard {
                    objectName: "statsLatencyCard"
                    visible: root.chartShown("latency")
                    Layout.fillWidth: true
                    label: qsTr("Latency")
                    unit: qsTr("ms")
                    value: root.telemetry.current.latencyValue ?? "—"
                    detail: root.telemetry.current.latencyDetail ?? ""
                    points: root.telemetry.latencySeries
                    lineColor: Theme.colors.accent
                }

                MetricCard {
                    objectName: "statsCpuCard"
                    visible: root.chartShown("cpu")
                    Layout.fillWidth: true
                    label: qsTr("CPU load")
                    unit: "%"
                    value: root.telemetry.current.cpuValue ?? "—"
                    detail: qsTr("All cores")
                    points: root.telemetry.cpuSeries
                    lineColor: root.toneColor(root.telemetry.current.cpuTone ?? "normal", Theme.colors.accent)
                    valueColor: root.toneColor(root.telemetry.current.cpuTone ?? "normal", Theme.colors.textPrimary)
                }

                MetricCard {
                    objectName: "statsCpuFreqCard"
                    visible: root.chartShown("cpuFreq")
                    Layout.fillWidth: true
                    label: qsTr("CPU clock")
                    unit: qsTr("GHz")
                    value: root.telemetry.current.cpuFreqValue ?? "—"
                    detail: root.telemetry.current.cpuFreqDetail ?? ""
                    points: root.telemetry.cpuFreqSeries
                    lineColor: Theme.colors.info
                }

                MetricCard {
                    objectName: "statsRamCard"
                    visible: root.chartShown("ram")
                    Layout.fillWidth: true
                    label: qsTr("RAM")
                    unit: "%"
                    value: root.telemetry.current.ramValue ?? "—"
                    detail: root.telemetry.current.ramDetail ?? ""
                    points: root.telemetry.ramSeries
                    lineColor: root.toneColor(root.telemetry.current.ramTone ?? "normal", Theme.colors.success)
                    valueColor: root.toneColor(root.telemetry.current.ramTone ?? "normal", Theme.colors.textPrimary)
                }

                MetricCard {
                    objectName: "statsBatteryCard"
                    visible: root.chartShown("battery")
                    Layout.fillWidth: true
                    label: qsTr("Battery & charge")
                    unit: "%"
                    value: root.telemetry.current.batteryValue ?? "—"
                    detail: root.telemetry.current.batteryDetail ?? ""
                    points: root.telemetry.batterySeries
                    lineColor: root.toneColor(root.telemetry.current.batteryTone ?? "normal", Theme.colors.success)
                    valueColor: root.toneColor(root.telemetry.current.batteryTone ?? "normal", Theme.colors.textPrimary)
                    detailColor: root.toneColor(root.telemetry.current.batteryTone ?? "normal", Theme.colors.textTertiary)
                }

                MetricCard {
                    objectName: "statsTempCard"
                    visible: root.chartShown("temp")
                    Layout.fillWidth: true
                    label: qsTr("Temperature")
                    unit: "°C"
                    value: root.telemetry.current.tempValue ?? "—"
                    detail: root.telemetry.current.tempDetail ?? ""
                    points: root.telemetry.tempSeries
                    lineColor: root.toneColor(root.telemetry.current.tempTone ?? "normal", Theme.colors.warning)
                    valueColor: root.toneColor(root.telemetry.current.tempTone ?? "normal", Theme.colors.textPrimary)
                }

                MetricCard {
                    objectName: "statsRefreshCard"
                    visible: root.chartShown("refresh")
                    Layout.fillWidth: true
                    label: qsTr("Refresh rate")
                    unit: qsTr("Hz")
                    value: root.telemetry.current.refreshValue ?? "—"
                    detail: root.telemetry.current.refreshDetail ?? ""
                    points: root.telemetry.refreshSeries
                    lineColor: Theme.colors.accent
                }

                MetricCard {
                    objectName: "statsNetCard"
                    visible: root.chartShown("net")
                    Layout.fillWidth: true
                    Layout.columnSpan: grid.columns
                    label: qsTr("Phone network")
                    unit: root.telemetry.current.netUnit ?? qsTr("KB/s")
                    value: root.telemetry.current.netValue ?? "—"
                    detail: root.telemetry.current.netDetail ?? ""
                    points: root.telemetry.netSeries
                    lineColor: Theme.colors.info
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.space.xxs

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: qsTr("Last 60 s · sampled every 500 ms (%1 / 120)").arg(root.telemetry.sampleCount)
                    color: Theme.colors.textTertiary
                    font: Theme.type.cap.figures
                }

                Text {
                    visible: !root.telemetry.hasTelemetry
                    textFormat: Text.PlainText
                    text: qsTr("Extended phone telemetry is unavailable on this connection")
                    color: Theme.colors.textTertiary
                    font: Theme.type.cap.font
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xs
                visible: root.telemetry.logging || root.telemetry.logFilePath !== "" || root.telemetry.logError !== ""

                Text {
                    objectName: "statsLogPath"
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: root.telemetry.logError !== "" ? Theme.colors.dangerText : Theme.colors.textTertiary
                    font: Theme.type.cap.figures
                    text: root.telemetry.logError !== ""
                          ? root.telemetry.logError
                          : root.telemetry.logging
                            ? qsTr("Recording CSV (%1 rows): %2").arg(root.telemetry.loggedSamples).arg(root.telemetry.logFilePath)
                            : qsTr("Saved CSV (%1 rows): %2").arg(root.telemetry.loggedSamples).arg(root.telemetry.logFilePath)
                }

                Button {
                    objectName: "statsOpenLogFolderButton"
                    small: true
                    tone: "ghost"
                    iconName: "folder"
                    text: qsTr("Open folder")
                    onClicked: root.telemetry.openLogFolder()
                }
            }
        }
    }
}
