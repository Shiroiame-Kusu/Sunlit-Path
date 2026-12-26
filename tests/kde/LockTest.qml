// SPDX-License-Identifier: MIT
import QtQuick
import org.kde.kscreenlocker as Locker

Window {
    id: test
    width: 1024
    height: 700
    visible: true
    property bool viewVisible: false
    property string kscreenlocker_userName: "Demo"
    property string kscreenlocker_userImage: ""
    signal clearPassword()

    property QtObject authenticator: QtObject {
        id: mock
        property int authenticator: 0
        property bool unlocked: false
        property bool hadPrompt: false
        property string prompt: ""
        property string promptForSecret: ""
        property string infoMessage: ""
        property string errorMessage: ""
        property int submits: 0
        signal loginFailedDelayStarted(int what, QtObject source, int uSecDelay)
        signal failed(int what)
        signal noninteractiveInfo(int what, QtObject source)
        signal noninteractiveError(int what, QtObject source)
        signal succeeded()
        function startAuthenticating() {}
        function stopAuthenticating() {}
        // Record only the number of replies. Never store or log the input.
        function respond(response) { ++submits }
    }

    // As in KScreenLocker, both views see the same global context value.
    // Each must instead use the native wallpaper attached to its own shell.
    property Item wallpaper: otherWall
    Item {
        id: shell
        anchors.fill: parent
        property bool viewVisible: false
        signal clearPassword()
        Connections {
            target: test
            function onClearPassword() { bridge.parent.clearPassword() }
        }
        LockScreenUi { id: bridge; anchors.fill: parent }
        Rectangle { id: localWall; anchors.fill: parent; z: -1000 }
    }
    Window {
        width: 640; height: 480
        Item {
            id: otherShell
            anchors.fill: parent
            property bool viewVisible: true
            signal clearPassword()
            LockScreenUi { id: second; anchors.fill: parent }
            Rectangle { id: otherWall; anchors.fill: parent; z: -1000 }
        }
    }
    readonly property var ui: bridge.children.find(item => item.lockMode === true)
    readonly property var mirror: second.children.find(item => item.lockMode === true)

    function check(ok, description) {
        if (!ok) {
            console.error("FAIL", description)
            Qt.exit(1)
            throw Error(description)
        }
        console.log("PASS", description)
    }

    Timer {
        interval: 300
        running: true
        onTriggered: {
            test.check(test.ui.wallpaperItem === null, "wait for the first frame")
            shell.viewVisible = true
            test.check(test.ui.wallpaperItem === localWall && test.mirror.wallpaperItem === otherWall,
                       "two windows keep distinct local wallpapers")
            test.wallpaper = localWall
            test.check(test.mirror.wallpaperItem === otherWall, "ignore shared wallpaper context changes")
            localWall.parent = null
            test.check(test.ui.wallpaperItem === null && test.ui.wallpaperSource.toString().endsWith("Redwoods.png"),
                       "fallback for missing wallpaper")
            localWall.parent = shell
            test.check(test.ui.wallpaperItem === localWall && !test.ui.wallpaperSource.toString(),
                       "recover when wallpaper returns")
            test.check(bridge.selected === 0 && bridge.choices.length === 2, "method model")
            test.check(test.ui.passwordVisible && test.ui.methods[1].icon === "key", "initial method")
            mock.hadPrompt = true
            mock.promptForSecret = "Password:"
            test.ui.passwordField.text = "unsent"
            test.ui.passwordField.textEdited()
            test.check(test.mirror.passwordField.text.length === 6, "multi-view sync")
            test.ui.methodSelected(1)
            test.check(mock.authenticator === 4 && bridge.selected === 1 && !test.ui.passwordVisible, "select security key")
            test.check(!PasswordSync.password && !test.ui.passwordField.text, "clear on method switch")

            mock.promptForSecret = "FIDO2 PIN:"
            test.check(test.ui.passwordVisible && test.ui.placeholder.includes("PIN"), "PIN prompt")
            test.ui.passwordField.text = "dummy"
            test.ui.passwordField.textEdited()
            test.ui.submit()
            test.ui.submitted("dummy")
            test.check(mock.submits === 1 && test.ui.busy, "one reply per challenge")
            test.check(!test.mirror.passwordField.text && !test.ui.passwordField.text, "clear on submit")
            mock.loginFailedDelayStarted(0, mock, 500000)
            mock.failed(0)
            test.check(test.ui.busy && test.ui.message.includes("1"), "PAM delay")
            afterDelay.start()
        }
    }

    Timer {
        id: afterDelay
        interval: 900
        onTriggered: {
            test.check(!test.ui.busy && !test.ui.passwordVisible, "delay released")
            mock.promptForSecret = "Next challenge"
            test.check(test.ui.passwordVisible, "next challenge")
            mock.infoMessage = "Touch now"
            test.check(test.ui.message === "Touch now", "info forwarded")
            mock.errorMessage = "No token"
            test.check(test.ui.message === "No token", "error forwarded")
            test.ui.passwordField.text = "unsent"
            test.ui.passwordField.textEdited()
            test.clearPassword()
            test.check(!test.mirror.passwordField.text && !test.ui.passwordField.text, "multi-view clear")
            Locker.AuthenticatorModel.setProperty(1, "functional", false)
            afterUnavailable.start()
        }
    }

    Timer {
        id: afterUnavailable
        interval: 150
        onTriggered: {
            test.check(test.ui.passwordVisible && bridge.selected === 0 && mock.authenticator === 0 &&
                test.ui.methods.length === 0, "password available if key backend fails")
            test.ui.escapeRequested()
            test.check(bridge.paused, "paused on escape")
            test.ui.activity()
            test.check(!bridge.paused, "resumed on activity")
            mock.hadPrompt = false
            mock.succeeded()
            test.check(!test.ui.confirmVisible, "no confirmation without authentication")
            mock.unlocked = true
            mock.succeeded()
            test.check(test.ui.confirmVisible && !test.ui.passwordVisible, "confirm prompt-less success")
            console.log("KDE bridge checks passed")
            Qt.quit()
        }
    }
}
