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
    property bool settingsOpen: false
    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    property real boundMinX: 0
    property real boundMinY: 0
    property real boundMaxX: 0
    property real boundMaxY: 0

    readonly property string fieldsSetting: String(AppSettings.values["display.phoneStatusFields"] ?? "battery,charging,temp,cpu")
    readonly property string chartsSetting: String(AppSettings.values["display.phoneStatusCharts"]
                                                   ?? "fps,bitrate,latency,cpu,cpuFreq,ram,battery,temp,refresh,net")
    readonly property bool barPinned: AppSettings.values["display.phoneStatusPinned"] === true
    readonly property bool drawerPinned: AppSettings.values["display.statsDrawerPinned"] === true
    readonly property int savedDrawerOpacity: Math.max(0, Math.min(100,
                                                                   Number(AppSettings.values["display.statsDrawerOpacity"] ?? 60)))
    readonly property int drawerOpacity: root.draftOpacity >= 0 ? root.draftOpacity : root.savedDrawerOpacity
    readonly property real drawerAlpha: root.drawerOpacity / 100
    readonly property real drawerSurfaceScale: Math.min(1, root.drawerAlpha / Theme.glass.onPicture.a)

    property int draftOpacity: -1

    readonly property var fieldOptions: [
        { key: "battery", label: qsTr("Battery") },
        { key: "charging", label: qsTr("Charging") },
        { key: "temp", label: qsTr("Temp") },
        { key: "cpu", label: qsTr("CPU") },
        { key: "ram", label: qsTr("RAM") },
        { key: "fps", label: qsTr("FPS") },
        { key: "bitrate", label: qsTr("Bitrate") },
        { key: "latency", label: qsTr("Latency") },
        { key: "refresh", label: qsTr("Hz") },
        { key: "net", label: qsTr("Network") }
    ]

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

    readonly property int visibleChartCount: {
        let count = 0
        for (const item of root.chartOptions) {
            if (root.chartShown(item.key))
                ++count
        }
        return count
    }

    signal closeRequested()
    signal popOutRequested()

    function tokenList(raw: string): var {
        const out = []
        for (const part of raw.split(",")) {
            const trimmed = part.trim()
            if (trimmed !== "" && !out.includes(trimmed))
                out.push(trimmed)
        }
        return out
    }

    function hasToken(raw: string, key: string): bool {
        return root.tokenList(raw).includes(key)
    }

    function toggleToken(settingPath: string, raw: string, key: string) {
        const list = root.tokenList(raw)
        const at = list.indexOf(key)
        if (at >= 0)
            list.splice(at, 1)
        else
            list.push(key)
        AppSettings.setValue(settingPath, list.join(","))
    }

    function fieldShown(key: string): bool {
        return root.hasToken(root.fieldsSetting, key)
    }

    function chartShown(key: string): bool {
        return root.hasToken(root.chartsSetting, key)
    }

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

    component OptionChip: Item {
        id: chip

        required property string label
        property bool checked: false

        signal toggled()

        implicitHeight: Theme.size.pill
        implicitWidth: chipRow.implicitWidth + 2 * Theme.space.xs

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius.sm
            color: chip.checked ? Theme.alpha(Theme.glass.onPictureOk, Theme.size.sparkArea)
                 : chipMouse.containsMouse ? Theme.glass.onPictureEdge
                 : Theme.glass.noPictureCard
            border.width: Theme.size.stroke
            border.color: chip.checked ? Theme.alpha(Theme.glass.onPictureOk, 0.5)
                        : Theme.glass.onPictureEdge
        }

        RowLayout {
            id: chipRow

            anchors.centerIn: parent
            spacing: Theme.space.xxs

            Icon {
                visible: chip.checked
                name: "check"
                size: Theme.size.iconTiny
                color: Theme.glass.onPictureOk
            }

            Text {
                textFormat: Text.PlainText
                text: chip.label
                color: chip.checked ? Theme.glass.onPictureText : Theme.alpha(Theme.glass.onPictureText, 0.68)
                font: Theme.type.cap.font
            }
        }

        MouseArea {
            id: chipMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.toggled()
        }

        Accessible.role: Accessible.CheckBox
        Accessible.name: chip.label
        Accessible.checked: chip.checked
        Accessible.onPressAction: chip.toggled()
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
        property color detailColor: Theme.alpha(Theme.glass.onPictureText, 0.62)

        Layout.fillWidth: true
        radius: Theme.radius.sm
        color: Theme.alpha(Theme.glass.noPictureCard, Theme.glass.noPictureCard.a * root.drawerSurfaceScale)
        border.width: Theme.size.stroke
        border.color: Theme.alpha(Theme.glass.noPictureEdge, Theme.glass.noPictureEdge.a * root.drawerSurfaceScale)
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
                color: metric.detailColor
                font: Theme.type.cap.figures
                elide: Text.ElideRight
            }
        }
    }

    GlassPanel {
        anchors.fill: parent
        level: GlassPanel.Thick
        radius: Theme.radius.lg
        frosted: root.drawerOpacity > 0
        outlined: false
        tintOverride: Theme.alpha(Theme.glass.onPicture, 1.0)
        shadowed: root.drawerOpacity > 0
        opacity: root.drawerAlpha
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius.lg
        color: "transparent"
        border.width: Theme.size.stroke
        border.color: root.drawerPinned
                      ? Theme.colors.accentLine
                      : Theme.alpha(Theme.glass.onPictureEdge, Theme.glass.onPictureEdge.a * root.drawerSurfaceScale)
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.drawerPinned || root.settingsOpen
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        preventStealing: true
    }

    WheelHandler {
        enabled: !root.drawerPinned || root.settingsOpen
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => event.accepted = true
    }

    ColumnLayout {
        id: contentColumn

        anchors.fill: parent
        anchors.margins: Theme.space.sm
        spacing: Theme.space.xs

        Item {
            id: headerArea

            Layout.fillWidth: true
            implicitHeight: headerRow.implicitHeight

            MouseArea {
                id: headerDragMouse

                property real pressSceneX: 0
                property real pressSceneY: 0
                property real startX: 0
                property real startY: 0
                property bool moved: false

                anchors.fill: parent
                enabled: !root.drawerPinned
                acceptedButtons: Qt.LeftButton
                cursorShape: root.dragging ? Qt.ClosedHandCursor
                           : root.drawerPinned ? Qt.ArrowCursor
                           : Qt.OpenHandCursor
                preventStealing: true

                onPressed: mouse => {
                    const pt = mapToItem(root.parent, mouse.x, mouse.y)
                    pressSceneX = pt.x
                    pressSceneY = pt.y
                    startX = root.x
                    startY = root.y
                    moved = false
                }

                onPositionChanged: mouse => {
                    if (!(mouse.buttons & Qt.LeftButton) || root.drawerPinned)
                        return
                    const pt = mapToItem(root.parent, mouse.x, mouse.y)
                    const dx = pt.x - pressSceneX
                    const dy = pt.y - pressSceneY
                    if (!moved && Math.hypot(dx, dy) < Theme.space.xs)
                        return
                    moved = true
                    root.dragging = true
                    root.dragX = Math.max(root.boundMinX, Math.min(root.boundMaxX, startX + dx))
                    root.dragY = Math.max(root.boundMinY, Math.min(root.boundMaxY, startY + dy))
                }

                onReleased: {
                    if (moved && root.dragging) {
                        const spanX = root.boundMaxX - root.boundMinX
                        const spanY = root.boundMaxY - root.boundMinY
                        const px = spanX > 0 ? Math.round((root.dragX - root.boundMinX) * 1000 / spanX) : 1000
                        const py = spanY > 0 ? Math.round((root.dragY - root.boundMinY) * 1000 / spanY) : 0
                        root.dragging = false
                        AppSettings.setValues({
                                                  "display.statsDrawerX": Math.max(0, Math.min(1000, px)),
                                                  "display.statsDrawerY": Math.max(0, Math.min(1000, py))
                                              })
                        return
                    }
                    root.dragging = false
                }

                onCanceled: {
                    root.dragging = false
                    moved = false
                }
            }

            RowLayout {
                id: headerRow

                anchors.fill: parent
                spacing: Theme.space.xs

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xxs

                    Text {
                        objectName: "statsDrawerTitle"
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: qsTr("Device stats")
                        color: Theme.glass.onPictureText
                        font: Theme.type.capMedium.font
                        elide: Text.ElideRight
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
                    objectName: "statsDrawerPinButton"
                    active: root.drawerPinned
                    iconName: "pin"
                    toolTip: root.drawerPinned ? qsTr("Unpin panel") : qsTr("Pin panel (click through to screen)")
                    onClicked: {
                        const nextPinned = !root.drawerPinned
                        if (nextPinned)
                            root.settingsOpen = false
                        AppSettings.setValue("display.statsDrawerPinned", nextPinned)
                    }
                }

                DrawerButton {
                    objectName: "statsDrawerSettingsButton"
                    active: root.settingsOpen
                    iconName: "sliders"
                    toolTip: qsTr("Customize bar and charts")
                    onClicked: root.settingsOpen = !root.settingsOpen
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
        }

        Rectangle {
            objectName: "statsDrawerSettingsPanel"
            Layout.fillWidth: true
            visible: root.settingsOpen
            radius: Theme.radius.sm
            color: Theme.alpha(Theme.glass.onPicture, Math.max(Theme.glass.onPicture.a, root.drawerAlpha))
            border.width: Theme.size.stroke
            border.color: Theme.glass.onPictureEdge
            implicitHeight: settingsCol.implicitHeight + 2 * Theme.space.xs

            ColumnLayout {
                id: settingsCol

                anchors.fill: parent
                anchors.margins: Theme.space.xs
                spacing: Theme.space.xs

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xs

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: qsTr("Status bar")
                        color: Theme.alpha(Theme.glass.onPictureText, 0.78)
                        font: Theme.type.capMedium.font
                    }

                    DrawerButton {
                        objectName: "statsDrawerPinBarButton"
                        active: root.barPinned
                        iconName: "pin"
                        text: root.barPinned ? qsTr("Pinned") : qsTr("Pin")
                        onClicked: AppSettings.setValue("display.phoneStatusPinned", !root.barPinned)
                    }

                    DrawerButton {
                        objectName: "statsDrawerResetBarButton"
                        iconName: "reset"
                        toolTip: qsTr("Reset bar position")
                        onClicked: AppSettings.setValues({
                                                             "display.phoneStatusX": -1,
                                                             "display.phoneStatusY": -1
                                                         })
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.space.xxs

                    Repeater {
                        model: root.fieldOptions

                        delegate: OptionChip {
                            id: fieldChip

                            required property var modelData

                            objectName: "statsFieldChip"
                            label: String(fieldChip.modelData.label)
                            checked: root.fieldShown(String(fieldChip.modelData.key))
                            onToggled: root.toggleToken("display.phoneStatusFields", root.fieldsSetting,
                                                        String(fieldChip.modelData.key))
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.size.stroke
                    color: Theme.glass.onPictureEdge
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xs

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: qsTr("Charts")
                        color: Theme.alpha(Theme.glass.onPictureText, 0.78)
                        font: Theme.type.capMedium.font
                    }

                    DrawerButton {
                        objectName: "statsDrawerResetDrawerButton"
                        iconName: "reset"
                        toolTip: qsTr("Reset panel position")
                        onClicked: AppSettings.setValues({
                                                             "display.statsDrawerX": -1,
                                                             "display.statsDrawerY": -1
                                                         })
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.space.xxs

                    Repeater {
                        model: root.chartOptions

                        delegate: OptionChip {
                            id: chartChip

                            required property var modelData

                            objectName: "statsChartChip"
                            label: String(chartChip.modelData.label)
                            checked: root.chartShown(String(chartChip.modelData.key))
                            onToggled: root.toggleToken("display.phoneStatusCharts", root.chartsSetting,
                                                        String(chartChip.modelData.key))
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.size.stroke
                    color: Theme.glass.onPictureEdge
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xs

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: qsTr("Opacity")
                        color: Theme.alpha(Theme.glass.onPictureText, 0.78)
                        font: Theme.type.capMedium.font
                    }

                    Text {
                        objectName: "statsDrawerOpacityValue"
                        textFormat: Text.PlainText
                        text: qsTr("%1%").arg(root.drawerOpacity)
                        color: Theme.alpha(Theme.glass.onPictureText, 0.78)
                        font: Theme.type.cap.figures
                    }

                    DrawerButton {
                        objectName: "statsDrawerResetOpacityButton"
                        iconName: "reset"
                        toolTip: qsTr("Reset opacity")
                        onClicked: {
                            root.draftOpacity = -1
                            AppSettings.setValue("display.statsDrawerOpacity", 60)
                        }
                    }
                }

                Slider {
                    id: opacitySlider

                    objectName: "statsDrawerOpacitySlider"
                    Layout.fillWidth: true
                    from: 0
                    to: 100
                    stepSize: 5
                    showValue: false
                    value: root.savedDrawerOpacity
                    Accessible.name: qsTr("Opacity")
                    onMoved: value => {
                        root.draftOpacity = Math.round(value)
                    }
                    onValueEdited: value => {
                        const next = Math.max(0, Math.min(100, Math.round(value)))
                        root.draftOpacity = -1
                        AppSettings.setValue("display.statsDrawerOpacity", next)
                    }
                    onPressedChanged: {
                        if (!opacitySlider.pressed)
                            root.draftOpacity = -1
                    }
                }
            }
        }

        Flickable {
            id: listFlick

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: metricsCol.implicitHeight
            enabled: !root.drawerPinned || root.settingsOpen
            interactive: !root.drawerPinned || root.settingsOpen
            clip: true
            contentWidth: width
            contentHeight: metricsCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: metricsCol

                width: listFlick.width
                spacing: Theme.space.xs

                Text {
                    Layout.fillWidth: true
                    visible: root.visibleChartCount === 0
                    textFormat: Text.PlainText
                    text: qsTr("No charts selected. Open settings above to choose charts.")
                    color: Theme.alpha(Theme.glass.onPictureText, 0.62)
                    font: Theme.type.cap.font
                    wrapMode: Text.Wrap
                }

                MetricRow {
                    visible: root.chartShown("fps")
                    label: qsTr("Stream FPS")
                    unit: qsTr("fps")
                    value: root.telemetry !== null ? (root.telemetry.current.fpsValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.fpsDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.fpsSeries : []
                    lineColor: Theme.glass.onPictureOk
                }

                MetricRow {
                    visible: root.chartShown("bitrate")
                    label: qsTr("Bitrate")
                    unit: qsTr("Mb/s")
                    value: root.telemetry !== null ? (root.telemetry.current.bitrateValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.bitrateDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.bitrateSeries : []
                    lineColor: Theme.colors.info
                }

                MetricRow {
                    visible: root.chartShown("latency")
                    label: qsTr("Latency")
                    unit: qsTr("ms")
                    value: root.telemetry !== null ? (root.telemetry.current.latencyValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.latencyDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.latencySeries : []
                    lineColor: Theme.glass.onPictureLive
                }

                MetricRow {
                    visible: root.chartShown("cpu")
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
                    visible: root.chartShown("cpuFreq")
                    label: qsTr("CPU clock")
                    unit: qsTr("GHz")
                    value: root.telemetry !== null ? (root.telemetry.current.cpuFreqValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.cpuFreqDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.cpuFreqSeries : []
                    lineColor: Theme.colors.info
                }

                MetricRow {
                    visible: root.chartShown("ram")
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
                    visible: root.chartShown("battery")
                    label: qsTr("Battery & charge")
                    unit: "%"
                    value: root.telemetry !== null ? (root.telemetry.current.batteryValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.batteryDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.batterySeries : []
                    lineColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.batteryTone ?? "normal") : "normal",
                                              Theme.glass.onPictureOk)
                    valueColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.batteryTone ?? "normal") : "normal",
                                               Theme.glass.onPictureText)
                    detailColor: root.toneColor(root.telemetry !== null ? (root.telemetry.current.batteryTone ?? "normal") : "normal",
                                                Theme.alpha(Theme.glass.onPictureText, 0.62))
                }

                MetricRow {
                    visible: root.chartShown("temp")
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
                    visible: root.chartShown("refresh")
                    label: qsTr("Refresh rate")
                    unit: qsTr("Hz")
                    value: root.telemetry !== null ? (root.telemetry.current.refreshValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.refreshDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.refreshSeries : []
                    lineColor: Theme.glass.onPictureLive
                }

                MetricRow {
                    visible: root.chartShown("net")
                    label: qsTr("Phone network")
                    unit: root.telemetry !== null ? (root.telemetry.current.netUnit ?? qsTr("KB/s")) : qsTr("KB/s")
                    value: root.telemetry !== null ? (root.telemetry.current.netValue ?? "—") : "—"
                    detail: root.telemetry !== null ? (root.telemetry.current.netDetail ?? "") : ""
                    points: root.telemetry !== null ? root.telemetry.netSeries : []
                    lineColor: Theme.colors.info
                }
            }
        }

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: qsTr("Last 60 s · %1 / 120").arg(root.telemetry !== null ? root.telemetry.sampleCount : 0)
            color: Theme.alpha(Theme.glass.onPictureText, 0.56)
            font: Theme.type.cap.figures
            elide: Text.ElideRight
        }
    }
}
