import QtQml 2.15
import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import Qt5Compat.GraphicalEffects 1.0

import org.kde.kirigami 2.20 as Kirigami
import org.kde.plasma.plasma5support 2.0 as P5Support
import org.kde.plasma.private.sessions 2.0

Item {
    id: lockScreenUi

    // Settable from Preview; auto-detected from kscreenlocker context at runtime
    property QtObject authTarget
    property string userName: ""
    property string userImage: ""

    property string customWallpaper: ""   // path to custom wallpaper image

    // Detect if the system wallpaper is injected by kscreenlocker
    readonly property bool _hasSystemWallpaper: typeof wallpaper !== "undefined" && wallpaper !== null

    // -- macOS Sequoia palette --
    readonly property string userImageSource: userImage !== ""
        ? "file://" + userImage.split("/").map(encodeURIComponent).join("/")
        : ""

    // ── battery status ──
    readonly property int _batteryPercent: {
        var d = pmSource.data["Battery"];
        return d && d["Percent"] !== undefined ? d["Percent"] : -1;
    }
    readonly property bool _batteryCharging: {
        var d = pmSource.data["AC Adapter"];
        return d ? Boolean(d["Plugged in"]) : false;
    }
    readonly property string _batteryIcon: {
        if (_batteryPercent < 0) return "battery-missing";
        var lvl = Math.round(_batteryPercent / 10) * 10;
        var s = String(lvl).padStart(3, '0');
        if (_batteryCharging)
            return lvl >= 100 ? "battery-100-charged" : "battery-" + s + "-charging";
        return "battery-" + s;
    }

    readonly property var weekdays: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var months: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property string dateString: weekdays[now.getDay()] + ",  " + months[now.getMonth()] + " " + now.getDate()

    readonly property bool capsLocked: Boolean(keystateSource.data["Caps Lock"]) && Boolean(keystateSource.data["Caps Lock"]["Locked"])


    readonly property string notifText: {
        const parts = [];
        if (capsLocked) parts.push("Caps Lock is on");
        if (root.notification) parts.push(root.notification);
        return parts.join(" · ");
    }

    property date now: new Date()

    // ── layout: notification pushes login up via animated margin ──
    readonly property real _loginBaseMargin: Math.max(height * 0.06, 48)
    property real _notifExtra: notifText.length > 0 ? notifLabel.implicitHeight + 8 : 0
    Behavior on _notifExtra { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

    // ── helpers ──
    function handleMessage(msg) {
        if (!msg) return;
        if (root.notification === msg) { root.notificationRepeated(); return; }
        root.notification = msg;
    }
    function submitPassword() {
        if (!passwordField.text.length) return;
        root.notification = "";
        lockScreenUi.authTarget.respond(passwordField.text);
    }

    // ── timers ──
    Timer { interval: 1000; repeat: true; running: true; onTriggered: lockScreenUi.now = new Date() }
    Timer {
        id: graceLockTimer; interval: 3000
        onTriggered: {
            root.notification = "";
            root.clearPassword();
            if (lockScreenUi.authTarget) lockScreenUi.authTarget.startAuthenticating();
        }
    }

    // ── data sources ──
    P5Support.DataSource { id: keystateSource; engine: "keystate"; connectedSources: "Caps Lock" }
    P5Support.DataSource { id: pmSource; engine: "powermanagement"; connectedSources: sources }

    SessionManagement { id: sessionManagement }

    // ── connections ──
    Connections {
        target: root
        function onClearPassword() { passwordField.clear(); passwordField.forceActiveFocus(); }
    }
    Connections {
        target: sessionManagement
        function onAboutToSuspend() { root.clearPassword(); }
    }
    Connections {
        target: lockScreenUi.authTarget
        function onFailed(kind) {
            if (kind !== 0) return;
            lockScreenUi.handleMessage("Incorrect password, please try again");
            shakeAnim.restart(); graceLockTimer.restart();
        }
        function onSucceeded() { Qt.quit(); }
        function onErrorMessageChanged() { lockScreenUi.handleMessage(lockScreenUi.authTarget.errorMessage); }
        function onInfoMessageChanged()  { lockScreenUi.handleMessage(lockScreenUi.authTarget.infoMessage); }
        function onPromptChanged()       { lockScreenUi.handleMessage(lockScreenUi.authTarget.prompt); passwordField.forceActiveFocus(); }
        function onPromptForSecretChanged() { passwordField.forceActiveFocus(); }
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: shakeOffset; property: "x"; to: -14; duration: 50 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 12;  duration: 55 }
        NumberAnimation { target: shakeOffset; property: "x"; to: -8;  duration: 55 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 0;   duration: 60 }
    }

    Component.onCompleted: {
        // Auto-detect kscreenlocker context properties (not available in preview)
        try { if (!authTarget) authTarget = authenticator } catch(e) {}
        try { if (!userName) userName = kscreenlocker_userName } catch(e) {}
        try { if (!userImage) userImage = kscreenlocker_userImage } catch(e) {}

        if (authTarget) authTarget.startAuthenticating();
        passwordField.forceActiveFocus();
        entranceAnim.start();
    }

    // ── entrance animations ──
    ParallelAnimation {
        id: entranceAnim

        // Clock fades in and slides down
        NumberAnimation {
            target: clockBlock; property: "opacity"
            from: 0; to: 1; duration: 800
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: clockBlock; property: "y"
            from: lockScreenUi.height * 0.04; to: lockScreenUi.height * 0.08
            duration: 800; easing.type: Easing.OutCubic
        }

        // Login fades in and slides up (delayed)
        SequentialAnimation {
            PauseAnimation { duration: 300 }
            ParallelAnimation {
                NumberAnimation {
                    target: loginBlock; property: "opacity"
                    from: 0; to: 1; duration: 600
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: loginSlide; property: "y"
                    from: lockScreenUi._loginBaseMargin - 20; to: 0
                    duration: 600; easing.type: Easing.OutCubic
                }
            }
        }
    }

    // ═══════════════════════════════════════════════
    //  BACKGROUND
    //  In real lock screen: kscreenlocker injects the system wallpaper
    //  at z:-1000 behind everything — it shows through automatically.
    //  The built-in bands are only shown as fallback (preview / no wallpaper).
    //  customWallpaper can override with a specific image path.
    // ═══════════════════════════════════════════════

    // Custom wallpaper image (if provided via property)
    Image {
        anchors.fill: parent
        source: customWallpaper
        fillMode: Image.PreserveAspectCrop
        visible: customWallpaper.length > 0
    }

    // Fallback: built-in Sequoia color bands
    // Only shown when no custom wallpaper AND no system wallpaper (preview mode)
    Item {
        anchors.fill: parent
        visible: customWallpaper.length === 0 && !lockScreenUi._hasSystemWallpaper

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0;  color: "#1a0e2e" }
                GradientStop { position: 0.3;  color: "#2a1840" }
                GradientStop { position: 0.6;  color: "#c04830" }
                GradientStop { position: 0.85; color: "#38a848" }
                GradientStop { position: 1.0;  color: "#1a6830" }
            }
        }

        Rectangle {
            x: parent.width * -0.3; y: parent.height * 0.55
            width: parent.width * 1.8; height: parent.height * 0.6
            rotation: -12; color: "#28a048"; opacity: 0.9
            radius: height * 0.15
        }
        Rectangle {
            x: parent.width * -0.2; y: parent.height * 0.48
            width: parent.width * 1.6; height: parent.height * 0.45
            rotation: -10; color: "#4dc868"; opacity: 0.7
            radius: height * 0.2
        }
        Rectangle {
            x: parent.width * -0.1; y: parent.height * 0.30
            width: parent.width * 1.5; height: parent.height * 0.42
            rotation: -8; color: "#d85838"; opacity: 0.85
            radius: height * 0.15
        }
        Rectangle {
            x: parent.width * 0.0; y: parent.height * 0.22
            width: parent.width * 1.4; height: parent.height * 0.38
            rotation: -6; color: "#e87050"; opacity: 0.65
            radius: height * 0.2
        }
        Rectangle {
            x: parent.width * 0.1; y: parent.height * 0.05
            width: parent.width * 1.3; height: parent.height * 0.40
            rotation: -8; color: "#8838a0"; opacity: 0.8
            radius: height * 0.15
        }
        Rectangle {
            x: parent.width * 0.2; y: parent.height * -0.10
            width: parent.width * 1.2; height: parent.height * 0.38
            rotation: -5; color: "#6828b0"; opacity: 0.6
            radius: height * 0.2
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 0.5; color: "#18f0a060" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPressed: passwordField.forceActiveFocus()
    }

    // ═══════════════════════════════════════════════
    //  STATUS BAR — top right, macOS style
    // ═══════════════════════════════════════════════
    Row {
        id: statusBar
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 10
        anchors.rightMargin: 14
        spacing: 6
        opacity: clockBlock.opacity

        // WiFi
        Kirigami.Icon {
            width: 14; height: 14
            source: "network-wireless-symbolic"
            isMask: true; color: "#d0ffffff"
            anchors.verticalCenter: parent.verticalCenter
        }

        // Battery
        Kirigami.Icon {
            width: 18; height: 14
            source: lockScreenUi._batteryIcon
            isMask: true; color: "#d0ffffff"
            visible: lockScreenUi._batteryPercent >= 0
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // ═══════════════════════════════════════════════
    //  CLOCK — date above, large thin time below
    //  Warm pinkish-white to match Sequoia wallpaper tones
    // ═══════════════════════════════════════════════
    Column {
        id: clockBlock
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.08
        opacity: 0
        spacing: 0

        // Date ABOVE clock — macOS Sequoia style
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: dateString
            color: "#e0f0dcd0"
            font.family: "Noto Sans"
            font.pixelSize: Math.min(lockScreenUi.width * 0.018, 24)
            font.weight: Font.Medium
            font.letterSpacing: 1.5
            bottomPadding: 0
            layer.enabled: true
            layer.effect: Glow {
                radius: 16; samples: 33; spread: 0.25
                color: "#90ffffff"; transparentBorder: true
            }
        }

        // Time — smaller, semi-bold
        Text {
            id: timeText
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(now, "hh:mm")
            color: "#e0f8e8dc"
            font.family: "Noto Sans"
            font.pixelSize: Math.min(lockScreenUi.width * 0.12, 160)
            font.weight: Font.DemiBold
            font.letterSpacing: -2
            topPadding: -32
            layer.enabled: true
            layer.effect: Glow {
                radius: 24; samples: 49; spread: 0.2
                color: "#80ffffff"; transparentBorder: true
            }
        }
    }

    // ═══════════════════════════════════════════════
    //  LOGIN — at the very bottom, small and minimal
    // ═══════════════════════════════════════════════
    Column {
        id: loginBlock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: lockScreenUi._loginBaseMargin + lockScreenUi._notifExtra
        opacity: 0
        spacing: 8
        transform: Translate { id: loginSlide }

        // Small avatar
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 48; height: 48; radius: 24
            color: "#40ffffff"
            border.color: "#50ffffff"; border.width: 1
            clip: true

            Image {
                anchors.fill: parent
                source: userImageSource
                fillMode: Image.PreserveAspectCrop
                visible: lockScreenUi.userImage.length > 0
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle { width: 48; height: 48; radius: 24 }
                }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 22; height: 22
                source: "user-identity"
                isMask: true; color: "#f0f0f0"
                visible: lockScreenUi.userImage.length === 0
            }
        }

        // Password pill — frosted glass
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: pwShell.width; height: pwShell.height
            transform: Translate { id: shakeOffset }

            Rectangle {
                id: pwShell
                width: Math.min(lockScreenUi.width * 0.15, 200)
                height: 28
                radius: height / 2
                color: "transparent"

                // Frosted glass background
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "#30ffffff"
                }
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "#18ffffff"
                    border.color: "#30ffffff"; border.width: 0.5
                }
                // Inner glow edge
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: parent.radius - 1
                    color: "transparent"
                    border.color: "#15ffffff"; border.width: 0.5
                }

                RowLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10; anchors.rightMargin: 3
                    spacing: 4

                    TextField {
                        id: passwordField
                        Layout.fillWidth: true
                        Layout.preferredHeight: pwShell.height
                        placeholderText: "Touch ID or Enter Password"
                        echoMode: TextInput.Password
                        selectByMouse: true
                        enabled: !graceLockTimer.running
                        color: "#c0f0f0f0"
                        placeholderTextColor: "#70ffffff"
                        font.family: "Noto Sans"
                        font.pixelSize: 11
                        verticalAlignment: TextInput.AlignVCenter
                        background: Item {}
                        onAccepted: lockScreenUi.submitPassword()
                    }

                    RoundButton {
                        Layout.preferredWidth: 20; Layout.preferredHeight: 20
                        enabled: passwordField.text.length > 0
                        opacity: enabled ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity {
                            NumberAnimation { duration: 200; easing.type: Easing.InOutQuad }
                        }
                        focusPolicy: Qt.NoFocus
                        background: Rectangle {
                            radius: 10
                            color: enabled ? "#80ffffff" : "#15ffffff"
                        }
                        contentItem: Kirigami.Icon {
                            source: "go-next"; isMask: true
                            color: "#1a1a1a"
                        }
                        onClicked: lockScreenUi.submitPassword()
                    }
                }
            }
        }

    }

    // Notification / caps lock hint — positioned below login, pushes it up
    Text {
        id: notifLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: lockScreenUi._loginBaseMargin
        width: Math.min(lockScreenUi.width * 0.25, 320)
        text: notifText
        visible: notifText.length > 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: "#90ffffff"
        font.family: "Noto Sans"
        font.pixelSize: 11; font.weight: Font.Normal
    }
}