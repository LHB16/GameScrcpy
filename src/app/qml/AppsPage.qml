pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Templates as T
import GameScrcpy.Theme
import GameScrcpy.Controls
import GameScrcpy.Icons
import GameScrcpy.App

Item {
    id: page

    required property string serial
    property string target
    property string openSerial: ""
    property string openTarget: ""
    readonly property string selected: AppCatalog.current
    readonly property string selectedLabel: AppCatalog.currentApp.label ?? ""
    readonly property bool canLaunch: selected !== "" && AppCatalog.ready && AppCatalog.currentApp.enabled === true
    readonly property bool canInstall: AppCatalog.canInstall
    readonly property var tones: ["orange", "azure", "teal", "lime", "rose", "amber", "violet"]

    signal back()

    component AppTile: Item {
        id: tile

        required property string packageName
        required property string label
        required property string iconUrl
        required property bool appEnabled
        required property bool checked
        readonly property bool chosen: AppCatalog.selecting ? checked : page.selected === packageName

        objectName: "appTile"
        width: grid.cellWidth
        height: grid.cellHeight
        Accessible.role: Accessible.ListItem
        Accessible.name: label
        Accessible.description: appEnabled ? "" : qsTr("Disabled")
        Accessible.selected: chosen
        Accessible.checkable: AppCatalog.selecting
        Accessible.checked: checked
        Accessible.onPressAction: tile.activate()

        function activate() {
            if (AppCatalog.selecting) {
                AppCatalog.toggleChecked(tile.packageName)
                return
            }
            page.choose(tile.packageName)
            page.launch(false)
        }

        FocusRing {
            objectName: "appTileFocus"
            visible: tile.GridView.isCurrentItem && grid.activeFocus
            baseRadius: Theme.radius.lg
        }

        Rectangle {
            width: grid.tileWidth
            height: grid.tileHeight
            radius: Theme.radius.lg
            color: tile.chosen ? Theme.colors.stateSelected : hover.hovered ? Theme.colors.stateHover
                                                                           : "transparent"
        }

        Item {
            id: art

            x: (grid.tileWidth - width) / 2
            y: Theme.size.appTilePadV
            width: Theme.size.appIcon
            height: Theme.size.appIcon
            opacity: tile.appEnabled ? 1 : Theme.disabledOpacity

            Shadows {
                anchors.fill: parent
                radius: Theme.radius.appIcon
                specs: Theme.glass.appIconShadowSpec
            }

            Rectangle {
                anchors.fill: parent
                visible: picture.status !== Image.Ready
                radius: Theme.radius.appIcon
                color: Theme.toneFill(page.toneOf(tile.packageName))

                Icon {
                    anchors.centerIn: parent
                    name: "apps"
                    size: Theme.size.iconApp
                    color: Theme.toneInk(page.toneOf(tile.packageName))
                }
            }

            Image {
                id: picture

                anchors.fill: parent
                source: tile.iconUrl
                sourceSize.width: Theme.size.appIcon * 2
                sourceSize.height: Theme.size.appIcon * 2
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                mipmap: true
            }

            Rectangle {
                objectName: "disabledBadge"
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: -Theme.space.xxs
                visible: !tile.appEnabled
                width: Theme.size.badge
                height: Theme.size.badge
                radius: width / 2
                color: Theme.glass.thick
                border.width: Theme.size.stroke
                border.color: Theme.colors.strokeDefault

                Icon {
                    anchors.centerIn: parent
                    name: "power"
                    size: Theme.size.iconTiny
                    color: Theme.colors.textSecondary
                }
            }
        }

        Text {
            x: (grid.tileWidth - width) / 2
            y: art.y + art.height + Theme.size.appTileGap
            width: Math.min(implicitWidth, Theme.size.appLabel, grid.tileWidth - 2 * Theme.size.appTilePadH)
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: tile.label
            elide: Text.ElideRight
            color: tile.appEnabled ? Theme.colors.textSecondary : Theme.colors.textTertiary
            font: Theme.type.cap.font
            lineHeightMode: Text.FixedHeight
            lineHeight: Theme.type.cap.lineHeight
        }

        Checkbox {
            objectName: "appCheck"
            x: Theme.space.sm
            y: Theme.space.sm
            visible: AppCatalog.selecting
            enabled: false
            opacity: 1
            checkState: tile.checked ? Qt.Checked : Qt.Unchecked
        }

        HoverHandler {
            id: hover
        }

        TapHandler {
            acceptedModifiers: Qt.NoModifier
            onTapped: tile.activate()
        }

        TapHandler {
            acceptedModifiers: Qt.ControlModifier
            onTapped: {
                AppCatalog.selecting = true
                AppCatalog.toggleChecked(tile.packageName)
            }
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            enabled: !AppCatalog.selecting
            onTapped: eventPoint => {
                page.choose(tile.packageName)
                appMenu.openAt(tile, eventPoint.position.x, eventPoint.position.y)
            }
        }
    }

    function openPhone() {
        if (page.serial === page.openSerial && page.target === page.openTarget)
            return
        page.openSerial = page.serial
        page.openTarget = page.target
        AppCatalog.openFor(page.serial, page.target)
    }

    function choose(packageName: string) {
        AppCatalog.current = packageName
    }

    function launch(independent: bool) {
        if (!canLaunch || (independent && !AppCatalog.independentDisplays))
            return
        AppCatalog.launch(selected, independent)
        notice.show(independent ? qsTr("Opening %1 on an independent display").arg(selectedLabel)
                                : qsTr("Starting %1 on the phone").arg(selectedLabel), "info")
    }

    function openDisplaySize(targetKey: string, targetLabel: string) {
        const info = DeviceManager.appDisplaySize(page.serial, targetKey) ?? ({})
        displaySizeDialog.targetKey = targetKey
        displaySizeDialog.targetLabel = targetLabel
        displaySizeDialog.screenWidth = Number(info.screenWidth ?? 0)
        displaySizeDialog.screenHeight = Number(info.screenHeight ?? 0)
        displaySizeDialog.draftWidth = Number(info.width ?? 0) > 0 ? Number(info.width) : 1280
        displaySizeDialog.draftHeight = Number(info.height ?? 0) > 0 ? Number(info.height) : 720
        displaySizeDialog.followWindow = info.followWindow === true
        displaySizeDialog.sameAsPhone = info.sameAsPhone === true
        displaySizeDialog.hasSaved = info.hasSaved === true
        displaySizeDialog.resetRequested = false
        displaySizeDialog.open()
    }

    function act(action: string, batch: bool) {
        const plan = AppCatalog.plan(action, batch)
        if ((plan.count ?? 0) === 0)
            return
        if (plan.confirm === true) {
            confirmDialog.plan = plan
            confirmDialog.open()
        } else {
            AppCatalog.run(action, plan.packages)
        }
    }

    function apksIn(urls: list<url>): int {
        let found = 0
        for (let i = 0; i < urls.length; ++i) {
            const text = urls[i].toString()
            if (text.startsWith("file:") && text.toLowerCase().endsWith(".apk"))
                ++found
        }
        return found
    }

    function toneOf(packageName: string): string {
        let hash = 0
        for (let i = 0; i < packageName.length; ++i)
            hash = (hash * 31 + packageName.charCodeAt(i)) >>> 0
        return tones[hash % tones.length]
    }

    onSerialChanged: page.openPhone()
    onTargetChanged: page.openPhone()
    Component.onCompleted: page.openPhone()
    Component.onDestruction: AppCatalog.close()

    Row {
        id: toolbar

        objectName: "appToolbar"
        width: parent.width
        visible: !AppCatalog.selecting
        spacing: Theme.space.sm

        SearchField {
            objectName: "appSearch"
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.size.appSearch
            placeholderText: qsTr("Search apps")
            onTextChanged: AppCatalog.query = text
        }

        Repeater {
            model: [
                { text: qsTr("All"), count: AppCatalog.total, icon: "" },
                { text: qsTr("Games"), count: AppCatalog.games, icon: "gamepad" },
                { text: qsTr("System"), count: AppCatalog.systemApps, icon: "" }
            ]

            delegate: FilterChip {
                required property var modelData
                required property int index

                objectName: "appFilter"
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.text
                count: AppCatalog.ready ? modelData.count : -1
                iconName: modelData.icon
                selected: AppCatalog.filter === index
                onClicked: AppCatalog.filter = index
            }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: toolbar.verticalCenter
        visible: !AppCatalog.selecting
        spacing: Theme.space.xs

        Button {
            objectName: "launchDesktop"
            small: true
            iconName: "monitor"
            text: qsTr("Open on PC")
            Accessible.description: qsTr("Desktop on an independent display")
            enabled: AppCatalog.independentDisplays
            onClicked: AppCatalog.openDesktop()
        }

        Button {
            objectName: "launchDesktopSize"
            small: true
            iconName: "sliders"
            Accessible.name: qsTr("Display size for Open on PC")
            enabled: AppCatalog.independentDisplays
            onClicked: page.openDisplaySize("desktop", qsTr("Desktop"))
        }
    }

    Item {
        id: selectionBar

        objectName: "selectionBar"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: toolbar.verticalCenter
        visible: AppCatalog.selecting
        height: toolbar.height

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.sm

            Text {
                objectName: "selectionCount"
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: qsTr("%n app(s) selected", "", AppCatalog.checkedCount)
                color: Theme.colors.textPrimary
                font: Theme.type.label.font
            }

            Button {
                objectName: "selectAll"
                anchors.verticalCenter: parent.verticalCenter
                small: true
                tone: "ghost"
                text: qsTr("Select all")
                enabled: grid.count > 0
                onClicked: AppCatalog.checkAll()
            }

            Button {
                objectName: "selectNone"
                anchors.verticalCenter: parent.verticalCenter
                small: true
                tone: "ghost"
                text: qsTr("Select none")
                enabled: AppCatalog.checkedCount > 0
                onClicked: AppCatalog.clearChecked()
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.sm

            Repeater {
                model: [
                    { action: "forceStop", name: "batchForceStop", icon: "stop", text: qsTr("Force stop") },
                    { action: "disable", name: "batchDisable", icon: "power", text: qsTr("Disable") },
                    { action: "enable", name: "batchEnable", icon: "power", text: qsTr("Enable") },
                    { action: "clearData", name: "batchClearData", icon: "reset", text: qsTr("Clear data…") },
                    { action: "uninstall", name: "batchUninstall", icon: "trash", text: qsTr("Uninstall…") }
                ]

                delegate: Button {
                    required property var modelData

                    objectName: modelData.name
                    anchors.verticalCenter: parent.verticalCenter
                    small: true
                    danger: modelData.action === "uninstall"
                    iconName: modelData.icon
                    text: modelData.text
                    enabled: AppCatalog.ready && !AppCatalog.busy && (AppCatalog.eligible[modelData.action] ?? 0) > 0
                    onClicked: page.act(modelData.action, true)
                }
            }

            Button {
                objectName: "selectionDone"
                anchors.verticalCenter: parent.verticalCenter
                small: true
                tone: "primary"
                text: qsTr("Done")
                onClicked: AppCatalog.selecting = false
            }
        }
    }

    InlineAlert {
        id: alert

        objectName: "appsProblem"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: toolbar.bottom
        anchors.topMargin: Theme.space.md + Theme.space.xxs
        visible: AppCatalog.problem !== ""
        tone: "warn"
        title: AppCatalog.problem
        actionText: AppCatalog.needsMirror ? qsTr("Connect without mirroring")
                                           : AppCatalog.canRetry ? qsTr("Try again") : ""
        onActionTriggered: {
            if (AppCatalog.needsMirror)
                DeviceManager.connectWithoutWindow(page.serial)
            else
                AppCatalog.reload()
        }
    }

    GridView {
        id: grid

        readonly property real tileWidth: cellWidth - Theme.size.appGapH
        readonly property real tileHeight: 2 * Theme.size.appTilePadV + Theme.size.appIcon + Theme.size.appTileGap
                                           + Theme.type.cap.lineHeight

        objectName: "appGrid"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: alert.visible ? alert.bottom : toolbar.bottom
        anchors.bottom: parent.bottom
        anchors.rightMargin: -Theme.size.appGapH
        anchors.topMargin: Theme.space.md + Theme.space.xxs
        cellWidth: width / Theme.size.appColumns
        cellHeight: tileHeight + Theme.size.appGapV
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: AppCatalog.apps
        activeFocusOnTab: true

        T.ScrollBar.vertical: ScrollBar {}

        onActiveFocusChanged: if (activeFocus && grid.currentIndex < 0)
                                  grid.currentIndex = 0

        function currentActivate(event: KeyEvent) {
            event.accepted = true
            if (event.isAutoRepeat)
                return
            const item = grid.currentItem as AppTile
            if (item !== null)
                item.activate()
        }

        Keys.onReturnPressed: event => grid.currentActivate(event)
        Keys.onEnterPressed: event => grid.currentActivate(event)
        Keys.onSpacePressed: event => grid.currentActivate(event)

        delegate: AppTile {}

        TapHandler {
            acceptedButtons: Qt.RightButton
            enabled: !AppCatalog.selecting
            onTapped: eventPoint => {
                if (grid.itemAt(eventPoint.position.x + grid.contentX, eventPoint.position.y + grid.contentY) === null)
                    pageMenu.openAt(grid, eventPoint.position.x, eventPoint.position.y)
            }
        }
    }

    Text {
        anchors.centerIn: grid
        width: Math.min(implicitWidth, grid.width)
        visible: grid.count === 0 && AppCatalog.problem === ""
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: AppCatalog.loading ? qsTr("Reading the apps on the phone…")
                                 : AppCatalog.query.trim() !== "" ? qsTr("No app matches “%1”.").arg(AppCatalog.query.trim())
                                                                  : qsTr("No app here.")
        color: Theme.colors.textSecondary
        font: Theme.type.body.font
        wrapMode: Text.Wrap
    }

    Menu {
        id: appMenu

        objectName: "appMenu"
        width: Theme.size.appMenu

        MenuItem {
            objectName: "appMenuLaunch"
            iconName: "play"
            text: qsTr("Open on phone")
            enabled: page.canLaunch
            onTriggered: page.launch(false)
        }
        MenuItem {
            objectName: "appMenuIndependent"
            visible: AppCatalog.independentDisplays
            iconName: "monitor"
            text: qsTr("Open on PC")
            enabled: page.canLaunch
            onTriggered: page.launch(true)
        }
        MenuItem {
            objectName: "appMenuDisplaySize"
            visible: AppCatalog.independentDisplays
            iconName: "sliders"
            text: qsTr("Display size…")
            enabled: page.selected !== "" && AppCatalog.ready
            onTriggered: page.openDisplaySize(page.selected, page.selectedLabel)
        }
        MenuSeparator {
        }
        MenuItem {
            objectName: "appMenuInfo"
            iconName: "info"
            text: qsTr("App info")
            enabled: page.selected !== "" && AppCatalog.ready
            onTriggered: AppCatalog.showAppInfo(page.selected)
        }
    }

    Menu {
        id: pageMenu

        objectName: "appsPageMenu"
        width: Theme.size.appMenu

        MenuItem {
            objectName: "installApkButton"
            iconName: "download"
            text: qsTr("Install APK…")
            enabled: page.canInstall
            onTriggered: DialogFolders.open(apkDialog, "apps")
        }
        MenuItem {
            objectName: "selectButton"
            iconName: "check"
            text: qsTr("Select apps")
            enabled: AppCatalog.ready && AppCatalog.total > 0
            onTriggered: AppCatalog.selecting = true
        }
        MenuItem {
            objectName: "reloadApps"
            iconName: "refresh"
            text: qsTr("Read the list again")
            enabled: AppCatalog.ready || AppCatalog.canRetry
            onTriggered: AppCatalog.reload()
        }
    }

    Dialog {
        id: displaySizeDialog

        property string targetKey: ""
        property string targetLabel: ""
        property int draftWidth: 1280
        property int draftHeight: 720
        property int screenWidth: 0
        property int screenHeight: 0
        property bool followWindow: false
        property bool sameAsPhone: false
        property bool hasSaved: false
        property bool resetRequested: false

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

        objectName: "appDisplaySizeDialog"
        title: qsTr("Display size · %1").arg(displaySizeDialog.targetLabel)
        acceptText: qsTr("Save")
        rejectText: qsTr("Cancel")
        onAccepted: {
            if (displaySizeDialog.resetRequested) {
                DeviceManager.clearAppDisplaySize(page.serial, displaySizeDialog.targetKey)
                notice.show(qsTr("Reset display size for %1").arg(displaySizeDialog.targetLabel), "info")
                return
            }
            const parsedWidth = appWidthField.numbers.parse(appWidthField.text)
            const parsedHeight = appHeightField.numbers.parse(appHeightField.text)
            const w = Number.isNaN(parsedWidth) ? displaySizeDialog.draftWidth : Math.round(parsedWidth)
            const h = Number.isNaN(parsedHeight) ? displaySizeDialog.draftHeight : Math.round(parsedHeight)
            const clampedW = Math.max(320, Math.min(8192, w))
            const clampedH = Math.max(320, Math.min(8192, h))
            DeviceManager.setAppDisplaySize(page.serial, displaySizeDialog.targetKey,
                                            displaySizeDialog.sameAsPhone ? 0 : clampedW,
                                            displaySizeDialog.sameAsPhone ? 0 : clampedH,
                                            displaySizeDialog.followWindow,
                                            displaySizeDialog.sameAsPhone)
            notice.show(qsTr("Saved display size for %1").arg(displaySizeDialog.targetLabel), "info")
        }

        ColumnLayout {
            width: parent.width
            spacing: Theme.space.sm

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Theme.space.xs
                rowSpacing: Theme.space.xs

                Repeater {
                    model: displaySizeDialog.landscapePresets

                    delegate: Button {
                        required property var modelData

                        Layout.fillWidth: true
                        tiny: true
                        tone: !displaySizeDialog.sameAsPhone && !displaySizeDialog.followWindow
                              && !displaySizeDialog.resetRequested
                              && displaySizeDialog.draftWidth === Number(modelData.w)
                              && displaySizeDialog.draftHeight === Number(modelData.h)
                              ? "primary" : "secondary"
                        text: String(modelData.label)
                        onClicked: {
                            displaySizeDialog.draftWidth = Number(modelData.w)
                            displaySizeDialog.draftHeight = Number(modelData.h)
                            displaySizeDialog.sameAsPhone = false
                            displaySizeDialog.followWindow = false
                            displaySizeDialog.resetRequested = false
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Theme.space.xs
                rowSpacing: Theme.space.xs

                Repeater {
                    model: displaySizeDialog.portraitPresets

                    delegate: Button {
                        required property var modelData

                        Layout.fillWidth: true
                        tiny: true
                        tone: !displaySizeDialog.sameAsPhone && !displaySizeDialog.followWindow
                              && !displaySizeDialog.resetRequested
                              && displaySizeDialog.draftWidth === Number(modelData.w)
                              && displaySizeDialog.draftHeight === Number(modelData.h)
                              ? "primary" : "secondary"
                        text: String(modelData.label)
                        onClicked: {
                            displaySizeDialog.draftWidth = Number(modelData.w)
                            displaySizeDialog.draftHeight = Number(modelData.h)
                            displaySizeDialog.sameAsPhone = false
                            displaySizeDialog.followWindow = false
                            displaySizeDialog.resetRequested = false
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xs

                NumberField {
                    id: appWidthField

                    objectName: "appDisplayWidthField"
                    Layout.fillWidth: true
                    dense: true
                    enabled: !displaySizeDialog.sameAsPhone && !displaySizeDialog.resetRequested
                    value: displaySizeDialog.draftWidth
                    numbers: NumberScale {
                        minimum: 320
                        maximum: 8192
                        step: 8
                    }
                    onSubmitted: val => {
                        displaySizeDialog.draftWidth = Math.round(val)
                        displaySizeDialog.sameAsPhone = false
                        displaySizeDialog.resetRequested = false
                    }
                }

                Text {
                    textFormat: Text.PlainText
                    text: "×"
                    color: Theme.colors.textTertiary
                    font: Theme.type.small.font
                }

                NumberField {
                    id: appHeightField

                    objectName: "appDisplayHeightField"
                    Layout.fillWidth: true
                    dense: true
                    enabled: !displaySizeDialog.sameAsPhone && !displaySizeDialog.resetRequested
                    value: displaySizeDialog.draftHeight
                    numbers: NumberScale {
                        minimum: 320
                        maximum: 8192
                        step: 8
                    }
                    onSubmitted: val => {
                        displaySizeDialog.draftHeight = Math.round(val)
                        displaySizeDialog.sameAsPhone = false
                        displaySizeDialog.resetRequested = false
                    }
                }

                Button {
                    tiny: true
                    iconName: "rotate-cw"
                    enabled: !displaySizeDialog.sameAsPhone && !displaySizeDialog.resetRequested
                    text: qsTr("Swap")
                    onClicked: {
                        const prevW = displaySizeDialog.draftWidth
                        displaySizeDialog.draftWidth = displaySizeDialog.draftHeight
                        displaySizeDialog.draftHeight = prevW
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.xs

                Button {
                    Layout.fillWidth: true
                    tiny: true
                    iconName: "monitor"
                    enabled: displaySizeDialog.screenWidth > 0 && displaySizeDialog.screenHeight > 0
                    text: qsTr("Match screen")
                    onClicked: {
                        displaySizeDialog.draftWidth = displaySizeDialog.screenWidth
                        displaySizeDialog.draftHeight = displaySizeDialog.screenHeight
                        displaySizeDialog.sameAsPhone = false
                        displaySizeDialog.followWindow = false
                        displaySizeDialog.resetRequested = false
                    }
                }

                Button {
                    Layout.fillWidth: true
                    tiny: true
                    tone: displaySizeDialog.sameAsPhone && !displaySizeDialog.resetRequested ? "primary" : "secondary"
                    iconName: "phone"
                    text: qsTr("Same as phone")
                    onClicked: {
                        displaySizeDialog.sameAsPhone = true
                        displaySizeDialog.followWindow = false
                        displaySizeDialog.resetRequested = false
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.sm

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: qsTr("Follow the window")
                    color: Theme.colors.textSecondary
                    font: Theme.type.small.font
                }

                Switch {
                    checked: displaySizeDialog.followWindow && !displaySizeDialog.resetRequested
                    onToggled: on => {
                        displaySizeDialog.followWindow = on
                        if (on) {
                            displaySizeDialog.sameAsPhone = false
                            displaySizeDialog.resetRequested = false
                        }
                    }
                }
            }

            Button {
                Layout.fillWidth: true
                visible: displaySizeDialog.hasSaved
                tiny: true
                tone: displaySizeDialog.resetRequested ? "danger" : "ghost"
                iconName: "reset"
                text: displaySizeDialog.resetRequested ? qsTr("Will reset to device default")
                                                       : qsTr("Use device default")
                onClicked: displaySizeDialog.resetRequested = !displaySizeDialog.resetRequested
            }
        }
    }

    Dialog {
        id: confirmDialog

        property var plan: ({})

        objectName: "appConfirmDialog"
        title: confirmDialog.plan.title ?? ""
        acceptText: confirmDialog.plan.accept ?? ""
        danger: confirmDialog.plan.danger === true
        onAccepted: AppCatalog.run(confirmDialog.plan.action ?? "", confirmDialog.plan.packages ?? [])

        Text {
            width: parent.width
            visible: text !== ""
            textFormat: Text.PlainText
            text: confirmDialog.plan.text ?? ""
            color: Theme.colors.textSecondary
            font: Theme.type.body.font
            wrapMode: Text.Wrap
        }
    }

    FileDialog {
        id: apkDialog

        title: qsTr("Install APK on %1").arg(AppCatalog.phoneName)
        fileMode: FileDialog.OpenFiles
        nameFilters: [qsTr("Android apps (*.apk)")]
        onAccepted: {
            DialogFolders.remember(apkDialog, "apps")
            AppCatalog.install(apkDialog.selectedFiles)
        }
    }

    DropArea {
        id: apkDrop

        objectName: "apkDrop"
        anchors.fill: parent
        onEntered: drag => {
            if (!page.canInstall || AppCatalog.selecting || page.apksIn(drag.urls) === 0)
                drag.accepted = false
            else
                drag.accept(Qt.CopyAction)
        }
        onDropped: drop => {
            if (page.apksIn(drop.urls) === 0)
                return
            drop.accept(Qt.CopyAction)
            AppCatalog.install(drop.urls)
        }

        Rectangle {
            anchors.fill: parent
            visible: apkDrop.containsDrag
            radius: Theme.radius.lg
            color: Theme.glass.thick
            border.width: Theme.size.focusRing
            border.color: Theme.colors.accentLine

            Column {
                anchors.centerIn: parent
                spacing: Theme.space.md

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "download"
                    size: Theme.size.iconHero
                    color: Theme.colors.accentText
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: qsTr("Drop to install on %1").arg(AppCatalog.phoneName)
                    color: Theme.colors.textPrimary
                    font: Theme.type.sub.font
                }
            }
        }
    }

    Connections {
        target: AppCatalog

        function onReported(text: string, tone: string) {
            notice.show(text, tone)
        }
    }

    Toast {
        id: notice
    }
}
