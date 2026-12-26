// SPDX-License-Identifier: MIT
// One presentation for the SDDM greeter, Plasma locker and offline preview.
// Only the host adapters communicate with the native authenticators.
import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Effects

FocusScope {
    id: view
    focus: true
    property bool lockMode: false
    property bool showClock: true
    property bool uiVisible: true
    property string userName: ""
    property url avatarSource: ""
    property url wallpaperSource: ""
    property Item wallpaperItem: null
    property bool capsLocked: false
    property int batteryPercent: -1
    property bool externalPower: false
    property bool charging: false
    property string layoutName: ""
    property string message: ""
    property string placeholder: tr("Enter Password", "输入密码")
    property bool busy: false
    property bool passwordVisible: true
    property bool manualUser: false
    property bool confirmVisible: false
    property bool allowEmpty: false
    property var users: []
    property var sessions: []
    property var methods: []
    property bool methodsEnabled: true
    property int userIndex: -1
    property int sessionIndex: -1
    property int methodIndex: -1
    property bool canSwitchUser: false
    property bool canSleep: false
    property bool canHibernate: false
    property bool canRestart: false
    property bool canShutdown: false
    property bool canVirtualKeyboard: false
    property alias passwordField: secret
    property alias usernameField: username
    signal submitted(string password)
    signal layoutRequested()
    signal escapeRequested()
    signal userSelected(int index)
    signal sessionSelected(int index)
    signal methodSelected(int index)
    signal switchUserRequested()
    signal sleepRequested()
    signal hibernateRequested()
    signal restartRequested()
    signal shutdownRequested()
    signal virtualKeyboardRequested()
    signal activity()

    readonly property bool chinese: Qt.locale().name.startsWith("zh")
    readonly property bool software: GraphicsInfo.api === GraphicsInfo.Software || GraphicsInfo.api === GraphicsInfo.Unknown
    // Per-window density in Qt logical pixels/mm. This already reflects the
    // compositor's scale. Never multiply or divide by the device ratio again.
    property real displayDensity: view.Screen.pixelDensity
    readonly property real effectiveDpi: displayDensity * 25.4
    // 218 PPI at 2x gives our 109-unit/in desktop reference. Use a 1x
    // minimum for readability and when a monitor supplies no usable size.
    // The viewport only limits the scale on short or narrow displays.
    readonly property real unit: {
        const dpi = effectiveDpi
        if (!isFinite(dpi) || dpi < 50 || dpi > 400) return 1
        return Math.max(1, Math.min(dpi / 109, 2, width / 1280, height / 940))
    }
    function pt(points) { return Math.round(points * unit) }
    readonly property bool compact: height < pt(660) || width < pt(760)
    readonly property string family: inter.status === FontLoader.Ready ? inter.name : "Sans Serif"
    readonly property int clockSize: Math.round(Math.max(58, Math.min(pt(120), width * 0.213, height * 0.145)))
    readonly property int avatarSize: pt(compact ? 44 : 50)
    readonly property int fieldWidth: Math.max(1, Math.min(width - 36, pt(168)))
    readonly property int fieldHeight: pt(28)
    readonly property bool showAccountList: !lockMode && users.length > 1
    readonly property bool hasPower: canRestart || canShutdown || canSleep || canHibernate || canSwitchUser
    readonly property int battery: batteryPercent >= 0 ? batteryPercent : (powerSource.item?.level ?? -1)
    readonly property bool plugged: batteryPercent >= 0 ? externalPower : (powerSource.item?.ac ?? false)
    readonly property bool isCharging: batteryPercent >= 0 ? charging : (powerSource.item?.charging ?? false)
    readonly property string network: networkSource.item?.symbol ?? ""
    readonly property Item backgroundItem: backdrop.visible ? backdrop : wallpaperItem
    readonly property real keyboardInset: Qt.inputMethod.visible && Qt.inputMethod.keyboardRectangle.height > 0
                                         ? Math.min(view.height * 0.56, Qt.inputMethod.keyboardRectangle.height) : 0
    property date now: new Date()
    property real entered: 0
    property string menuKind: ""

    function tr(en, zh) { return chinese ? zh : en }
    function clearPassword() { secret.clear() }
    function focusPassword() {
        if (chooser.visible || powerDialog.visible || !uiVisible || busy) return
        if (manualUser && !username.text.length) username.forceActiveFocus()
        else if (passwordVisible) secret.forceActiveFocus()
        else if (confirmVisible) confirm.forceActiveFocus()
        else view.forceActiveFocus()
    }
    function shake() { wobble.restart() }
    function submit() {
        activity()
        if (busy) return
        if (confirmVisible) { submitted(""); return }
        if (!passwordVisible) return
        if (manualUser && !username.text.trim()) { username.forceActiveFocus(); return }
        if (secret.text.length || allowEmpty) submitted(secret.text)
    }
    function openMenu(kind, anchor, entries, selected) {
        if (chooser.visible) { chooser.close(); return }
        if (!entries.length) return
        menuKind = kind
        chooser.choices = entries
        chooser.selected = selected
        const rect = anchor.mapToItem(view, 0, 0, anchor.width, anchor.height)
        const gap = pt(6)
        chooser.x = Math.round(Math.min(width - chooser.width - gap, Math.max(gap, rect.x + (rect.width - chooser.width) / 2)))
        chooser.y = rect.y < height / 2 ? rect.y + rect.height + gap : Math.max(gap, rect.y - chooser.height - gap)
        chooser.open()
    }
    function accountMenu() {
        if (showAccountList && !busy) openMenu("account", portrait, users, userIndex)
    }
    function powerMenu(anchor) {
        const options = []
        if (canSwitchUser) options.push({ label: tr("Switch User…", "切换用户…"), index: 0, symbol: "switch" })
        if (canSleep) options.push({ label: tr("Sleep", "睡眠"), index: 1, symbol: "sleep" })
        if (canHibernate) options.push({ label: tr("Hibernate", "休眠"), index: 2, symbol: "hibernate" })
        if (canRestart) options.push({ label: tr("Restart…", "重新启动…"), index: 3, symbol: "restart" })
        if (canShutdown) options.push({ label: tr("Shut Down…", "关机…"), index: 4, symbol: "power" })
        openMenu("power", anchor, options, -1)
    }
    onBusyChanged: if (!busy) Qt.callLater(focusPassword)
    onPasswordVisibleChanged: Qt.callLater(focusPassword)
    onConfirmVisibleChanged: Qt.callLater(focusPassword)
    onUiVisibleChanged: if (uiVisible) Qt.callLater(focusPassword)
    onUserNameChanged: if (chooser.visible) chooser.close()
    Keys.onPressed: event => {
        view.activity()
        if (event.key === Qt.Key_Escape) {
            view.clearPassword()
            view.escapeRequested()
            event.accepted = true
        }
    }
    Component.onCompleted: {
        now = new Date()
        appear.start()
        Qt.callLater(focusPassword)
    }
    FontLoader { id: inter; source: "Inter.ttf" }
    Loader { id: networkSource; source: "LinkStatus.qml"; asynchronous: true }
    Loader { id: powerSource; active: !view.lockMode && view.batteryPercent < 0; source: "Battery.qml"; asynchronous: true }
    Timer {
        running: view.showClock && view.visible
        interval: 1000; repeat: true
        onTriggered: {
            const current = new Date()
            if (Math.floor(current.getTime() / 60000) !== Math.floor(view.now.getTime() / 60000)) view.now = current
        }
    }
    NumberAnimation {
        id: appear; target: view; property: "entered"; from: 0; to: 1
        duration: 580; easing.type: Easing.OutCubic
    }
    Item {
        id: backdrop
        anchors.fill: parent
        visible: !view.lockMode || !!view.wallpaperSource.toString()
        Rectangle { anchors.fill: parent; color: "#19201e" }
        Image {
            anchors.fill: parent
            visible: photo.status !== Image.Ready
            source: backdrop.visible && (!view.wallpaperSource.toString() || photo.status === Image.Error)
                    ? Qt.resolvedUrl("Redwoods.png") : ""
            fillMode: Image.PreserveAspectCrop
        }
        Image {
            id: photo
            anchors.fill: parent
            source: view.wallpaperSource
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
        }
    }
    // Leave the middle clear. The local scrims keep the time and account controls
    // legible on both the light sunflower wallpaper and dark photographs.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#6205090e" }
            GradientStop { position: 0.16; color: "#3c08090c" }
            GradientStop { position: 0.42; color: "#00000000" }
            GradientStop { position: 0.57; color: "#00000000" }
            GradientStop { position: 0.88; color: "#5505080c" }
            GradientStop { position: 1; color: "#70050709" }
        }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: view.activity()
        onPressed: { view.activity(); view.focusPassword() }
    }
    Item {
        id: clock
        width: parent.width
        height: clockDate.height + clockTime.height
        y: Math.round(Math.max(view.pt(37), Math.min(view.height * 0.085, view.pt(92))) - (1 - view.entered) * 14)
        opacity: view.showClock && y + height + 5 < login.y ? view.entered : 0
        visible: opacity > 0
        readonly property int size: view.clockSize
        layer.enabled: !view.software
        layer.effect: MultiEffect {
            shadowEnabled: true; shadowBlur: 0.74; shadowOpacity: 0.38; shadowColor: "#14100e"
            shadowVerticalOffset: 3; blurMax: 30
        }
        Text {
            id: clockDate
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.chinese ? Qt.formatDate(view.now, "M月d日 dddd") : Qt.formatDate(view.now, "dddd, MMMM d")
            font.family: view.family
            font.pixelSize: Math.max(17, Math.round(clock.size * 0.184))
            font.variableAxes: ({ "wght": 570, "opsz": 24 })
            font.weight: Font.DemiBold
            font.letterSpacing: -0.38 * view.unit
            color: "#f8ffffff"
            style: view.software ? Text.Raised : Text.Normal
            styleColor: "#5a000000"
        }
        Text {
            id: clockTime
            anchors.horizontalCenter: parent.horizontalCenter
            y: clockDate.height - Math.round(clock.size * 0.105)
            text: Qt.formatTime(view.now, "hh:mm")
            font.family: view.family
            font.pixelSize: clock.size
            font.weight: Font.DemiBold
            font.variableAxes: ({ "wght": 620, "opsz": 32 })
            font.letterSpacing: -clock.size * 0.017
            color: "#e8ffffff"
            style: view.software ? Text.Raised : Text.Normal
            styleColor: "#40000000"
        }
    }

    // Compact menu extras keep the photograph clear all the way to the corners.
    Row {
        id: status
        anchors.top: parent.top; anchors.right: parent.right
        anchors.topMargin: view.pt(4); anchors.rightMargin: view.pt(13); spacing: 2
        transformOrigin: Item.TopRight
        scale: view.unit * 0.9 // Compact menu extras, independent of the login fields
        opacity: view.entered
        Tool {
            visible: view.canVirtualKeyboard
            glyph: "keyboard"; hint: view.tr("On-screen keyboard", "屏幕键盘")
            onClicked: view.virtualKeyboardRequested()
        }
        Tool {
            visible: !!view.layoutName
            text: view.layoutName
            font.family: view.family; font.pixelSize: 13; font.weight: Font.DemiBold
            hint: view.tr("Change keyboard layout", "切换键盘布局")
            onClicked: view.layoutRequested()
        }
        Row {
            visible: view.battery >= 0
            height: 29; spacing: 6; leftPadding: 7; rightPadding: 7
            Text {
                anchors.verticalCenter: parent.verticalCenter
                color: "white"; text: view.battery + "%"
                font.family: view.family; font.weight: Font.Medium; font.pixelSize: 13
                style: Text.Raised; styleColor: "#40000000"
            }
            BatteryIcon {
                anchors.verticalCenter: parent.verticalCenter
                level: view.battery
                plugged: view.plugged
                charging: view.isCharging
            }
        }
        Item {
            visible: !!view.network; width: 30; height: 29
            Glyph {
                anchors.centerIn: parent; name: view.network
                weight: 2.55; width: 20; height: 20
            }
        }
        Tool {
            visible: view.hasPower
            glyph: "power"; hint: view.tr("Power options", "电源选项")
            onClicked: view.powerMenu(this)
        }
    }

    // Stack the controls upwards from a stable baseline; errors do not move the
    // field while the user is typing. Reserve space for the on-screen keyboard.
    Column {
        id: login
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property int base: Math.max(view.pt(40), Math.min(view.pt(56), Math.round(view.height * 0.061)))
        readonly property int clearance: Math.max(base, note.visible ? note.implicitHeight + view.pt(20) : 0)
        y: Math.max(view.pt(36), view.height - height - clearance - view.keyboardInset)
        spacing: view.pt(view.compact ? 6 : 8)
        opacity: view.uiVisible ? Math.max(0, view.entered * 1.15 - 0.15) : 0
        visible: opacity > 0
        transform: Translate { y: (1 - view.entered) * 15 }

        Basic.AbstractButton {
            id: portrait
            anchors.horizontalCenter: parent.horizontalCenter
            width: height; height: view.avatarSize
            visible: !view.keyboardInset || view.height - view.keyboardInset > view.pt(335)
            hoverEnabled: true
            padding: 0
            Accessible.name: view.tr("Switch User", "切换用户")
            focusPolicy: view.showAccountList ? Qt.TabFocus : Qt.NoFocus
            contentItem: Avatar {
                source: view.avatarSource
                family: view.family
                account: view.manualUser ? "" : view.userName
            }
            background: Rectangle {
                radius: width / 2; color: "#42000000"
                border.width: portrait.visualFocus ? 2 : 0; border.color: "white"
            }
            scale: view.showAccountList && (hovered || visualFocus) ? 1.05 : 1
            Behavior on scale { NumberAnimation { duration: 140 } }
            onClicked: view.showAccountList ? view.accountMenu() : view.focusPassword()
        }

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !view.manualUser && !!view.userName
            height: accountName.implicitHeight + 2
            width: Math.min(view.width - view.pt(56), accountName.implicitWidth + view.pt(42))
            Text {
                id: accountName
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - view.pt(40))
                text: view.userName; textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                font.family: view.family; font.pixelSize: view.pt(14)
                font.weight: Font.DemiBold; font.variableAxes: ({ "wght": 590 }); font.letterSpacing: -0.22 * view.unit
                color: "white"
                style: Text.Raised; styleColor: "#70000000"
            }
            Glyph {
                visible: view.showAccountList; name: "down"
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: accountName.right; anchors.leftMargin: view.pt(5)
                width: view.pt(12); height: width; weight: 2.5
            }
            MouseArea {
                anchors.fill: parent; enabled: view.showAccountList
                onClicked: view.accountMenu()
            }
        }
        Item {
            visible: view.manualUser
            width: view.fieldWidth; height: view.fieldHeight
            anchors.horizontalCenter: parent.horizontalCenter
            Glass { anchors.fill: parent; backdrop: view.backgroundItem; focused: username.activeFocus }
            Basic.TextField {
                id: username; anchors.fill: parent
                leftPadding: view.pt(12); rightPadding: view.pt(10)
                enabled: !view.busy
                background: null; color: "white"
                placeholderText: view.tr("Name", "用户名")
                placeholderTextColor: "#e0ffffff"
                verticalAlignment: TextInput.AlignVCenter
                font.family: view.family; font.pixelSize: view.pt(13)
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                onAccepted: if (text.trim()) secret.forceActiveFocus()
                onTextEdited: view.activity()
                Keys.onEscapePressed: { clear(); view.clearPassword(); view.escapeRequested() }
            }
        }
        Item {
            id: inputBox
            width: view.fieldWidth; height: view.fieldHeight
            anchors.horizontalCenter: parent.horizontalCenter
            visible: view.passwordVisible && !view.confirmVisible
            transform: Translate { id: shakeOffset }
            Glass { anchors.fill: parent; backdrop: view.backgroundItem; focused: secret.activeFocus }
            Basic.TextField {
                id: secret
                anchors.fill: parent
                leftPadding: view.pt(12)
                rightPadding: (go.visible || loader.running ? height : view.pt(10)) + (view.capsLocked ? view.pt(18) : 0)
                topPadding: 0; bottomPadding: 0
                background: null
                enabled: !view.busy && inputBox.visible
                focus: true
                Accessible.name: view.placeholder
                echoMode: TextInput.Password
                passwordCharacter: "•"
                passwordMaskDelay: 0
                selectByMouse: true
                font.family: view.family; font.pixelSize: view.pt(13)
                font.weight: Font.Medium
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhHiddenText
                color: "white"
                selectionColor: "#a669a4fd"
                selectedTextColor: "white"
                verticalAlignment: TextInput.AlignVCenter
                // The prompt may be supplied by PAM, so render plain text only.
                Text {
                    x: parent.leftPadding
                    width: parent.width - parent.leftPadding - parent.rightPadding
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.placeholder
                    textFormat: Text.PlainText
                    visible: !secret.length && !secret.preeditText
                    color: "#ebffffff"
                    elide: Text.ElideRight
                    font: secret.font
                }
                onTextEdited: view.activity()
                onAccepted: view.submit()
                Keys.onEscapePressed: { view.clearPassword(); view.escapeRequested() }
            }
            Glyph {
                name: "caps"; visible: view.capsLocked
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: go.visible || loader.running ? parent.height : view.pt(10)
                width: view.pt(14); height: width; weight: 2.4
                Accessible.name: "Caps Lock"
            }
            Basic.AbstractButton {
                id: go
                focusPolicy: Qt.NoFocus
                padding: 0
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: view.pt(4)
                width: height; height: view.fieldHeight - 2 * anchors.rightMargin
                enabled: !view.busy && secret.length > 0
                opacity: enabled ? 1 : 0
                visible: opacity > 0
                hoverEnabled: true
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Accessible.name: view.lockMode ? view.tr("Unlock", "解锁") : view.tr("Log In", "登录")
                background: Rectangle {
                    radius: height / 2
                    color: go.down ? "#85ffffff" : "#e6ffffff"
                }
                contentItem: Item {
                    Glyph {
                        anchors.centerIn: parent; name: "arrow"; width: view.pt(15); height: width
                        color: "#313134"; weight: 2.4
                    }
                }
                onClicked: view.submit()
            }
            Basic.BusyIndicator {
                id: loader
                running: view.busy
                visible: running
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right; anchors.rightMargin: view.pt(3)
                width: height; height: view.fieldHeight - 2 * anchors.rightMargin
                palette.dark: "white"
            }
        }
        Basic.Button {
            id: confirm
            visible: view.confirmVisible
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.tr("Unlock", "解锁")
            font.family: view.family; font.weight: Font.DemiBold; font.pixelSize: view.pt(13)
            palette.buttonText: "white"
            implicitWidth: view.pt(115); implicitHeight: view.pt(30)
            background: Glass { backdrop: view.backgroundItem; focused: confirm.visualFocus }
            onClicked: view.submit()
        }
        Row {
            visible: view.methods.length > 1 && !view.confirmVisible
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: view.pt(5)
            Repeater {
                model: view.methods
                Tool {
                    required property var modelData
                    width: view.pt(33); height: view.pt(29)
                    symbolSize: view.pt(17)
                    glyph: modelData.icon
                    hint: modelData.label
                    highlighted: modelData.index === view.methodIndex
                    enabled: view.methodsEnabled
                    onClicked: view.methodSelected(modelData.index)
                }
            }
        }
    }
    SequentialAnimation {
        id: wobble
        NumberAnimation { target: shakeOffset; property: "x"; to: -12; duration: 45 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 10; duration: 68 }
        NumberAnimation { target: shakeOffset; property: "x"; to: -8; duration: 62 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 5; duration: 58 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 0; duration: 49 }
    }

    Text {
        id: note
        text: view.message
        textFormat: Text.PlainText
        visible: view.uiVisible && !!text
        anchors.horizontalCenter: parent.horizontalCenter
        y: login.y + login.height + view.pt(7)
        width: Math.max(110, Math.min(view.width - 48, 440 * view.unit))
        horizontalAlignment: Text.AlignHCenter
        font.family: view.family; font.pixelSize: view.pt(12)
        font.weight: Font.Medium
        color: "white"; style: Text.Raised; styleColor: "#90000000"
        wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
    }

    Row {
        id: desktopActions
        anchors.left: parent.left; anchors.bottom: parent.bottom
        anchors.leftMargin: view.pt(14); anchors.bottomMargin: view.pt(12)
        transformOrigin: Item.BottomLeft
        scale: view.unit
        spacing: 4
        opacity: view.entered
        Tool {
            visible: view.sessions.length > 1
            glyph: "session"
            text: view.width > view.pt(850) ? (view.sessions[view.sessionIndex]?.label ?? "") : ""
            hint: view.tr("Desktop Session", "桌面会话")
            font.family: view.family; font.weight: Font.Medium; font.pixelSize: 13
            enabled: !view.busy
            onClicked: view.openMenu("session", this, view.sessions, view.sessionIndex)
        }
    }
    Tool {
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.rightMargin: view.pt(14); anchors.bottomMargin: view.pt(12)
        transformOrigin: Item.BottomRight
        scale: view.unit
        visible: view.showAccountList || view.canSwitchUser
        glyph: "switch"
        text: view.width > view.pt(760) ? view.tr("Switch User", "切换用户") : ""
        hint: view.tr("Switch User", "切换用户")
        font.family: view.family; font.weight: Font.Medium; font.pixelSize: 13
        enabled: !view.busy
        onClicked: {
            if (view.showAccountList) view.openMenu("account", this, view.users, view.userIndex)
            else { view.clearPassword(); view.switchUserRequested() }
        }
    }

    ChoiceMenu {
        id: chooser
        unit: view.unit
        family: view.family
        backdrop: view.backgroundItem
        onPicked: index => {
            if (view.menuKind === "session") view.sessionSelected(index)
            else if (view.menuKind === "account") view.userSelected(index)
            else if (view.menuKind === "power") {
                switch (index) {
                case 0: view.clearPassword(); view.switchUserRequested(); break
                case 1: view.clearPassword(); view.sleepRequested(); break
                case 2: view.clearPassword(); view.hibernateRequested(); break
                case 3: case 4:
                    powerDialog.restart = index === 3
                    powerDialog.open()
                    break
                }
            }
        }
        onClosed: Qt.callLater(view.focusPassword)
    }
    Basic.Popup {
        id: powerDialog
        property bool restart: false
        width: Math.min(view.pt(340), view.width - 20)
        height: actions.implicitHeight + 2 * padding
        anchors.centerIn: parent
        modal: true; focus: true; padding: view.pt(20)
        closePolicy: Basic.Popup.CloseOnEscape | Basic.Popup.CloseOnPressOutside
        background: Glass { backdrop: view.backgroundItem; radius: view.pt(20); dark: true }
        contentItem: Column {
            id: actions
            spacing: view.pt(18)
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.family: view.family; font.weight: Font.DemiBold; font.pixelSize: view.pt(17)
                color: "white"; wrapMode: Text.WordWrap
                text: powerDialog.restart ? view.tr("Restart this computer?", "重新启动电脑？") : view.tr("Shut down this computer?", "关闭电脑？")
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: view.pt(10)
                Basic.Button {
                    text: view.tr("Cancel", "取消"); focus: true
                    font.family: view.family; font.pixelSize: view.pt(13)
                    implicitWidth: view.pt(116); implicitHeight: view.pt(32)
                    palette.buttonText: "white"
                    background: Rectangle { radius: view.pt(8); color: parent.hovered ? "#55ffffff" : "#33ffffff" }
                    onClicked: powerDialog.close()
                }
                Basic.Button {
                    text: powerDialog.restart ? view.tr("Restart", "重新启动") : view.tr("Shut Down", "关机")
                    font.family: view.family; font.pixelSize: view.pt(13)
                    implicitWidth: view.pt(116); implicitHeight: view.pt(32)
                    palette.buttonText: "white"
                    background: Rectangle { radius: view.pt(8); color: parent.hovered ? "#408ffb" : "#2174e8" }
                    onClicked: {
                        powerDialog.close()
                        view.clearPassword()
                        if (powerDialog.restart) view.restartRequested()
                        else view.shutdownRequested()
                    }
                }
            }
        }
        onClosed: Qt.callLater(view.focusPassword)
    }
}
