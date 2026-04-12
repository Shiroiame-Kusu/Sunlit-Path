import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import Qt5Compat.GraphicalEffects 1.0

import SddmComponents 2.0

Item {
    id: root

    width: 1920
    height: 1080

    TextConstants { id: textConstants }

    readonly property var weekdays: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var months: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    property date now: new Date()
    readonly property string dateString: weekdays[now.getDay()] + ",  " + months[now.getMonth()] + " " + now.getDate()

    property string notificationMessage: ""

    Timer { interval: 1000; repeat: true; running: true; onTriggered: root.now = new Date() }

    // ── SDDM auth connections ──
    Connections {
        target: sddm
        function onLoginSucceeded() {
            root.notificationMessage = ""
        }
        function onLoginFailed() {
            root.notificationMessage = "Incorrect password, please try again"
            shakeAnim.restart()
            passwordField.clear()
            passwordField.forceActiveFocus()
        }
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: shakeOffset; property: "x"; to: -14; duration: 50 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 12;  duration: 55 }
        NumberAnimation { target: shakeOffset; property: "x"; to: -8;  duration: 55 }
        NumberAnimation { target: shakeOffset; property: "x"; to: 0;   duration: 60 }
    }

    function doLogin() {
        if (!passwordField.text.length) return
        root.notificationMessage = ""
        sddm.login(userModel.lastUser, passwordField.text, sessionModel.lastIndex)
    }

    Component.onCompleted: {
        passwordField.forceActiveFocus()
        entranceAnim.start()
    }

    // ── entrance animations ──
    ParallelAnimation {
        id: entranceAnim

        NumberAnimation {
            target: clockBlock; property: "opacity"
            from: 0; to: 1; duration: 800
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: clockBlock; property: "y"
            from: primaryScreen.height * 0.04; to: primaryScreen.height * 0.08
            duration: 800; easing.type: Easing.OutCubic
        }

        SequentialAnimation {
            PauseAnimation { duration: 300 }
            ParallelAnimation {
                NumberAnimation {
                    target: loginBlock; property: "opacity"
                    from: 0; to: 1; duration: 600
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: loginBlock; property: "anchors.bottomMargin"
                    from: 20; to: Math.max(primaryScreen.height * 0.06, 48)
                    duration: 600; easing.type: Easing.OutCubic
                }
            }
        }
    }

    // ═══════════════════════════════════════════════
    //  BACKGROUND — from theme.conf or built-in Sequoia bands
    // ═══════════════════════════════════════════════

    // Resolve background path: KDE Settings writes just a filename into
    // theme.conf.user after copying the image into the theme directory.
    // We need to prepend the theme dir path for it to load.
    readonly property string _bgRaw: config.background || ""
    readonly property string _bgSource: {
        if (_bgRaw.length === 0) return ""
        // already absolute or URL
        if (_bgRaw.startsWith("/") || _bgRaw.startsWith("file://")) return _bgRaw
        // relative — resolve from theme directory
        return Qt.resolvedUrl(_bgRaw)
    }

    Repeater {
        model: screenModel
        Image {
            x: geometry.x; y: geometry.y; width: geometry.width; height: geometry.height
            source: _bgSource
            fillMode: Image.PreserveAspectCrop
            visible: _bgSource.length > 0 && status === Image.Ready
        }
    }

    // Fallback: built-in Sequoia color bands (shown when no background image)
    Item {
        anchors.fill: parent
        visible: _bgSource.length === 0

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
            rotation: -12; color: "#28a048"; opacity: 0.9; radius: height * 0.15
        }
        Rectangle {
            x: parent.width * -0.2; y: parent.height * 0.48
            width: parent.width * 1.6; height: parent.height * 0.45
            rotation: -10; color: "#4dc868"; opacity: 0.7; radius: height * 0.2
        }
        Rectangle {
            x: parent.width * -0.1; y: parent.height * 0.30
            width: parent.width * 1.5; height: parent.height * 0.42
            rotation: -8; color: "#d85838"; opacity: 0.85; radius: height * 0.15
        }
        Rectangle {
            x: parent.width * 0.0; y: parent.height * 0.22
            width: parent.width * 1.4; height: parent.height * 0.38
            rotation: -6; color: "#e87050"; opacity: 0.65; radius: height * 0.2
        }
        Rectangle {
            x: parent.width * 0.1; y: parent.height * 0.05
            width: parent.width * 1.3; height: parent.height * 0.40
            rotation: -8; color: "#8838a0"; opacity: 0.8; radius: height * 0.15
        }
        Rectangle {
            x: parent.width * 0.2; y: parent.height * -0.10
            width: parent.width * 1.2; height: parent.height * 0.38
            rotation: -5; color: "#6828b0"; opacity: 0.6; radius: height * 0.2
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

    // ═══════════════════════════════════════════════
    //  PRIMARY SCREEN — scope all UI to the primary monitor
    // ═══════════════════════════════════════════════
    Item {
        id: primaryScreen
        property var geo: screenModel.geometry(screenModel.primary)
        x: geo.x; y: geo.y; width: geo.width; height: geo.height

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPressed: passwordField.forceActiveFocus()
    }

    // ═══════════════════════════════════════════════
    //  CLOCK
    // ═══════════════════════════════════════════════
    Column {
        id: clockBlock
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.08
        opacity: 0
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: dateString
            color: "#b0f0dcd0"
            font.family: "Noto Sans"
            font.pixelSize: Math.min(primaryScreen.width * 0.014, 18)
            font.weight: Font.Medium
            font.letterSpacing: 1.5
            bottomPadding: -4
            layer.enabled: true
            layer.effect: Glow {
                radius: 12; samples: 25; spread: 0.15
                color: "#60ffffff"; transparentBorder: true
            }
        }

        Text {
            id: timeText
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(now, "hh:mm")
            color: "#b0f8e8dc"
            font.family: "Noto Sans"
            font.pixelSize: Math.min(primaryScreen.width * 0.12, 160)
            font.weight: Font.DemiBold
            font.letterSpacing: -2
            topPadding: -20
            layer.enabled: true
            layer.effect: Glow {
                radius: 20; samples: 41; spread: 0.1
                color: "#50ffffff"; transparentBorder: true
            }
        }
    }

    // ═══════════════════════════════════════════════
    //  LOGIN
    // ═══════════════════════════════════════════════
    Column {
        id: loginBlock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(parent.height * 0.06, 48)
        opacity: 0
        spacing: 8

        // Avatar
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 48; height: 48; radius: 24
            color: "#40ffffff"
            border.color: "#50ffffff"; border.width: 1
            clip: true

            Image {
                anchors.fill: parent
                source: userModel.lastUser ? "/var/lib/AccountsService/icons/" + userModel.lastUser : ""
                fillMode: Image.PreserveAspectCrop
                visible: status === Image.Ready
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle { width: 48; height: 48; radius: 24 }
                }
            }

            Text {
                anchors.centerIn: parent
                text: "👤"
                font.pixelSize: 20
                visible: userModel.lastUser === "" || parent.children[0].status !== Image.Ready
            }
        }

        // Username
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: userModel.lastUser || "User"
            color: "#b0f0e8e0"
            font.family: "Noto Sans"
            font.pixelSize: 14
            font.weight: Font.Medium
            layer.enabled: true
            layer.effect: Glow {
                radius: 8; samples: 17; spread: 0.15
                color: "#40ffffff"; transparentBorder: true
            }
        }

        // Password pill — frosted glass
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: pwShell.width; height: pwShell.height
            transform: Translate { id: shakeOffset }

            Rectangle {
                id: pwShell
                width: Math.min(primaryScreen.width * 0.15, 200)
                height: 28
                radius: height / 2
                color: "transparent"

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
                        placeholderText: "Enter Password"
                        echoMode: TextInput.Password
                        selectByMouse: true
                        color: "#c0f0f0f0"
                        placeholderTextColor: "#70ffffff"
                        font.family: "Noto Sans"
                        font.pixelSize: 11
                        verticalAlignment: TextInput.AlignVCenter
                        background: Item {}
                        onAccepted: root.doLogin()
                        Keys.onEscapePressed: passwordField.clear()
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
                        contentItem: Text {
                            text: "→"
                            color: "#1a1a1a"
                            font.pixelSize: 14
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: root.doLogin()
                    }
                }
            }
        }

        // Notification
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(primaryScreen.width * 0.25, 320)
            text: root.notificationMessage
            visible: text.length > 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: "#90ffffff"
            font.family: "Noto Sans"
            font.pixelSize: 11; font.weight: Font.Normal
        }
    }
    } // end primaryScreen
}
