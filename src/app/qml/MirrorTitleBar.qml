pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import GameScrcpy.Theme
import GameScrcpy.Controls
import GameScrcpy.Icons
import GameScrcpy.App

Item {
    id: bar

    required property string serial
    property string name
    property string detail
    property string iconName: "phone"
    property bool shown: true
    property bool fullScreen: false
    property bool menuShown: true
    property bool sizeShown: true
    property var sizeState: ({})
    readonly property int titleHeight: Theme.size.mirrorTitle
    readonly property alias minimizeButton: minimizeCaption
    readonly property alias maximizeButton: maximizeCaption
    readonly property alias closeButton: closeCaption
    readonly property alias sizeButton: sizeTrigger
    readonly property alias menuButton: moreButton
    readonly property alias captionsWidth: captions.width
    readonly property bool sizePopupOpen: sizePopup.visible

    signal closeWanted()

    function closePopups() {
        sizePopup.close()
        moreMenu.close()
    }

    function refreshSizeState() {
        bar.sizeState = DeviceManager.windowSizeState(bar.serial) ?? ({})
        sizePopup.draftWidth = Number(bar.sizeState.width ?? 0)
        sizePopup.draftHeight = Number(bar.sizeState.height ?? 0)
    }

    function applySize(width: int, height: int) {
        if (DeviceManager.setWindowSize(bar.serial, width, height)) {
            sizePopup.close()
        }
    }

    height: titleHeight
    opacity: shown ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.motion.fast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motion.standard
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.glass.mirrorBar
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.bottom
        height: Theme.size.stroke
        color: Theme.glass.divider
    }

    CommandState {
        id: settingsCommand

        command: "device.settings"
        target: bar.serial
    }

    CommandState {
        id: mainWindowCommand

        command: "app.mainWindow"
    }

    CommandState {
        id: pixelPerfectCommand

        command: "mirror.pixelPerfect"
        target: bar.serial
    }

    CommandState {
        id: disconnectCommand

        command: "device.disconnect"
        target: bar.serial
    }

    Row {
        id: lead

        x: Theme.size.mirrorTitleLead
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.sm + Theme.space.xxs

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: bar.iconName
            color: Theme.colors.textSecondary
        }

        Text {
            id: nameText

            objectName: "mirrorTitleName"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth,
                            Math.max(0, (sizeTrigger.visible ? sizeTrigger.x
                                         : moreButton.visible ? moreButton.x : captions.x)
                                        - lead.x - Theme.space.xxl - detailText.implicitWidth))
            textFormat: Text.PlainText
            text: bar.name
            elide: Text.ElideRight
            color: Theme.colors.textPrimary
            font: Theme.type.smallStrong.font
        }

        Text {
            id: detailText

            objectName: "mirrorTitleDetail"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth,
                            Math.max(0, (sizeTrigger.visible ? sizeTrigger.x
                                         : moreButton.visible ? moreButton.x : captions.x)
                                        - lead.x - nameText.width - Theme.space.xxl))
            visible: bar.detail !== ""
            textFormat: Text.PlainText
            text: bar.detail
            elide: Text.ElideRight
            color: Theme.colors.textTertiary
            font: Theme.type.cap.font
        }
    }

    ToolbarButton {
        id: sizeTrigger

        objectName: "mirrorTitleSize"
        anchors.right: moreButton.visible ? moreButton.left : captions.left
        anchors.rightMargin: moreButton.visible ? Theme.space.xs : Theme.space.sm + Theme.space.xxs
        anchors.verticalCenter: parent.verticalCenter
        visible: bar.sizeShown
        iconName: "fit"
        text: qsTr("Size")
        selected: sizePopup.visible
        onClicked: {
            if (sizePopup.visible)
                sizePopup.close()
            else
                sizePopup.open()
        }

        T.Popup {
            id: sizePopup

            property int draftWidth: 0
            property int draftHeight: 0
            readonly property bool canResize: bar.sizeState.enabled !== false
            readonly property bool independent: bar.sizeState.independent === true
            readonly property bool followWindow: bar.sizeState.followWindow === true
            readonly property int screenWidth: Number(bar.sizeState.screenWidth ?? 0)
            readonly property int screenHeight: Number(bar.sizeState.screenHeight ?? 0)
            readonly property var landscapePresets: [
                { w: 1280, h: 720, label: "1280×720" },
                { w: 1600, h: 900, label: "1600×900" },
                { w: 1920, h: 1080, label: "1920×1080" },
                { w: 2560, h: 1440, label: "2560×1440" }
            ]
            readonly property var portraitPresets: [
                { w: 540, h: 960, label: "540×960" },
                { w: 720, h: 1280, label: "720×1280" },
                { w: 1080, h: 1920, label: "1080×1920" }
            ]
            readonly property PopupFollower follower: PopupFollower {
                target: sizePopup
                dismissible: true
                pressOutside: PopupFollower.Closes
            }

            function applyInputs() {
                const parsedWidth = widthField.numbers.parse(widthField.text)
                const parsedHeight = heightField.numbers.parse(heightField.text)
                const w = Number.isNaN(parsedWidth) ? sizePopup.draftWidth : Math.round(parsedWidth)
                const h = Number.isNaN(parsedHeight) ? sizePopup.draftHeight : Math.round(parsedHeight)
                if (w < 320 || w > 8192 || h < 320 || h > 8192)
                    return
                bar.applySize(w, h)
            }

            objectName: "mirrorSizePopup"
            x: sizeTrigger.width - width
            y: sizeTrigger.height + Theme.space.xs
            implicitWidth: Theme.size.trayMenu
            implicitHeight: implicitContentHeight + topPadding + bottomPadding
            padding: Theme.space.md
            focus: true
            modal: !sizePopup.follower.passesInput
            dim: false
            closePolicy: T.Popup.CloseOnEscape
            onAboutToShow: bar.refreshSizeState()

            background: PopupSurface {
                radius: Theme.radius.lg
            }

            contentItem: ColumnLayout {
                spacing: Theme.space.sm

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.sm

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: qsTr("Window size")
                        color: Theme.colors.textPrimary
                        font: Theme.type.smallStrong.font
                    }

                    Text {
                        objectName: "mirrorSizeCurrent"
                        visible: sizePopup.draftWidth > 0 && sizePopup.draftHeight > 0
                        textFormat: Text.PlainText
                        text: qsTr("%1×%2").arg(sizePopup.draftWidth).arg(sizePopup.draftHeight)
                        color: Theme.colors.textTertiary
                        font: Theme.type.cap.figures
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: Theme.space.xs
                    rowSpacing: Theme.space.xs

                    Repeater {
                        model: sizePopup.landscapePresets

                        delegate: Button {
                            required property var modelData

                            objectName: "sizePreset"
                            Layout.fillWidth: true
                            tiny: true
                            enabled: sizePopup.canResize
                            text: String(modelData.label)
                            onClicked: bar.applySize(Number(modelData.w), Number(modelData.h))
                        }
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: Theme.space.xs
                    rowSpacing: Theme.space.xs

                    Repeater {
                        model: sizePopup.portraitPresets

                        delegate: Button {
                            required property var modelData

                            objectName: "sizePresetPortrait"
                            Layout.fillWidth: true
                            tiny: true
                            enabled: sizePopup.canResize
                            text: String(modelData.label)
                            onClicked: bar.applySize(Number(modelData.w), Number(modelData.h))
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xs

                    NumberField {
                        id: widthField

                        objectName: "sizeWidthField"
                        Layout.fillWidth: true
                        dense: true
                        enabled: sizePopup.canResize
                        value: sizePopup.draftWidth
                        numbers: NumberScale {
                            minimum: 320
                            maximum: 8192
                            step: 8
                        }
                        onSubmitted: val => sizePopup.draftWidth = Math.round(val)
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: "×"
                        color: Theme.colors.textTertiary
                        font: Theme.type.small.font
                    }

                    NumberField {
                        id: heightField

                        objectName: "sizeHeightField"
                        Layout.fillWidth: true
                        dense: true
                        enabled: sizePopup.canResize
                        value: sizePopup.draftHeight
                        numbers: NumberScale {
                            minimum: 320
                            maximum: 8192
                            step: 8
                        }
                        onSubmitted: val => sizePopup.draftHeight = Math.round(val)
                    }

                    Button {
                        objectName: "sizeApply"
                        tiny: true
                        tone: "primary"
                        enabled: sizePopup.canResize
                        text: qsTr("Apply")
                        onClicked: sizePopup.applyInputs()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space.xs

                    Button {
                        objectName: "sizeSwap"
                        Layout.fillWidth: true
                        tiny: true
                        iconName: "rotate-cw"
                        enabled: sizePopup.canResize && sizePopup.draftWidth > 0 && sizePopup.draftHeight > 0
                        text: qsTr("Swap")
                        onClicked: bar.applySize(sizePopup.draftHeight, sizePopup.draftWidth)
                    }

                    Button {
                        objectName: "sizeMatchScreen"
                        Layout.fillWidth: true
                        tiny: true
                        iconName: "monitor"
                        enabled: sizePopup.canResize && sizePopup.screenWidth > 0 && sizePopup.screenHeight > 0
                        text: qsTr("Match screen")
                        onClicked: {
                            if (DeviceManager.matchScreenSize(bar.serial))
                                sizePopup.close()
                        }
                    }

                    Button {
                        objectName: "sizeActual"
                        Layout.fillWidth: true
                        tiny: true
                        iconName: "max"
                        enabled: pixelPerfectCommand.enabled
                        text: qsTr("1:1")
                        onClicked: {
                            pixelPerfectCommand.trigger()
                            sizePopup.close()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.size.stroke
                    visible: sizePopup.independent
                    color: Theme.glass.divider
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: sizePopup.independent
                    spacing: Theme.space.sm

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: qsTr("Follow the window")
                        color: Theme.colors.textSecondary
                        font: Theme.type.small.font
                    }

                    Switch {
                        objectName: "sizeFollowWindow"
                        checked: sizePopup.followWindow
                        onToggled: on => {
                            DeviceManager.setFollowWindowSize(bar.serial, on)
                            bar.refreshSizeState()
                        }
                    }
                }
            }
        }
    }

    ToolbarButton {
        id: moreButton

        objectName: "mirrorTitleMore"
        anchors.right: captions.left
        anchors.rightMargin: Theme.space.sm + Theme.space.xxs
        anchors.verticalCenter: parent.verticalCenter
        visible: bar.menuShown
        iconName: "dots"
        text: qsTr("This phone")
        selected: moreMenu.visible
        onClicked: moreMenu.open()

        Menu {
            id: moreMenu

            objectName: "mirrorTitleMenu"
            x: moreButton.width - width
            y: moreButton.height + Theme.space.xs

            CommandMenuItem {
                iconName: "gear"
                commandState: settingsCommand
            }
            CommandMenuItem {
                iconName: "home"
                commandState: mainWindowCommand
            }
            MenuSeparator {
            }
            CommandMenuItem {
                iconName: "x"
                danger: true
                commandState: disconnectCommand
            }
        }
    }

    Row {
        id: captions

        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height
        visible: !bar.fullScreen

        CaptionButton {
            id: minimizeCaption

            height: captions.height
            iconName: "minus"
            description: qsTr("Minimize")
            onClicked: bar.Window.window.showMinimized()
        }

        CaptionButton {
            id: maximizeCaption

            readonly property bool maximized: bar.Window.visibility === Window.Maximized

            height: captions.height
            iconName: "stop"
            description: maximized ? qsTr("Restore") : qsTr("Maximize")
            onClicked: {
                if (maximized)
                    bar.Window.window.showNormal()
                else
                    bar.Window.window.showMaximized()
            }
        }

        CaptionButton {
            id: closeCaption

            height: captions.height
            iconName: "x"
            destructive: true
            description: qsTr("Close")
            onClicked: bar.closeWanted()
        }
    }
}
