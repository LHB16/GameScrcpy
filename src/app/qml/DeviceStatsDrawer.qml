pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import GameScrcpy.Theme
import GameScrcpy.Controls
import GameScrcpy.Icons
import GameScrcpy.App

Item {
    id: root

    property bool open: false
    property PhoneTelemetry telemetry: null
    property real maxHeight: 0

    signal closeRequested()
    signal popOutRequested()

    function toneColor(tone: string, normalColor: color): color {
        if (tone === "danger")
            return Theme.glass.onPictureBad
        if (tone === "warning")
            return Theme.glass.onPictureWarn
        return normalColor
    }

    objectName: "deviceStatsDrawer"
    visible: root.open && root.telemetry !== null
    implicitWidth: Theme.size.statsDrawerWidth
    implicitHeight: root.maxHeight > 0
                    ? Math.min(contentColumn.implicitHeight + 2 * Theme.space.sm, root.maxHeight)
                    : contentColumn.implicitHeight + 2 * Theme.space.sm

    component DrawerButton: Item {
        id: btn

        property string iconName: ""
        property string text: ""
        property string toolTip: ""
        property bool active: false
        property bool danger: false

        signal clicked()

        readonly property bool iconOnly: btn.text === ""
        readonly property color fg: btn.danger ? Theme.glass.onPictureBad
                                  : btn.active ? Theme.glass.onPictureOk
                                  : Theme.glass.onPictureText

        implicitHeight: Theme.size.buttonSmall
        implicitWidth: btn.iconOnly ? Theme.size.buttonSmall : btnRow.implicitWidth + 2 * Theme.space.xs

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius.sm
            color: btn.danger ? Theme.alpha(Theme.glass.onPictureBad, Theme.size.sparkArea)
                 : btn.active ? Theme.alpha(Theme.glass.onPictureOk, Theme.size.sparkArea)
                 : btnMouse.containsMouse ? Theme.glass.onPictureEdge
                 : Theme.glass.noPictureCard
            border.width: Theme.size.stroke
            border.color: btn.danger ? Theme.alpha(Theme.glass.onPictureBad, 0.4)
                        : btn.active ? Theme.alpha(Theme.glass.onPictureOk, 0.4)
                        : Theme.glass.onPictureEdge
        }

        RowLayout {
            id: btnRow

            anchors.centerIn: parent
            spacing: Theme.space.xxs

            Icon {
                visible: btn.iconName !== ""
                name: btn.iconName
                size: Theme.size.iconSmall
                color: btn.fg
            }

            Text {
                visible: btn.text !== ""
                textFormat: Text.PlainText
                text: btn.text
                color: btn.fg
                font: Theme.type.capMedium.font
            }
        }

        MouseArea {
            id: btnMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }

        Accessible.role: Accessible.Button
        Accessible.name: btn.text !== "" ? btn.text : btn.toolTip
        Accessible.onPressAction: btn.clicked()
    }

    component MetricRow: Rectangle {
        id: metric

        required property string label
        required property string value
        property string unit: ""
        property string detail: ""
        property var points: []
        property color lineColor: Theme.glass.onPictureOk
        property color valueColor: Theme.glass.onPictureText

        Layout.fillWidth: true
        radius: Theme.radius.sm
        color: Theme.glass.noPictureCard
        border.width: Theme.size.stroke
        border.color: Theme.glass.noPictureEdge
        implicitHeight: metricCol.implicitHeight + 2 * Theme.space.xs

        ColumnLayout {
            id: metricCol

            anchors.fill: parent
            anchors.margins: Theme.space.xs
            spacing: Theme.space.xxs

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xxs

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: metric.label
                    color: Theme.alpha(Theme.glass.onPictureText, 0.72)
                    font: Theme.type.capMedium.font
                    elide: Text.ElideRight
                }

                Text {
                    visible: metric.unit !== ""
                    textFormat: Text.PlainText
                    text: metric.unit
                    color: Theme.alpha(Theme.glass.onPictureText, 0.56)
                    font: Theme.type.cap.font
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xs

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
                    Layout.preferredWidth: Theme.size.statsDrawerSparkWidth
                    Layout.preferredHeight: Theme.size.statsDrawerSparkHeight
                    values: metric.points
                    color: metric.lineColor
                }
            }

            Text {
                Layout.fillWidth: true
                visible: metric.detail !== ""
                textFormat: Text.PlainText
                text: metric.detail
                color: Theme.alpha(Theme.glass.onPictureText, 0.62)
                font: Theme.type.cap.figures
                elide: Text.ElideRight
            }
        }
    }

    GlassPanel {
        anchors.fill: parent
        level: GlassPanel.Thick
        radius: Theme.radius.lg
        frosted: true
        outlined: false
        tintOverride: Theme.glass.onPicture
        shadowed: true
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius.lg
        color: "transparent"
        border.width: Theme.size.stroke
        border.color: Theme.glass.onPictureEdge
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        preventStealing: true
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => event.accepted = true
    }

    ColumnLayout {
        id: contentColumn

        anchors.fill: parent
        anchors.margins: Theme.space.sm
        spacing: Theme.space.xs

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.space.xs

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xxs

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xs

                    Text {
                        objectName: "statsDrawerTitle"
                        textFormat: Text.PlainText
                        text: qsTr("Device stats")
                        color: Theme.glass.onPictureText
                        font: Theme.type.capMedium.font
                        elide: Text.ElideRight
                    }

                    StatusPill {
                        onPicture: true
                        text: root.telemetry === null || !root.telemetry.online ? qsTr("Offline")
                              : root.telemetry.paused ? qsTr("Paused") : qsTr("Live")
                        tone: root.telemetry === null || !root.telemetry.online ? "idle"
                              : root.telemetry.paused ? "warn" : "ok"
                    }

                    StatusPill {
                        objectName: "statsDrawerLogPill"
                        onPicture: true
                        visible: root.telemetry !== null && root.telemetry.logging
                        text: root.telemetry !== null ? qsTr("REC %1").arg(root.telemetry.loggedSamples) : ""
                        tone: "bad"
                    }
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: root.telemetry !== null && root.telemetry.foregroundApp !== ""
                          ? root.telemetry.foregroundApp
                          : (root.telemetry !== null ? root.telemetry.phoneName : "")
                    color: Theme.alpha(Theme.glass.onPictureText, 0.62)
                    font: Theme.type.cap.font
                    elide: Text.ElideRight
                }
            }

            DrawerButton {
                objectName: "statsDrawerPopOutButton"
                iconName: "popout"
                toolTip: qsTr("Open in window")
                onClicked: root.popOutRequested()
            }

            DrawerButton {
                objectName: "statsDrawerCloseButton"
                iconName: "x"
                toolTip: qsTr("Close")
                onClicked: root.closeRequested()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.space.xs

            DrawerButton {
                objectName: "statsDrawerLogButton"
                Layout.fillWidth: true
                danger: root.telemetry !== null && root.telemetry.logging
                iconName: root.telemetry !== null && root.telemetry.logging ? "stop" : "record"
                text: root.telemetry !== null && root.telemetry.logging ? qsTr("Stop log") : qsTr("Start log")
                onClicked: if (root.telemetry !== null) root.telemetry.toggleLogging()
            }

            DrawerButton {
                objectName: "statsDrawerPauseButton"
                active: root.telemetry !== null && root.telemetry.paused
                iconName: root.telemetry !== null && root.telemetry.paused ? "play" : "pause"
                toolTip: root.telemetry !== null && root.telemetry.paused ? qsTr("Resume") : qsTr("Pause")
                onClicked: if (root.telemetry !== null) root.telemetry.togglePaused()
            }

            DrawerButton {
                objectName: "statsDrawerClearButton"
                iconName: "trash"
                toolTip: qsTr("Clear")
                onClicked: if (root.telemetry !== null) root.telemetry.clearHistory()
            }

            DrawerButton {
                objectName: "statsDrawerFolderButton"
                iconName: "folder"
                toolTip: qsTr("Open log folder")
                onClicked: if (root.telemetry !== null) root.telemetry.openLogFolder()
            }
        }

        Flickable {
            id: listFlick

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: metricsCol.implicitHeight
            clip: true
            contentWidth: width
            contentHeight: metricsCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: metricsCol

                width: listFlick.width
                spacing: Theme.space.xs

                MetricRow {
                    label: qsTr("Stream FPS")
                    unit: qsTr("fps")
                    value: root.telemetry !== null ? (root.telemetry.current.fpsValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.fpsDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.fpsSeries : []
                    lineColor: Theme.glass.onPictureOk
                }

                MetricRow {
                    label: qsTr("Bitrate")
                    unit: qsTr("Mb/s")
                    value: root.telemetry !== null ? (root.telemetry.current.bitrateValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.bitrateDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.bitrateSeries : []
                    lineColor: Theme.colors.info
                }

                MetricRow {
                    label: qsTr("Latency")
                    unit: qsTr("ms")
                    value: root.telemetry !== null ? (root.telemetry.current.latencyValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.latencyDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.latencySeries : []
                    lineColor: Theme.glass.onPictureLive
                }

                MetricRow {
                    label: qsTr("CPU load")
                    unit: "%"
                    value: root.telemetry !== null ? (root.telemetry.current.cpuValue ?? "—") : "—"
                    detail: qsTr("All cores")
                    points: root.telemetry !== null ? root.telemetry.cpuSeries : []
                    lineColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.cpuTone ?? "normal") : "normal",
                                              Theme.glass.onPictureLive)
                    valueColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.cpuTone ?? "normal") : "normal",
                                               Theme.glass.onPictureText)
                }

                MetricRow {
                    label: qsTr("CPU clock")
                    unit: qsTr("GHz")
                    value: root.telemetry !== null ? (root.telemetry.current.cpuFreqValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.cpuFreqDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.cpuFreqSeries : []
                    lineColor: Theme.colors.info
                }

                MetricRow {
                    label: qsTr("RAM")
                    unit: "%"
                    value: root.telemetry !== null ? (root.telemetry.current.ramValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.ramDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.ramSeries : []
                    lineColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.ramTone ?? "normal") : "normal",
                                              Theme.glass.onPictureOk)
                    valueColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.ramTone ?? "normal") : "normal",
                                               Theme.glass.onPictureText)
                }

                MetricRow {
                    label: qsTr("Battery & charge")
                    unit: "%"
                    value: root.telemetry !== null ? (root.telemetry.current.batteryValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.batteryDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.batterySeries : []
                    lineColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.batteryTone ?? "normal") : "normal",
                                              Theme.glass.onPictureOk)
                    valueColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.batteryTone ?? "normal") : "normal",
                                               Theme.glass.onPictureText)
                }

                MetricRow {
                    label: qsTr("Temperature")
                    unit: "°C"
                    value: root.telemetry !== null ? (root.telemetry.current.tempValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.tempDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.tempSeries : []
                    lineColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.tempTone ?? "normal") : "normal",
                                              Theme.glass.onPictureWarn)
                    valueColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.tempTone ?? "normal") : "normal",
                                               Theme.glass.onPictureText)
                }

                MetricRow {
                    label: qsTr("Refresh rate")
                    unit: qsTr("Hz")
                    value: root.telemetry !== null ? (root.telemetry.current.refreshValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.refreshDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.refreshSeries : []
                    lineColor: Theme.glass.onPictureLive
                }

                MetricRow {
                    label: qsTr("Phone network")
                    unit: root.telemetry !== null ? (root.telemetry.current.netUnit ?? qsTr("KB/s")) : qsTr("KB/s")
                    value: root.telemetry !== null ? (root.telemetry.current.netValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.netDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.netSeries : []
                    lineColor: Theme.colors.info
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.space.xxs

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: qsTr("Last 60 s · %1 / 120").arg(root.telemetry !== null ? root.telemetry.sampleCount : 0)
                color: Theme.alpha(Theme.glass.onPictureText, 0.56)
                font: Theme.type.cap.figures
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.telemetry !== null
                         && (root.telemetry.logging || root.telemetry.logFilePath !== ""
                             || root.telemetry.logError !== "")
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: root.telemetry !== null && root.telemetry.logError !== ""
                       ? Theme.glass.onPictureBad
                       : Theme.alpha(Theme.glass.onPictureText, 0.62)
                font: Theme.type.cap.figures
                text: root.telemetry === null ? ""
                      : root.telemetry.logError !== "" ? root.telemetry.logError
                      : root.telemetry.logging
                        ? qsTr("Recording CSV (%1 rows): %2").arg(root.telemetry.loggedSamples).arg(root.telemetry.logFilePath)
                        : qsTr("Saved CSV (%1 rows): %2").arg(root.telemetry.loggedSamples).arg(root.telemetry.logFilePath)
            }
        }
    }
}
